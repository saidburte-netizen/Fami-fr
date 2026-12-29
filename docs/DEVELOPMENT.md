# Development guide

## Toolchain

| Tool | Version used for this build | Notes |
| --- | --- | --- |
| Flutter | 3.24.5 (stable) | Dart 3.5.4 |
| JDK | 17 | required by AGP 8.7.3 / Gradle 8.9 |
| Android SDK | platform 36, build-tools 35+, platform-tools | `ANDROID_HOME` must point at the SDK |
| Python | 3.10+ with Pillow (only for icon regeneration) | no third-party packages needed for the seed generator |
| PostgreSQL | 16 (optional) | only for `scripts/validate_migrations.sh` |

```bash
flutter --version
flutter doctor -v
flutter pub get
```

No `.env` file is required. Runtime configuration is optional and is covered in
[SUPABASE_SETUP.md](SUPABASE_SETUP.md).

## Everyday commands

```bash
flutter pub get
dart format lib test                 # or: dart format --set-exit-if-changed lib test
flutter analyze
flutter test                         # unit + database + sync + widget tests (no device needed)
flutter run                          # debug on a connected device / emulator
ANDROID_HOME=/opt/android flutter build apk --debug --no-pub
ANDROID_HOME=/opt/android flutter build apk --release --no-pub
```

APK outputs:

- `build/app/outputs/flutter-apk/app-debug.apk`
- `build/app/outputs/flutter-apk/app-release.apk` (signed with the debug keystore — see SECURITY.md)

Release build without a connected device:

```bash
flutter build apk --release --no-pub \
  --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY   # optional
```

### A note on Android plugin resolution

`pubspec.yaml` pins `app_links` to `6.2.0` through `dependency_overrides`. Version 6.4.1 (which pub
would otherwise pick for Flutter 3.24.5) reads `flutter.compileSdkVersion` in its Gradle script, a
property this Flutter version does not expose to plugin subprojects, so Gradle fails while
evaluating `:app_links`. Version 6.2.0 exposes the same Dart API (`getInitialLink`,
`uriLinkStream`, …) and builds cleanly. Revisit the override when the project moves to a newer
Flutter SDK.

## Project layout

```text
lib/
  main.dart              entry point: open DB, read config, init Supabase, runApp
  app/
    bootstrap.dart       Bootstrap data + ConfigStore (secure storage / dart-define)
    app.dart             PhoneMasterProApp (MaterialApp.router, theme)
    router.dart          GoRouter: splash/auth + 5-branch StatefulShellRoute
    routes.dart          route path constants
  core/                  theme, ids, formatters, validators, usb_protocol, diagnostic_engine
  data/
    models/              catalog_models.dart, workshop_models.dart, common.dart
    local/               app_database.dart, catalog_repository.dart, workshop_repository.dart
    remote/              remote_gateway.dart, sync_service.dart
  platform/              usb_models.dart, usb_service.dart (MethodChannel wrapper)
  state/                 auth, settings, sync, devices, recovery, data providers
  features/              auth, shell, home, devices, diagnostics, jobs, library, more
  widgets/               common.dart (UI kit), workstation_workflow_card.dart, server_config_card.dart
android/app/src/main/kotlin/com/phonemasterpro/app/MainActivity.kt   usb_host channel
assets/seed/catalog.json offline catalog bundle (generated — do not hand-edit)
tool/                    Python catalog source of truth + generator
supabase/                migrations, seed.sql, local RLS test shim/tests
scripts/                 validate_migrations.sh
test/                    automated tests
```

## Seed pipeline (single source of truth)

The catalog lives in Python so the JSON asset, the SQL seed and the generator's safety checks stay
in lockstep:

```text
tool/seed_common.py       shared helpers (deterministic uuid5 ids, timestamps, slugs)
tool/seed_catalog.py      brands, processors, devices, firmware, sources, drivers, tools,
                          compatibility, categories, fault codes, announcements, settings
tool/seed_diagnostics.py  13 diagnostic procedures (decision trees) + categories
tool/seed_guides.py       18 repair guides / 115 ordered steps + unlocking workflows
tool/generate_seed.py     validates + writes assets/seed/catalog.json and supabase/seed.sql
```

Regenerate after editing any `tool/seed_*.py`:

```bash
python3 tool/generate_seed.py
# then re-run tests and the Postgres validation
flutter test
PGPORT=5433 ./scripts/validate_migrations.sh
```

Do **not** hand-edit `assets/seed/catalog.json` or `supabase/seed.sql`; both are overwritten.
Ids must be derived with the helpers in `seed_common.py` so they stay stable across runs and match
between local SQLite and Postgres.

### Invariants enforced by the generator

- **Verified firmware only**: every firmware row needs an official `https://` source URL, a
  `source_type` of `official_page`, a `verified = true` flag and `verification_status` of
  `official_source`. Unverified records fail generation.
