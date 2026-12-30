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
| Automated tests | `flutter test` | Pass — 66 tests |
| Postgres migrations + seed + RLS | `PGPORT=5433 ./scripts/validate_migrations.sh` | Pass (local shim; see below) |
| Debug APK | `flutter build apk --debug --no-pub` | **Pass in CI** — `PhoneMasterPro-1.2.0-debug.apk`, 201,193,781 bytes (201.2 MB) |
| Release APK | `flutter build apk --release --no-pub` | **Pass in CI** — `PhoneMasterPro-1.2.0-release-debugsigned.apk`, 60,282,503 bytes (60.3 MB), debug-signed |
| CI workflow | `.github/workflows/ci.yml` — latest: tag `v1.2.0` run [52705377430](https://github.com/saidburte-netizen/Fami-fr/actions/runs/52705377430) | **Green** — Flutter job (format, analyze, 66 tests, both APK builds), release-assets job (APKs attached to Release v1.2.0) and Postgres job all succeeded |
| Real-device run | — | **Not executed** (no device or emulator available) |
| Live Supabase auth / sync | — | **Not executed** (no hosted project credentials; see the live smoke test in SUPABASE_SETUP.md) |

### v1.2.0 — Administrator-controlled authentication (2026-12-30)

Code + docs commit `86a59ea` → PR [#5](https://github.com/saidburte-netizen/Fami-fr/pull/5)
merged to `main` as `d887a35` → tag and GitHub Release
[`v1.2.0`](https://github.com/saidburte-netizen/Fami-fr/releases/tag/v1.2.0) on `d887a35`.

What this version verifies:

- **No public account creation**: the sign-in screen has no Create account / Sign up / Register
  affordance, the legacy `/register` and `/signup` URLs land on sign-in, the guest Profile offers
  **Sign in** only, and `RemoteGateway` has no `signUp` method (`RegisterScreen` is deleted).
- **Sign-in / sign-out / password reset** for accounts created by the owner: the controller tests
  prove the admin role is read from the gateway/database on every sign-in and refresh, a stale
  `profile_is_admin` value is ignored and purged, a restored session starts non-admin until
  verified, and role-check failures fail closed (sign-in errors, restored session stays non-admin).
- **Clear failure message**: `authErrorMessage()` and the sign-in widget flow show "Could not sign
  in" with one message covering a wrong password and a non-existent account (without revealing
  which), plus the note that the project administrator creates accounts.
- **Admin screens gated on the database-verified role**: a non-admin signed-in account sees no
  Admin pill and the firmware editor shows "Administrator access required"; after the database
  grants the role, **Re-check access** unlocks the editor (widget test with `ScriptedGateway`).
- **Database layer** (PostgreSQL 16): new `auth.users` rows get a profile and an `admin` role from
  the trigger (3 fixture accounts → 3 profiles, 3 admins, 0 technicians); `user_roles.role`
  defaults to `admin`; re-running `20261230000100_admin_auth.sql` after demoting everyone and
  deleting a role/profile restores all accounts to `admin` with profiles; a fourth user inserted
  after the migration fires the re-created trigger and gets `admin`; demoted users are still denied
  catalog writes even when JWT claims assert `admin`; the existing RLS owner/admin/isolation tests
  still pass.

Local sandbox (Ubuntu 24.04 aarch64, Flutter 3.24.5 / Dart 3.5.4, PostgreSQL 16):

- `flutter pub get` OK; `dart format --set-exit-if-changed lib test` → 58 files, 0 changed;
  `flutter analyze` → No issues found!; `flutter test` → **66 tests passed** (51 previous + 8
  auth-controller tests in `test/auth_test.dart` + 1 `authErrorMessage` test + 6 auth widget flows
  in `test/widget_test.dart`).
- `PGHOST=127.0.0.1 PGPORT=5433 PGUSER=postgres ./scripts/validate_migrations.sh` → **passed**:
  4 migrations (including `20261230000100_admin_auth.sql`), seed twice, RLS test suite, 25 tables
  (12 brands, 19 processors, 11 devices, 4 firmware, 13 procedures, 18 guides / 115 steps).
- Local APK build was not retried (same memory/disk contention as v1.1.0); APKs were built and
  verified in CI.
- No live Supabase project was available, so hosted account creation in the Dashboard, the hosted
  trigger, hosted sign-in/sign-out/password reset and the Dashboard's **Allow new users to sign up**
  switch were **not** executed end to end. App-side auth uses `ScriptedGateway`; the database side
  uses the local `auth` shim. This remains a manual live smoke test (SUPABASE_SETUP.md §7).

GitHub Actions:

| Run | Trigger / commit | Result |
| --- | --- | --- |
| [52704254601](https://github.com/saidburte-netizen/Fami-fr/actions/runs/52704254601) | push `feat/phone-master-pro` `86a59ea` | Flutter + Postgres green; release-assets skipped |
| [52704276470](https://github.com/saidburte-netizen/Fami-fr/actions/runs/52704276470) | pull_request #5 `86a59ea` | Flutter + Postgres green; release-assets skipped |
| [52705325624](https://github.com/saidburte-netizen/Fami-fr/actions/runs/52705325624) | push `main` `d887a35` (merge of PR #5) | Flutter + Postgres green |
| [52705362006](https://github.com/saidburte-netizen/Fami-fr/actions/runs/52705362006) | push `feat/phone-master-pro` `d887a35` | Flutter + Postgres green |
| [52705377430](https://github.com/saidburte-netizen/Fami-fr/actions/runs/52705377430) | tag `v1.2.0` on `d887a35` | **all three jobs green** — Flutter (format, analyze, 66 tests, debug + release APK), Postgres, Attach APKs to GitHub Release |

APKs built by the tag run (artifact `phone-master-pro-apks`, 123,661,100 bytes zip, artifact digest
`sha256:2f4c3c3488d35f5e2fab509fed72c4038d0cc3df520c3b33b9f5bb72c86da7c6`) and attached to the
release:

| File | Size | SHA-256 (matches `SHA256SUMS.txt` and GitHub asset digest) |
| --- | --- | --- |
| `PhoneMasterPro-1.2.0-release-debugsigned.apk` | 60,282,503 bytes | `d090d4a5cd4cf73337a44e9daa53fd05dee2f337d71e0b32348176af6bd85c43` |
| `PhoneMasterPro-1.2.0-debug.apk` | 201,193,781 bytes | `06ed92dd55539e62c391ce8ed96d212b7332300baf4d38e541393aa688fc78b0` |

The downloaded assets were checked with `sha256sum -c SHA256SUMS.txt` (both OK) and match the
GitHub asset digests above. `apkanalyzer` on the release APK: package `com.phonemasterpro.app`,
versionName `1.2.0`, versionCode `3`, minSdk `23`, targetSdk `34`; debug APK reports versionName
`1.2.0`, versionCode `3`; `assets/flutter_assets/assets/seed/catalog.json` is bundled.
`apksigner verify` passes for the release APK (v1 + v2 schemes, signer `CN=Android Debug`, expected
for a debug-signed release) and for the debug APK. The release APK's `lib/arm64-v8a/libapp.so` was
searched for the new auth strings ("Accounts are created by the project administrator", "There is
no self-registration", "Administrator access required", "Re-check access", "Could not sign in" —
all present) and the removed registration heading ("Create your account" — absent). Neither APK
has been installed or launched on a phone or emulator.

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
- `authErrorMessage()` maps raw Supabase Auth errors to clear user-facing text: wrong password,
  unknown account / `user not found` and `invalid_credentials` share one message that does not
  reveal whether an email exists and explains that accounts are created by the project
  administrator; unconfirmed email, invalid email format, rate limiting, network failures, empty
  input and unknown messages are also covered.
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

### `test/auth_test.dart` — administrator-controlled authentication controller

Uses `ScriptedGateway` (`test/fake_gateway.dart`), a configurable `RemoteGateway` whose `admin`
flag stands in for the `public.user_roles` row and which counts every role check. A stale
`profile_is_admin = 1` value is seeded in SQLite to prove it is never trusted.

1. Sign-in loads the role from the gateway/database, ignores and purges the local role hint;
   `refreshProfile()` re-reads the role after it is granted and after it is revoked on the server.
2. Sign-in stores no admin role in local storage; after revocation the next sign-in is non-admin.
3. A restored online session starts with `isAdmin = false` and is verified with the database before
   admin access turns on.
4. If the role check fails on restore, admin access stays off (fail closed) until a later refresh
   succeeds.
5. If the role check fails during sign-in, sign-in fails closed and stays signed out.
6. A failed sign-in returns the clear message, stays signed out and not busy; an unconfigured
   backend explains what is missing without calling the gateway.
7. Sign-out clears the session, role, cached profile and legacy keys and calls the gateway.
8. Password reset is delegated to the backend; its success, errors and unconfigured state are
   surfaced.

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
- Sign-in screen has no public account creation: no Create account / Sign up / Register text, the
  "no self-registration" note is shown, and navigating to legacy `/register` or `/signup` stays on
  the sign-in screen.
- Password recovery opens from **Forgot password?**, sends the reset link to the backend, shows
  "Check your inbox" and returns to sign-in.
- A failed sign-in shows the inline "Could not sign in" callout with the clear message and stays
  on the sign-in screen (not signed in, not admin).
- An administrator signs in (role verified through the gateway), sees the Admin pill and the
  Administrator badge on Profile, signs out through the confirmation dialog and lands back on
  sign-in with no session or role.
- A signed-in account without the admin role sees no Admin pill; direct navigation to the firmware
  editor shows "Administrator access required" with no form; once the database grants the role,
  **Re-check access** verifies it and unlocks the editor.
- The guest Profile screen offers **Sign in** only (no account-creation button).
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
2. Applies `supabase/migrations/20261228000100_schema.sql`, `…000200_rls.sql`, `…000300_storage.sql`
   and `…20261230000100_admin_auth.sql`.
3. Runs `supabase/seed.sql` **twice** to prove idempotency.
4. Runs `supabase/tests/01_rls_test.sql` in a rolled-back transaction. It checks:
   - RLS is enabled on every public table;
   - **new accounts become administrators automatically**: fixture `auth.users` rows are inserted
     with no manual role writes, and the trigger produces a profile and an `admin` row for each
     one (3 profiles, 3 `admin` roles, 0 technicians); `user_roles.role` defaults to `admin`;
   - **existing accounts are backfilled**: after demoting everyone to `technician` and deleting
     one role row and profile, the test re-runs `20261230000100_admin_auth.sql` inside the
     transaction and asserts every account is restored as `admin` with a profile, proving the
     migration is idempotent and repairs legacy data;
   - inserting a new `auth.users` row after the migration fires the re-created trigger and grants
     `admin`, then the row is removed and the counts are verified;
   - technicians (explicitly demoted or role-less in the test) can create and read their own rows
     but cannot insert rows owned by another user;
   - duplicate favorites are rejected by the unique constraint;
   - audit logs are append-only and only visible to the owner;
   - catalog writes and privilege escalation through `user_roles` are blocked for non-admins,
     **even when the request JWT claims `role: admin` / `is_admin: true`** — only the
     `user_roles` row counts;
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
| Hosted Supabase auth (Dashboard account creation → admin trigger, sign-in, sign-out, password reset, sync) and the Dashboard's "Allow new users to sign up" switch | No hosted project or credentials; the app-side flows were tested with `ScriptedGateway` and the database side on local Postgres 16 with the auth shim | Follow [SUPABASE_SETUP.md](SUPABASE_SETUP.md) sections 2–7, keep **Allow new users to sign up** off, create accounts in Dashboard → Users → Add user, repeat the two-device scenario |
| Android Keystore-backed secure storage on device | Plugin compiles; runtime Keystore only exists on Android | Save server config in Settings, restart the app, verify configuration persists |
| Notification/background behaviour, battery savers, OEM process killers | No device | Manual soak test with scheduled sync and queued edits |
| Deep link / password-reset redirect | Reset flow asks the user to use the emailed link in a browser | Configure redirect URLs in Supabase Auth if a deep link flow is added |

## Reproducing everything in CI

`.github/workflows/ci.yml` defines three jobs:

- **`flutter`** — on `ubuntu-latest`: checkout, JDK 17 (Temurin), Flutter 3.24.5, `flutter pub get`,
  `dart format --set-exit-if-changed lib test`, `flutter analyze`, `flutter test`,
  `flutter build apk --debug --no-pub`, `flutter build apk --release --no-pub`, writes
  `SHA256SUMS.txt` next to the APKs and uploads them as the `phone-master-pro-apks` artifact.
- **`postgres`** — a `postgres:16` service container; checks out the repo, installs the PostgreSQL
  client, then runs `./scripts/validate_migrations.sh` with `PGHOST=127.0.0.1 PGPORT=5432
  PGUSER=postgres PGPASSWORD=postgres`.
- **`release-assets`** — on version tags `v*` (or `workflow_dispatch` with `release_tag`): downloads
  the Flutter artifact and attaches the APKs plus `SHA256SUMS.txt` to the GitHub Release.

Run the same commands locally before pushing to keep the pipeline green.
