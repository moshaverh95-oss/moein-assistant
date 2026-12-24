# MOEIN ASSISTANT — Extensible offline-first architecture

## Product and architecture decision
MOEIN starts as an offline-first Android assistant that works in Iran without OpenAI, Gemini, paid API credits, international payment cards, or an overseas AI-provider account. It must also be designed from day one to support optional online operation and a future fully online mode without rewriting the core app or risking local user data.

The original main branch remains unchanged until the feature branch passes validation and is accepted.

## Architectural principles
- Modular layers: presentation, application/use cases, domain contracts, data repositories, and infrastructure adapters.
- Provider independence: the UI and business logic must depend on app-owned interfaces, never directly on a vendor SDK or endpoint.
- Offline-first source of truth: local data remains usable and authoritative when the network is absent.
- Online is an additive capability, not a prerequisite for app startup or local workflows.
- Explicit user control over cloud features, data sharing, account linking, and synchronization.
- Backward-compatible database migrations; never discard user data during a provider or architecture upgrade.

## Provider interfaces
- `AiProvider`: local command engine today; optional on-device generative model or remote provider in later releases.
- `SpeechToTextProvider` and `TextToSpeechProvider`: allow local and remote speech engines to be swapped independently.
- `SyncProvider`: optional remote synchronization adapter; local-only mode remains fully functional.
- Future document, calendar, notification, and external-service integrations must also be adapters behind app-owned contracts.

Provider selection belongs in a configuration/use-case layer. Do not scatter provider checks or vendor-specific logic across screens.

## Local-first modules
- SQLite database on the Android device for tasks and indicator letters.
- AES-256-GCM encrypted local vault; encryption key stored using Android secure storage.
- Persian text-to-speech model packaged with the app.
- Speech-to-text currently uses the Android speech recognition service exposed by the device; offline availability depends on the installed recognition engine and its language packs.
- App rules and source directory are packaged as local assets.

## Honest current assistant capability boundary
The current offline assistant is a deterministic command assistant, not a generative language model. It supports:
- Persian greeting and local feature guidance.
- `ثبت کار: عنوان`, `کارهای من`, and `انجام شد: شماره کار`.
- `ثبت نامه: عنوان` and viewing recent indicator entries.
- Guidance for the encrypted vault and packaged legal-source directory.

It must not invent legal citations, financial facts, current events, or pretend to answer arbitrary questions with an LLM.

## Future on-device and online AI
A future local model and remote models must both implement the same app-owned `AiProvider` contract. The app should support capability-based selection such as local-only, local-preferred with remote fallback, and online-preferred, subject to user consent and region/provider availability.

Remote integration should use a replaceable backend/API gateway where practical. Do not hard-code provider keys into the APK or commit secrets to source control. For production remote use, keep privileged credentials server-side, enforce authentication, rate limits, budget limits, logging minimization, and data-retention controls. Direct mobile API keys are a temporary development-only option, not the target production architecture.

## Future synchronization and fully online mode
- Add a repository abstraction so screens and use cases do not depend directly on SQLite or a particular cloud database.
- Introduce an outbox/change-log for local writes and a sync worker only when a user enables an account and sync.
- Use stable record IDs, timestamps, version numbers, idempotency keys, and explicit conflict-resolution rules.
- Preserve offline access and queue changes while disconnected; retry safely when connectivity returns.
- Provide export/backup and restore before enabling cloud migration.
- Cloud synchronization must be opt-in and explain which data leaves the device.
- A fully online mode may later use a cloud-backed repository, but it must retain the same domain contracts and migration/export path.

## Future on-device language model
Before adoption, validate Persian quality, RAM/CPU use, cold-start time, APK/model download size, device temperature, and battery use on Samsung Galaxy A53-class hardware. Keep large model files optional/downloadable where licensing and distribution permit. No provider should be enabled by default until the app has a verified inference test.

## Data and privacy
Core records stay on-device in the initial release. No external AI request or cloud sync is sent by the current local assistant. Do not remove or migrate existing user data as part of provider changes. Encrypted-vault backup/recovery must be designed so loss of Android secure-storage keys does not silently destroy the only copy.

## Release gate
Before calling a release ready:
1. Run `flutter pub get`.
2. Run `flutter analyze --no-fatal-infos`.
3. Run `flutter test --reporter expanded`.
4. Build debug and signed release APKs.
5. Verify the release signature against the approved MOEIN certificate.
6. Confirm generated APK files and upload artifacts actually exist.
7. Test install/update on Samsung Galaxy A53 and verify local records, task commands, indicator numbering, Persian TTS and speech input.
8. Verify provider switching and local-only behavior; for any online feature, verify consent, authentication, rate limits, error handling, and safe behavior when the network is unavailable.

Do not claim APK readiness until all applicable gates pass.