- **Diagnostic safety**: every procedure begins at a node with `checkpoint: "basic_checks"`, and
  any outcome that sets `requires_flash = true` must only be reachable through a checkpoint node.
  The same rule is re-checked at runtime by `DiagnosticEngine` and surfaced by the Recovery
  Assistant UI.
- **Deterministic ids**: UUIDv5 of a natural key, so re-seeding is idempotent and local/remote rows
  converge.

## Changing the database schema

1. Bump `schemaVersion` and add a migration branch in `AppDatabase._onUpgrade`
   (`lib/data/local/app_database.dart`).
2. Update the matching SQL in `lib/data/local/app_database.dart` (`_createStatements`) and the
   Postgres files under `supabase/migrations/` (add a **new** migration; do not edit applied ones).
3. Update the model `fromDbMap` / `toDbMap` in `lib/data/models/`.
4. If the table syncs, add it to the lists/tables in `lib/data/remote/sync_service.dart` and
   `lib/data/remote/remote_gateway.dart`, and add RLS policies in a new migration.
5. Extend `test/database_test.dart` (and `sync_service_test.dart` for sync changes) and re-run
   `scripts/validate_migrations.sh`.

SQLite stores lists/maps as JSON text and booleans as `0/1`; keep new columns consistent.
`favorites` and `audit_logs` have no `updated_at` column (handled explicitly in the sync engine).
`application_settings` is keyed by `key`, not `id`.

## Adding a screen or route

1. Create the screen under the relevant `lib/features/<area>/` folder. Read data through providers
   in `lib/state/`, not by opening the database directly.
2. Register the route in `lib/app/routes.dart` and `lib/app/router.dart` (inside the correct shell
   branch to keep the bottom navigation visible).
3. After a local mutation call `refreshData(ref)` so lists refresh, the pending badge updates and a
   debounced sync is scheduled.
4. Keep the UI honest: no fake progress bars, no buttons that do nothing. Anything that needs a
   workstation (flashing, unlocking) belongs in `WorkstationWorkflowCard` or the Unlocking Center
   documentation, never in an on-device action.
5. Add a widget test in `test/widget_test.dart` for new user-facing flows where practical.

## Android / Kotlin channel

`MainActivity.kt` registers `com.phonemasterpro.app/usb_host` with:

- `getSystemInfo` — host phone facts (manufacturer, model, Android version, ABI list, battery,
  storage) for the dashboard / connection records
- `listUsbDevices` — enumerate USB devices and their interfaces (class/subclass/protocol)
- `requestUsbPermission` — Android USB permission prompt for a device id, with a broadcast receiver
  for the user's answer
- `probeAdb` — open the granted device's ADB interface, perform the CNXN / AUTH handshake (RSA key
  held in the Android Keystore under `pmp_adb_key`) and run `shell:getprop`, returning selected
  build properties. This is read-only and only works when the user has enabled USB debugging on
  their own phone and accepted the RSA prompt.

The channel never sends flashing, erase or unlock commands. Mode
classification lives in Dart (`lib/core/usb_protocol.dart`) and is unit-tested.

App metadata (name, id, SDK levels, launcher icon) is in `android/app/build.gradle`,
`android/app/src/main/AndroidManifest.xml` and `android/app/src/main/res/`. Icons are regenerated
from `assets/branding/icon.png` and `icon_foreground.png` with:

```bash
dart run flutter_launcher_icons
```

## Formatting and linting

- `dart format lib test` (CI checks with `--set-exit-if-changed`)
- `flutter analyze` must report **No issues found!**
- `analysis_options.yaml` includes `package:flutter_lints/flutter.yaml`; keep new code lint-clean
  rather than adding ignores.

## Common issues

| Symptom | Cause / fix |
| --- | --- |
| `Could not get unknown property 'flutter' for extension 'android'` on `:app_links` | `app_links` resolved to 6.4.1. Keep the 6.2.0 `dependency_overrides` entry and run `flutter pub get`. |
| `Gradle task assembleDebug failed` with `compileSdkVersion is not specified` | Same root cause as above; the follow-on errors disappear once `:app_links` evaluates. |
| Builds are very slow | First build downloads Gradle/AGP/AndroidX. Avoid `flutter clean`; use `--no-pub` when dependencies have not changed and make sure `ANDROID_HOME` points at a fully licensed SDK. |
| `flutter test` fails opening SQLite on Linux | `libsqlite3.so` must be resolvable (on Debian/Ubuntu: install `libsqlite3-0` or symlink `libsqlite3.so.0` to `libsqlite3.so`). Tests use `sqflite_common_ffi`. |
| Analysis/test runs as root warn | Harmless Flutter notice in containers. |
| Release APK installs alongside debug? | Both are debug-signed; uninstall the previous build if signatures differ. |
