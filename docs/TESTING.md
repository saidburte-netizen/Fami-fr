# Testing and verification

This page records what was actually executed for this build, how to reproduce it, and what could
not be executed in the build environment.

## Summary of results

Environment: Ubuntu 24.04 aarch64, Flutter 3.24.5 (Dart 3.5.4), JDK 17, Android SDK at
`/opt/android`, PostgreSQL 16, no physical Android device and no live Supabase project.

| Check | Command | Result |
| --- | --- | --- |
| Dependencies | `flutter pub get` | Pass |
| Formatting | `dart format --set-exit-if-changed lib test` | Pass (clean) |
| Static analysis | `flutter analyze` | Pass — No issues found! |
| Automated tests | `flutter test` | Pass — 51 tests |
| Postgres migrations + seed + RLS | `PGPORT=5433 ./scripts/validate_migrations.sh` | Pass (local shim; see below) |
| Debug APK | `flutter build apk --debug --no-pub` | **Pass in CI** — `PhoneMasterPro-1.1.0-debug.apk`, 201,200,230 bytes (201.2 MB) |
| Release APK | `flutter build apk --release --no-pub` | **Pass in CI** — `PhoneMasterPro-1.1.0-release-debugsigned.apk`, 60,299,021 bytes (60.3 MB), debug-signed |
| CI workflow | `.github/workflows/ci.yml` — latest: tag `v1.1.0` run [52559382458](https://github.com/saidburte-netizen/Fami-fr/actions/runs/52559382458) | **Green** — Flutter job (format, analyze, 51 tests, both APK builds), release-assets job (APKs attached to Release v1.1.0) and Postgres job all succeeded |
| Real-device run | — | **Not executed** (no device or emulator available) |
| Live Supabase sync | — | **Not executed** (no project credentials) |

### v1.1.0 — Download tracker (2026-12-29)

Code commit `a7baa76` → docs/CI commit `12b52ad` → merged to `main` as `3982fad` (PR #3) → tag and
GitHub Release [`v1.1.0`](https://github.com/saidburte-netizen/Fami-fr/releases/tag/v1.1.0) on
`3982fad`.

Local sandbox (same environment as the v1.0.0 run below):

- `flutter pub get` OK; `dart format --set-exit-if-changed lib test` → 56 files, 0 changed;
  `flutter analyze` → No issues found!; `flutter test` → **51 tests passed** (47 previous + 3
  download-model tests + 1 download-tracker widget flow);
  `scripts/validate_migrations.sh` on PostgreSQL 16 (port 5433) → migration, seed twice and the
  RLS suite passed.
- The local APK build was not retried: the earlier attempt was stopped after 45+ minutes of
  memory/disk contention. APKs for this release were built and verified in CI.

GitHub Actions:

| Run | Trigger / commit | Result |
| --- | --- | --- |
| [52556342660](https://github.com/saidburte-netizen/Fami-fr/actions/runs/52556342660) | push `feat/phone-master-pro` `a7baa76` | Flutter + Postgres green |
| [52557755626](https://github.com/saidburte-netizen/Fami-fr/actions/runs/52557755626) (push) and [52557795834](https://github.com/saidburte-netizen/Fami-fr/actions/runs/52557795834) (PR #3) | `12b52ad` | Flutter + Postgres green |
| [52559382458](https://github.com/saidburte-netizen/Fami-fr/actions/runs/52559382458) | tag `v1.1.0` on `3982fad` | **all three jobs green** — Flutter (format, analyze, 51 tests, debug + release APK), Postgres, Attach APKs to GitHub Release |

APKs built by the tag run (artifact `phone-master-pro-apks`, 123,679,232 bytes zip) and attached to
the release:

| File | Size | SHA-256 (matches `SHA256SUMS.txt` and GitHub asset digest) |
| --- | --- | --- |
| `PhoneMasterPro-1.1.0-release-debugsigned.apk` | 60,299,021 bytes | `42522af8a71d66f35d66806f2d1a3f11a1278a208beebb629f30c94be84d1c97` |
| `PhoneMasterPro-1.1.0-debug.apk` | 201,200,230 bytes | `a6c5ad5eb62915b295272e031d9e9636d44c717e508a27e7267e589eb5b8f00d` |

The downloaded artifact was checked with `sha256sum -c SHA256SUMS.txt` (both OK). `apkanalyzer` on
the release APK: package `com.phonemasterpro.app`, versionName `1.1.0`, versionCode `2`, minSdk
`23`, targetSdk `34`, compileSdk `36`; `assets/flutter_assets/assets/seed/catalog.json` is bundled.
`apksigner verify` passes for the release APK (v1 + v2 schemes, signer `CN=Android Debug`, expected
for a debug-signed release) and for the debug APK. Neither APK has been installed or launched on a
phone or emulator.

### v1.0.0 — initial app (commit `950e4d1`)

Local environment (Ubuntu 24.04 aarch64, sandbox with 7 GB RAM and a nearly full overlay disk):

- `flutter pub get`, `dart format --set-exit-if-changed lib test` (0 changed), `flutter analyze`
  (No issues found!), `flutter test` (47 passed), `scripts/validate_migrations.sh` on Postgres 16
  (port 5433, 25 tables) all passed.
- A local `flutter build apk --debug` was attempted twice. The first attempt failed while
  configuring `:app_links` (6.4.1 incompatible with Flutter 3.24.5 Gradle plugin); pinning
  `app_links` to 6.2.0 fixed that. The second attempt ran for 45+ minutes in Gradle without
  completing (heavy memory/disk contention, swap exhausted) and was stopped, so **local APK build
  completion is not claimed**. The identical commands succeed on a clean GitHub-hosted runner (see
  CI below), which is where the verified APKs come from.

GitHub Actions run [52542937360](https://github.com/saidburte-netizen/Fami-fr/actions/runs/52542937360)
on `feat/phone-master-pro` (commit `950e4d1`), both jobs **success**:

- **Flutter job** (runner `GitHub Actions 1000002589`, 14:36:48–14:42:54 UTC): install JDK 17 /
  Flutter 3.24.5 / `libsqlite3-dev` → `flutter pub get` → format check → `flutter analyze` →
  `flutter test` → debug APK (14:38:02–14:41:19) → release APK (14:41:19–14:42:31) → artifact
  `phone-master-pro-apks` uploaded (123,559,747 bytes zip).
- **Postgres job** (service container `postgres:16`, runner `GitHub Actions 1000002588`,
  14:36:51–14:37:13 UTC): `./scripts/validate_migrations.sh` → success.

The artifact was downloaded outside the repository and inspected:

| File | Size | SHA-256 |
| --- | --- | --- |
| `PhoneMasterPro-1.0.0-debug.apk` | 201,167,654 bytes | `0afcc97d8dcf26def9d29f0aa88f133d11b5957cede0402b0c838e50e7ab6a87` |
| `PhoneMasterPro-1.0.0-release-debugsigned.apk` | 59,954,038 bytes | `22dc2f7373b1b4404c2b29f7a17ed17a06ca2dd9193d3c7948bab83ccb0c6290` |

`apkanalyzer` on the release APK: package `com.phonemasterpro.app`, versionName `1.0.0`,
versionCode `1`, minSdk `23`, targetSdk `34`, compileSdk `36`; `assets/flutter_assets/assets/seed/catalog.json`
is bundled. `apksigner verify` passes with v1 + v2 schemes; the signer is `CN=Android Debug`
(expected — release is debug-signed, see SECURITY.md). The APKs have **not** been installed or
launched on a phone or emulator.

> **APK hashes vary between CI runs.** Flutter/Android builds are not byte-reproducible (timestamps
> and zip ordering differ), so the hashes above apply only to run 52542937360. The APKs attached to
> [release v1.0.0](https://github.com/saidburte-netizen/Fami-fr/releases/tag/v1.0.0) were rebuilt and
> uploaded by CI run 52549320747 (`workflow_dispatch`, commit `f861d7e`, all three jobs green) and
> ship their own `SHA256SUMS.txt`:
>
> - `PhoneMasterPro-1.0.0-debug.apk` — 201,167,652 bytes — `7c4e317d2c9397ab51c0909ab677acc227deffe2b8d1cdb0b6c4ff5b592ec675`
> - `PhoneMasterPro-1.0.0-release-debugsigned.apk` — 59,954,037 bytes — `196e84ff8c7275dd02d638d89d010e96ca77c587b3b0497f1439f686bfea8dcc`
>
> GitHub's asset digest field for both uploaded files matches those SHA-256 values.

## Automated test suite (`flutter test`)

All tests run on the host without a device. SQLite is opened through `sqflite_common_ffi`
(`databaseFactoryFfiNoIsolate`) so repository and sync tests exercise real SQL. Shared helpers live
in `test/helpers.dart`.

### `test/core_test.dart` — pure Dart / safety invariants

- Deterministic UUIDv5 ids and UTC ISO-8601 helpers.
- Validators: email, password policy, phone, IMEI last-4, money, checksum; **Supabase URL and
  official URLs must be `https://`**.
- Formatters: money, bytes, initials.
- **Diagnostic safety**: a flash-recommending outcome that is reachable without passing through a
  checkpoint node is rejected by `DiagnosticEngine`; the same tree becomes valid when a checkpoint
  sits on the path; all bundled procedures satisfy the rule; a checkpoint cannot be skipped while
  answering.
- USB classification: ADB, fastboot, MTP, PTP, composite devices, Qualcomm EDL (vendor 0x05c6 /
  product 0x9008), MediaTek BROM, Samsung, Apple, UNISOC, unknown vendor-only devices, plus
  `getprop` output and ADB banner parsing.
- `RemoteException` exposes a user-presentable message.
- Download tracker model: `kDownloadKinds` / `kDownloadStatuses` are checked against the
  `downloads.kind` and `downloads.status` check constraints parsed from the SQL migration;
  `DownloadRecord.fromMap` falls back on values the database would reject; `copyWith` records a
  checksum match/mismatch and can clear the result.

### `test/database_test.dart` — SQLite schema, seed and repositories

- Bundled catalog loads the expected verified records: 12 brands, 19 processors, 11 devices,
  4 Pixel firmware records (all verified, official source), 5 firmware sources, 7 drivers,
  5 servicing tools, 11 device–processor links, 40 tool compatibility rows, 11 categories,
  13 procedures, 18 guides / 115 steps,
  8 fault codes, 3 announcements, 3 settings, 5 local-only unlocking workflows.
- Seeding is idempotent and persists across close/reopen on a real file database.
- `application_settings` (keyed by `key`, no `id` column) seeds without error.
- Device ↔ processor relations; guide steps ordered; every procedure has a valid decision tree and
  a basic-checks checkpoint; unlocking workflows are reference content only; offline search finds
  devices, processors, guides and fault codes.
- Admin firmware edits: save (sets dirty, queues row), archive (soft delete) and restore; every
  required official URL is `https://`.
- Workshop CRUD: customer and job create/update writes local rows and coalesced queue entries;
  favorites use deterministic ids and toggle cleanly; connections, downloads and audit logs;
  diagnostic sessions are local-only and never queued; guest data summary and claim re-owns rows
  and queues them.

### `test/sync_service_test.dart` — sync engine with fake gateways

Uses an in-memory `FakeGateway` (plus a deliberately leaky gateway to prove isolation):

1. Offline edits queue without duplication; push order respects foreign keys.
2. Pending changes survive an app restart (queue persisted in SQLite).
3. A second device pulls everything; soft deletes and subsequent edits propagate.
4. LWW conflict resolution: newer `updated_at` wins, older remote rows do not overwrite.
5. Hard deletes for favorites and downloads propagate and local clean rows are removed.
6. Guest rows are skipped during sync and pushed after workspace claim.
7. A failed pull/push leaves the bookmark unchanged and retries cleanly without data loss.
8. Unconfigured gateway or a signed-in user mismatch refuses to sync.
9. Admin firmware edits sync to the shared catalog and reach other devices.
10. Cross-user rows returned by the server are rejected and never written locally.

### `test/widget_test.dart` — end-to-end UI flows (no device)

- First-run onboarding → login screen → **Continue offline** → guest dashboard.
- Guest creates a repair job offline; it is persisted, shown in the list and queued
  (`pendingCount == 2` for the job and its history row).
- Recovery Assistant: **completely dead** procedure → checkpoint confirmation is required before
  outcome nodes are offered → answers lead to the "No power-path activity" outcome → result screen
  → session saved to local history.
- Library search works offline; Flashing Center stays offline, shows the workstation workflow and
  never exposes an on-device flash action.
- Download tracker: open a Pixel firmware record → **Track this firmware** creates exactly one
  `downloads` row (kind `firmware`, status `queued`, linked to the firmware, queued for sync with
  its audit entry) and opens **More → Download tracker** → **Update status** (bottom sheet) moves it
  to `downloading` → **Track a download** adds a manual entry with a SHA-256 checksum → **Checksum
  result → Matches the official checksum** stores `checksumVerified = true` → **Remove** on that
  card deletes only that entry and leaves the firmware entry untouched. No file is downloaded and
  no external browser is opened.

## Postgres migration / RLS validation

`scripts/validate_migrations.sh` runs against a disposable local PostgreSQL 16 database:

1. `supabase/tests/00_shim.sql` creates stand-ins for the Supabase-managed schemas (`auth.users`,
   `auth.uid()`, `storage.buckets`, `storage.objects`, `storage.foldername`, roles `anon`,
   `authenticated`, `service_role`).
2. Applies `supabase/migrations/20261228000100_schema.sql`, `…000200_rls.sql`, `…000300_storage.sql`.
3. Runs `supabase/seed.sql` **twice** to prove idempotency.
4. Runs `supabase/tests/01_rls_test.sql` in a rolled-back transaction. It checks:
   - RLS is enabled on every public table;
   - the new-user trigger creates profiles and technician roles;
   - technicians can create and read their own rows but cannot insert rows owned by another user;
   - duplicate favorites are rejected by the unique constraint;
   - audit logs are append-only and only visible to the owner;
   - catalog writes and privilege escalation through `user_roles` are blocked for technicians;
   - anonymous access cannot read customer data;
   - a second technician cannot read the first technician's data;
   - an admin can manage the catalog and roles, and can read profiles;
   - profile self-update is limited to the user's own row;
   - storage policies only allow the owner's `<uid>/…` folder.
5. Prints table and seed row counts (expects 25 tables), then drops the database.

Result on this machine: **passed** on a local PostgreSQL 16 cluster with `PGPORT=5433`. This is a
real Postgres 16 execution of the SQL, but it is **not** a live Supabase project: PostgREST, GoTrue
JWT issuance, hosted triggers and Realtime are not exercised. See
[SUPABASE_SETUP.md](SUPABASE_SETUP.md) section 9.

## Android builds

```bash
export ANDROID_HOME=/opt/android
flutter build apk --debug --no-pub
flutter build apk --release --no-pub
ls -l build/app/outputs/flutter-apk/
```

Notes from this environment:

- First Gradle run was slow (overlay filesystem, dependency download and extraction).
- `app_links` is pinned to 6.2.0 (see DEVELOPMENT.md) because 6.4.1 fails Gradle configuration with
  Flutter 3.24.5. With that override both APK builds succeed in CI (see "Latest run" above). The
  local sandbox rebuild did not complete within a reasonable time because of memory/disk
  contention, so use a normal developer machine or CI to produce APKs.
- The release APK is signed with the debug keystore (`signingConfigs.debug`) so it is installable
  for testing. It is **not** a production signing setup; see [SECURITY.md](SECURITY.md).
- No emulator or physical device was attached, so the APK has not been installed or launched on
  Android in this environment. Installation and on-device smoke testing remain manual steps.

## Not verified here (and how to verify)

| Area | Why not verified | How to verify |
| --- | --- | --- |
| USB host enumeration, permission prompt, mode classification on real hardware | No Android phone/OTG hardware attached | Install the debug APK on a phone, open Devices → Connected devices, plug in a test phone with different cables/modes and compare with `lsusb` on a workstation |
| ADB probe (`probeAdb`) against a real phone | No device; needs USB debugging enabled and RSA authorization on the target | Connect your own phone, tap **Grant USB access**, accept the RSA prompt on the phone, then tap **Probe with ADB (read-only getprop)**; verify model/build/SoC hints |
| Live Supabase sign-up, sign-in, reset, sync | No hosted project or credentials | Follow [SUPABASE_SETUP.md](SUPABASE_SETUP.md) sections 2–7 and repeat the two-device scenario |
| Android Keystore-backed secure storage on device | Plugin compiles; runtime Keystore only exists on Android | Save server config in Settings, restart the app, verify configuration persists |
| Notification/background behaviour, battery savers, OEM process killers | No device | Manual soak test with scheduled sync and queued edits |
| Deep link / password-reset redirect | Reset flow asks the user to use the emailed link in a browser | Configure redirect URLs in Supabase Auth if a deep link flow is added |

## Reproducing everything in CI

`.github/workflows/ci.yml` defines two jobs:

- **`flutter`** — on `ubuntu-latest`: checkout, JDK 17 (Temurin), Flutter 3.24.5, `flutter pub get`,
  `dart format --set-exit-if-changed lib test`, `flutter analyze`, `flutter test`,
  `flutter build apk --debug --no-pub`, `flutter build apk --release --no-pub`, then uploads both
  APKs as workflow artifacts.
- **`postgres`** — a `postgres:16` service container; checks out the repo, installs the PostgreSQL
  client, then runs `./scripts/validate_migrations.sh` with `PGHOST=127.0.0.1 PGPORT=5432
  PGUSER=postgres PGPASSWORD=postgres`.

Run the same commands locally before pushing to keep the pipeline green.
