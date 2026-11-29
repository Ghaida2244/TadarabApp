# Tadarab

Tadarab is an Android study app built with Flutter. Students create
courses, upload lecture materials (PPTX, DOCX, or TXT), and generate
quizzes and flashcards from them.

## Features

- Accounts: sign up, log in, log out, and password reset.
- Courses and materials: create courses and upload PPTX, DOCX, or TXT files.
- Quiz generation, in Exam mode or Learning mode.
- Flashcards, with flip-to-reveal and "know it" / "needs review" marking.
- Session history, with retake and resume.
- Daily study progress and a streak on the home screen.
- Calendar with events and reminders.
- Points and ranks, from Beginner Learner to Master Learner.
- A daily study reminder notification.

## Tech

- Flutter and Dart (SDK `^3.13.0`, see `pubspec.yaml`).
- Firebase Auth, Cloud Firestore, and Firebase Storage.
- `flutter_local_notifications` for reminders.
- A Cloudflare Worker (the generation service) that checks the student's
  Firebase sign-in token, then calls the Claude API to generate quiz
  questions and flashcards.

## Project structure

```
lib/
  screens/              UI screens, one folder per feature
  services/             Firebase and generation-service calls
  models/                data classes
  utils/                  pure helper functions
  widgets/               shared UI widgets
  theme/                  colors, typography, shared styles
  features/flashcards/   the flashcards feature (screens, logic, widgets)
  logic/                  pure, non-UI logic
  validators/            form field validators
test/                    unit and widget tests, mirrors lib/
worker/                  the generation service (Cloudflare Worker)
android/                Android project files
assets/                  fonts and images
ios/ macos/ windows/ linux/ web/   standard Flutter platform folders,
                                    not part of the supported app
firestore.rules, storage.rules, firestore.indexes.json, firebase.json
                                    Firebase configuration
```

## Run the app

Requirements: Flutter with Dart SDK `^3.13.0`, an Android device or
emulator, and an internet connection.

```
flutter pub get
flutter run
```

The Firebase configuration for the existing project is already in the
repo (`android/app/google-services.json` and `lib/firebase_options.dart`).
Quiz and flashcard generation needs the deployed generation service at
`https://tadarab-ai-worker.tadarab.workers.dev/generate`.

## Tests

```
flutter test
cd worker
npm test
```

Two tests in `test/services/text_extraction_service_test.dart` read
sample files that are not stored in the repository. They are skipped
when those files are missing.

## Generation service (worker/)

The generation service checks a student's Firebase sign-in token, then
calls the Claude API to turn selected study materials into quiz
questions or flashcards. Setup:

```
cd worker
npm install
npx wrangler secret put ANTHROPIC_API_KEY
npm test
npx wrangler deploy
```

The key is never stored in the repository. See `worker/README.md` for
the endpoint details.

## Development tools

During implementation, the team used Claude Code (Claude Opus 5.5) as an
assistant. It was used to explain Dart and Flutter concepts and error
messages, generate boilerplate code and unit-test skeletons, help with
debugging and code review, and write and check the code comments.
