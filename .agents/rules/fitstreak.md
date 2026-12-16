---
trigger: always_on
---

# FitStreak — Project Guidelines

## Stack & Environment
- **App:** `fitstreak` — Duolingo-style gamified fitness tracker (Flutter `3.47.x`, Dart `^3.13.7`).
- **State & Storage:** `flutter_riverpod`, `hive` / `hive_flutter` (box `fitstreak_box`, keys `fitstreak_data` + `fitstreak_data_backup`).
- **Backend & Monetization:** Firebase (`auth`, `firestore`, `functions`, `app_check`, `crashlytics`, `analytics`, `remote_config`), RevenueCat (`purchases_flutter`), AdMob (`google_mobile_ads`).
- **Flutter SDK (Windows):** `C:\flutter\bin`.

## Architecture & Safety Rules
- **Firebase Spark Mode:** Currently running on Spark tier (`ENABLE_CLOUD_FUNCTIONS` defaults to `false`). Do NOT lock down client writes in `firestore.rules` until the project explicitly migrates to Blaze + deployed Cloud Functions.
- **No Fake Keys in Release:** Never silently fall back to test AdMob IDs or empty RevenueCat keys in `kReleaseMode`.
- **Hive Startup Safety:** `StreakNotifier` loads Hive asynchronously; public mutators and `saveAll()` must await `ready` (internal `_loadDataImpl` uses `_saveAllUnlocked()`). Never overwrite `fitstreak_data` when `_loadFailed` is true.
- **Error Telemetry:** Use `ErrorReporter.record(e, st, reason: ...)` instead of bare `debugPrint` in production service `catch` blocks.
- **Economy & Races:** Keep synchronous re-entrancy guards on workout finish (`_finishing`), chest opening (`openChest`), and queue flush (`_isFlushing`). Always use `DateTime.utc(y, m, d)` for calendar-day diffs (DST-safe).

## Workflow & Token Efficiency
- Delegate focused implementation edits and unit/widget test writing to `flash` subagents (`flutter-fixer`); verify diffs and run final `flutter analyze` + `flutter test` before reporting done.
- Keep responses concise and senior-level: exact file paths, line ranges, and test results.
- Always run `flutter analyze` and `flutter test` after changes; never commit `coverage/` or build artifacts.
