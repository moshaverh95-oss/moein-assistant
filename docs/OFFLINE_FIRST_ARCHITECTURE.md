# MOEIN ASSISTANT — Offline-first architecture

## Product decision
The primary app must work without OpenAI, Gemini, a paid API key, international payment card, or an account with an overseas AI provider. The original repository's main branch remains unchanged until the feature branch has passed validation and is accepted.

## Local-first modules
- SQLite database on the Android device for tasks and indicator letters.
- AES-256-GCM encrypted local vault; encryption key stored using Android secure storage.
- Persian text-to-speech model packaged with the app.
- Speech-to-text currently uses the Android speech recognition service exposed by the device; offline availability depends on the installed recognition engine and its language packs.
- App rules and source directory are packaged as local assets.

## Honest assistant capability boundary
The current offline assistant is a deterministic command assistant, not a generative language model. It supports:
- Persian greeting and local feature guidance.
- `ثبت کار: عنوان`, `کارهای من`, and `انجام شد: شماره کار`.
- `ثبت نامه: عنوان` and viewing recent indicator entries.
- Guidance for the encrypted vault and packaged legal-source directory.

It must not invent legal citations, financial facts, current events, or pretend to answer arbitrary questions with an LLM.

## Future on-device language model
A future local model is a separate provider implementing `AiProvider`. Before adoption, validate Persian quality, RAM/CPU use, cold-start time, APK/model download size, device temperature, and battery use on the Samsung Galaxy A53 class device. Keep model files optional/downloadable where licensing and distribution permit. No provider should be enabled by default until the app has a verified offline inference test.

## Data and privacy
Core records stay on-device. No external AI request is sent by the current local assistant. Do not remove or migrate existing user data as part of provider changes. Encrypted-vault backup/recovery remains a separate required feature and must be designed so loss of Android secure-storage keys does not silently destroy the only copy.

## Release gate
Before calling a release ready:
1. Run `flutter pub get`.
2. Run `flutter analyze --no-fatal-infos`.
3. Run `flutter test --reporter expanded`.
4. Build debug and signed release APKs.
5. Verify the release signature against the approved MOEIN certificate.
6. Confirm the generated APK files and upload artifacts actually exist.
7. Test install/update on the Samsung Galaxy A53 and verify local records, task commands, indicator numbering, Persian TTS and speech input.

Do not claim APK readiness until all applicable gates pass.
