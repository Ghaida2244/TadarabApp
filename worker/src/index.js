import { createRemoteJWKSet, jwtVerify } from 'jose';
import {
  VALID_TYPES,
  parseDifficulty,
  validateCustomPrompt,
  computeMaxTokens,
  buildPrompt,
  buildSystemPrompt,
  buildSourceText,
  buildToolSchema,
  shuffleQuizOptions,
  filterGroundedItems,
  buildGroundingLogEntry,
  normalizeItems,
  normalizeCoveredTopics,
  normalizePreviousTopics,
  validatePreviousTopics,
} from './generation.js';

// Google's public keys, used to check a Firebase token is real.
const FIREBASE_JWKS = createRemoteJWKSet(
  new URL('https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com'),
);

// The web address of Claude's API.
const CLAUDE_API_URL = 'https://api.anthropic.com/v1/messages';
// The exact Claude model the generation service always uses.
const CLAUDE_MODEL = 'claude-haiku-4-5-20251001';

// Builds an HTTP response with a JSON body.
function jsonResponse(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

// Checks that the request really comes from a signed-in student. Returns
// the token's decoded payload, which includes the student's user ID.
async function verifyFirebaseToken(request, projectId) {
  // Read the token from the Authorization header.
  const authHeader = request.headers.get('Authorization') ?? '';
  const match = authHeader.match(/^Bearer (.+)$/);
  if (!match) {
    throw new Error('Missing Authorization: Bearer <idToken> header');
  }
  const idToken = match[1];

  // Check the token against Google's public keys.
  const { payload } = await jwtVerify(idToken, FIREBASE_JWKS, {
    issuer: `https://securetoken.google.com/${projectId}`,
    audience: projectId,
  });

  // Stop if the token has no user ID inside it.
  if (!payload.sub) {
    throw new Error('Token missing subject (uid)');
  }
  return payload;
}

// Checks the request body is valid and returns it in a clean, ready-to-use
// shape. Throws a plain Error with a client-safe message on anything
// invalid, which the caller turns into a 400 response.
function parseGenerateRequest(body) {
  // Check the body is a real object.
  if (!body || typeof body !== 'object') {
    throw new Error('Body must be a JSON object');
  }
  // Check the requested type is quiz or flashcard.
  if (!VALID_TYPES.includes(body.type)) {
    throw new Error(`"type" must be one of ${VALID_TYPES.join(', ')}`);
  }
  // Check the requested count is a positive whole number.
  if (!Number.isInteger(body.count) || body.count < 1) {
    throw new Error('"count" must be a positive integer');
  }
  // Check the materials list is present and not empty.
  if (!Array.isArray(body.materials) || body.materials.length === 0) {
    throw new Error('"materials" must be a non-empty array of { title, sourceText }');
  }
  // Check every material has a title and real extracted text.
  for (const material of body.materials) {
    if (!material || typeof material.title !== 'string' || typeof material.sourceText !== 'string' || material.sourceText.trim() === '') {
      throw new Error('Each material needs a "title" and non-empty "sourceText"');
    }
  }

  // Check and normalize the difficulty levels and the retake fields.
  const difficulties = parseDifficulty(body.difficulty);
  validateCustomPrompt(body.customPrompt);
  validatePreviousTopics(body.previousTopics);
  const isRetake = body.isRetake === true;
  const previousTopics = normalizePreviousTopics(body.previousTopics);

  // Return the request in its clean, ready-to-use shape.
  return {
    type: body.type,
    count: body.count,
    materials: body.materials,
    difficulties,
    customPrompt: typeof body.customPrompt === 'string' ? body.customPrompt : null,
    isRetake,
    previousTopics,
  };
}

// Handles one generation request from start to finish: checks the student's
// token and request, sends the prompt to Claude API, and returns the
// generated items to the application.
async function handleGenerate(request, env) {
  // Check the student's sign-in token, and stop if it is not valid.
  let payload;
  try {
    payload = await verifyFirebaseToken(request, env.FIREBASE_PROJECT_ID);
  } catch (err) {
    return jsonResponse({ error: 'Unauthorized', message: err.message }, 401);
  }

  // Read the request body as JSON, and stop if it is not valid.
  let rawBody;
  try {
    rawBody = await request.json();
  } catch {
    return jsonResponse({ error: 'Bad Request', message: 'Body must be valid JSON' }, 400);
  }

  // Check the request's fields, and stop if any field is invalid.
  let req;
  try {
    req = parseGenerateRequest(rawBody);
  } catch (err) {
    return jsonResponse({ error: 'Bad Request', message: err.message }, 400);
  }

  // The instructions and study material sent to Claude as the user message.
  const prompt = buildPrompt(req);
  // The rules that tell Claude how to behave.
  const system = buildSystemPrompt(req.type);
  // The tool definition that makes Claude reply in a fixed JSON shape.
  const tool = buildToolSchema(req.type);
  // The maximum length of Claude's reply for this type and item count.
  const maxTokens = computeMaxTokens(req.type, req.count);

  // Send the prompt to the Claude API.
  let claudeRes;
  try {
    claudeRes = await fetch(CLAUDE_API_URL, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json', // Tells Claude that the body is JSON.
        'x-api-key': env.ANTHROPIC_API_KEY, // The Claude API key, read from the Worker's environment.
        'anthropic-version': '2023-06-01', // The version of the Claude API being used.
      },
      body: JSON.stringify({
        model: CLAUDE_MODEL, // The Claude model that generates the items.
        max_tokens: maxTokens, // The maximum number of tokens in Claude's reply.
        system, // The rules that set Claude's behavior.
        messages: [{ role: 'user', content: prompt }], // The student's request, including the study material.
        tools: [tool], // The tool Claude uses to return structured output.
        tool_choice: { type: 'tool', name: tool.name }, // Force Claude to reply through that tool.
      }),
    });
  } catch (err) {
    // Stop if Claude cannot be reached.
    return jsonResponse({ error: 'Upstream request failed', message: err.message }, 502);
  }

  // Stop if Claude's reply is not usable.
  const claudeData = await claudeRes.json().catch(() => null);
  if (!claudeRes.ok || !claudeData) {
    return jsonResponse({ error: 'Claude API error', status: claudeRes.status, details: claudeData }, 502);
  }

  // Read the generated items from Claude's reply, and stop if they are missing.
  const toolUse = (claudeData.content ?? []).find((block) => block.type === 'tool_use' && block.name === tool.name);
  const rawItems = normalizeItems(toolUse?.input?.items);
  if (!toolUse || !rawItems) {
    return jsonResponse(
      { error: 'Claude API error', message: 'Response did not include the expected structured output', details: claudeData },
      502,
    );
  }

  // Compare each item's source location with the real tags in the material.
  // This check is only for logging. Items are never removed, because losing
  // a good item is worse than a slightly wrong source location.
  const sourceText = buildSourceText(req.materials);
  const { discarded } = filterGroundedItems(rawItems, sourceText);

  // Log any items whose source location did not match a real tag.
  if (discarded.length > 0) {
    console.log(JSON.stringify(buildGroundingLogEntry(discarded, rawItems.length)));
  }

  // Shuffle the answer order for quiz items.
  const items = req.type === 'quiz' ? shuffleQuizOptions(rawItems) : rawItems;
  // Read the optional note and the covered topics from the reply.
  const note = toolUse.input.note ?? null;
  const coveredTopics = normalizeCoveredTopics(toolUse.input.coveredTopics);

  // Return the generated items, note, and covered topics to the app.
  return jsonResponse({
    uid: payload.sub,
    type: req.type,
    items,
    note,
    coveredTopics,
  });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    // Send every POST /generate request to the generation handler.
    if (request.method === 'POST' && url.pathname === '/generate') {
      return handleGenerate(request, env);
    }

    // Reject every other route.
    return jsonResponse({ error: 'Not Found' }, 404);
  },
};
