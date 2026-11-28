/// The most topics ever sent as `previousTopics` on a retake, matching
/// the generation service's own limit. Shared by Quiz and Flashcards so
/// neither feature duplicates this logic.
const int kMaxPreviousTopics = 100;

/// The longest a single topic string is allowed to be, matching the
/// generation service's own limit.
const int kMaxPreviousTopicLength = 80;

/// Safely reads a generation service response's `coveredTopics` field.
/// Returns an empty list for anything that isn't a list, and only the
/// string entries of one that is.
List<String> parseCoveredTopics(dynamic raw) {
  if (raw is! List) return const [];
  return raw.whereType<String>().toList();
}

/// Builds the `previousTopics` to send on a retake, from the source
/// session's own covered topics, cleaned up and capped to the generation
/// service's limits. Returns an empty list for an older session with no
/// stored topics.
List<String> buildPreviousTopics(List<String> sourceCoveredTopics) {
  // Tracks topics already kept, in lowercase, to drop duplicates.
  final seen = <String>{};
  final result = <String>[];
  for (final raw in sourceCoveredTopics) {
    final trimmed = raw.trim();
    // Skip a blank entry.
    if (trimmed.isEmpty) continue;
    final key = trimmed.toLowerCase();
    // Skip a topic already kept, ignoring case.
    if (seen.contains(key)) continue;
    seen.add(key);
    // Trim the topic down to the length limit, if it's too long.
    result.add(
      trimmed.length > kMaxPreviousTopicLength
          ? trimmed.substring(0, kMaxPreviousTopicLength)
          : trimmed,
    );
    // Stop once the topic count limit is reached.
    if (result.length >= kMaxPreviousTopics) break;
  }
  return result;
}
