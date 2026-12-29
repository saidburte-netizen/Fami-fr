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
| Automated tests | `flutter test` | Pass — 47 tests |
| Postgres migrations + seed + RLS | `PGPORT=5433 ./scripts/validate_migrations.sh` | Pass (local shim; see below) |
| Debug APK | `flutter build apk --debug --no-pub` | First Gradle run hit the `:app_links` 6.4.1 configuration error; fixed by pinning `app_links` 6.2.0. The rebuild was still compiling in the local environment at first push — see the final delivery report for the confirmed status. CI runs the same build independently. |
| Release APK | `flutter build apk --release --no-pub` | Pending local confirmation — see the final delivery report; CI runs the same build independently. |
| CI workflow | `.github/workflows/ci.yml` | Included; runs format, analyze, tests, both APK builds and the Postgres validation on GitHub Actions |
| Real-device run | — | **Not executed** (no device or emulator available) |
| Live Supabase sync | — | **Not executed** (no project credentials) |

Exact artifact sizes, timings and log excerpts from the latest run are in the final delivery report.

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
  Flutter 3.24.5. With that override the configuration error is resolved; the local rebuild is very
  slow in this memory- and disk-constrained environment, so build outcomes are recorded in the final
  delivery report and independently checked by the CI workflow.
- The release APK is signed with the debug keystore (`signingConfigs.debug`) so it is installable
  for testing. It is **not** a production signing setup; see [SECURITY.md](SECURITY.md).
- No emulator or physical device was attached, so the APK has not been installed or launched on
  Android in this environment (see the final delivery report for the local build outcome).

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
