# Technical assessment

An honest assessment of what this build delivers, how far it can be trusted, and what remains
before production use.

## 1. Verdict

Phone Master Pro is a **complete, working, offline-first Flutter application** for repair-shop
intake, customer/job tracking, catalog reference, guided symptom triage and read-only USB/ADB
inspection, with an optional Supabase backend for accounts and multi-device sync.

- Code quality: format-clean, analyzer-clean, 66 automated tests passing, Postgres migrations and
  RLS validated on PostgreSQL 16 (locally and in CI). Debug and release APKs build and pass
  signature/manifest inspection in GitHub Actions CI (v1.0.0 in run 52542937360; v1.1.0 in tag run
  52559382458, attached to the GitHub Release; v1.2.0 in tag run 52705377430, attached to release
  v1.2.0); the local sandbox Gradle rebuild did not complete due to memory/disk contention
  (details in TESTING.md).
- Authentication is administrator-controlled (v1.2.0): there is no public registration anywhere in
  the app; the project owner creates accounts in Supabase Authentication, a database trigger
  grants every new account the administrator role, existing accounts are backfilled, and admin
  access is verified against `public.user_roles` on every sign-in/refresh (never from a local
  flag), with RLS as the server-side enforcement point.
- Scope honesty: everything destructive (flashing, EDL/BROM transfer, FRP/lock bypass) is
  deliberately absent; the app documents workstation workflows instead.
- **Not yet proven in the field**: no physical Android phone and no live Supabase project were
  available in the build environment, so real USB/ADB hardware behaviour, on-device secure storage
  and hosted Supabase sync/RLS are unverified at runtime.

## 2. What was verified

| Area | Evidence |
| --- | --- |
| Static quality | `dart format --set-exit-if-changed lib test` clean; `flutter analyze` → No issues found! |
| Core logic & safety | `test/core_test.dart`: ids, validators (https-only), formatters, diagnostic checkpoint rule, USB mode classification, getprop/ADB banner parsing, `authErrorMessage()` mappings for wrong password / unknown account / unconfirmed email / rate limit / network |
| Local database | `test/database_test.dart`: real SQLite via FFI, seed counts, idempotent seeding, persistence across reopen, catalog/workshop repositories, admin firmware archive/restore, guest claim |
| Auth controller | `test/auth_test.dart` + `test/fake_gateway.dart`: role read from the gateway/database on sign-in and refresh (grant and revoke), stale `profile_is_admin` ignored and purged, restored session starts non-admin until verified, fail-closed on role-check failure, failed sign-in message, sign-out clears state, password reset delegation |
| Sync engine | `test/sync_service_test.dart`: fake gateway, restart persistence, two-device propagation, LWW conflicts, soft/hard deletes, guest skip/claim, retry after failure, row isolation |
| UI flows | `test/widget_test.dart`: onboarding → offline guest workspace, offline job creation + queueing, checkpoint-gated diagnosis → saved result, library search + Flashing Center, download tracker, and auth flows (no public sign-up / legacy `/register` and `/signup` redirect, password recovery, failed sign-in message, admin sign-in → sign-out, non-admin role gate + Re-check access, guest profile offers sign-in only) |
| Backend SQL | `scripts/validate_migrations.sh` on PostgreSQL 16: 4 migrations, seed twice (idempotent), RLS suite, 25 tables; trigger grants `admin` to new `auth.users` rows, re-running the admin migration backfills demoted/role-less accounts, JWT role-claim spoofing is denied |
| Android packaging | **Pass in CI** — both `flutter build apk --debug` (201.2 MB) and `--release` (60.0 MB, debug-signed) succeeded on a GitHub-hosted runner; APKs verified with `apksigner`/`apkanalyzer`; local sandbox build was stopped after 45+ min of resource contention and is not claimed |

Exact counts: 12 brands, 19 processors, 11 devices (with 11 device–processor links), 4 verified
Pixel firmware records, 5 firmware sources, 7 drivers, 5 servicing tools (40 tool compatibility
rows), 11 diagnostic categories,
13 procedures, 18 guides / 115 steps, 8 fault codes, 3 announcements, 3 settings, 5 local unlocking
workflow references.

## 3. What was NOT verified (and why)

1. **Physical USB / ADB behaviour.** `MainActivity.kt` implements USB host enumeration, runtime
   permission, ADB CNXN/AUTH handshake with an Android Keystore RSA key, `OPEN shell:getprop` and
   property parsing. The Dart classification and parsing layers are unit-tested, and the Kotlin
   compiles into the APK, but no cabled phone was attached here. ADB implementations vary across
   OEMs and Android versions; expect to debug edge cases (interface claiming, USB 3 hubs, devices
   that switch modes, or phones that require a different auth step) during hardware bring-up.
2. **Live Supabase (including administrator-controlled auth).** RLS, the new-user trigger, the
   admin backfill and the RLS denial paths were tested against PostgreSQL 16 with a shim for
   `auth`/`storage`; hosted PostgREST, GoTrue tokens and the real `auth.uid()` have not been
   exercised. Account creation by the owner in the Supabase Dashboard, the hosted trigger firing
   there, sign-in/sign-out/password-reset against the Auth service, and the Dashboard's **Allow
   new users to sign up** switch (which must be off and is outside this repository) remain to be
   verified on a live project. The app-side auth flows are covered by widget/controller tests with
   a scripted gateway (`test/fake_gateway.dart`), not against the hosted Auth API. The
   `SupabaseGateway` uses standard PostgREST upserts and selects and is expected to work, but a
   first live run may reveal column/type mismatches or policy details (for example `updated_at`
   formatting on upsert). Treat the first hosted integration as a test milestone.
3. **On-device Keystore.** `flutter_secure_storage` and the Kotlin Android Keystore code compile,
   but key creation/persistence was not executed on a real device or emulator.
4. **End-to-end UI on Android.** Widget tests cover key flows on the host; scrolling, keyboard
   behaviour, narrow-screen wrapping at very large font scales, and real back/gesture navigation
   were not exercised on a device.
5. **Release hardening.** Debug signing, no R8/obfuscation, no app icon screenshot QA on device,
   no Play Store packaging (AAB not built).

## 4. Capability matrix

| Capability | State | Notes |
| --- | --- | --- |
| Offline guest workspace | Implemented, tested | No account needed; full local functionality |
| Administrator-controlled auth (sign-in, sign-out, password reset; no public sign-up) | Implemented, tested with a scripted gateway + SQL; not live-tested | Accounts are created only by the project owner in Supabase Authentication; registration screen/route/buttons and `signUp` are removed; old `/register` and `/signup` links redirect to sign-in; reset sends a Supabase email whose link opens in the browser |
| Administrator role from the database | Implemented, tested (controller, widget gate, Postgres trigger/backfill/RLS); not live-tested | `on_auth_user_created` grants `admin` to every new `auth.users` row; migration backfills existing accounts; no technician auto-creation; app reads `user_roles` on sign-in/refresh and fails closed; **owner must disable "Allow new users to sign up" in the Supabase Dashboard** |
| Local SQLite catalog + seeding | Implemented, tested | 16 catalog tables; idempotent versioned seed |
| Search across catalog | Implemented, tested | Devices, processors, guides, fault codes |
| Processors & devices reference | Implemented | Device ↔ processor links, filters |
| Recovery Assistant (13 guided procedures) | Implemented, tested | Checkpoint-gated flash outcomes; local session history |
| Customers, repair jobs, status pipeline, history | Implemented, tested (CRUD + queue) | Job edit/detail/customer screens; soft delete; recent history & audit entries |
| USB enumeration & classification | Implemented; unit-tested; not hardware-tested | Read-only descriptors |
| USB permission + ADB `getprop` probe | Implemented; unit-tested parsing; not hardware-tested | Only read-only `getprop`; Keystore RSA key |
| Firmware Center | Implemented, tested | Verified records only; admin add/edit/archive/restore; links to official pages |
| Flashing Center | Implemented, tested | Workstation workflow, preflight checklist, no on-device flashing |
| Unlocking Center | Implemented | Owner-authorised official routes only; no bypass |
| Drivers, servicing tools, fault codes | Implemented | Compatibility list, search |
| Bookmarks / saved items | Implemented, tested | Favorites toggle, shown on dashboard |
| Offline queue + sync engine | Implemented, tested with fake gateway | Coalesced queue, LWW, soft/hard deletes, guest claim |
| Automatic sync on connectivity | Implemented; not live-tested | Debounced after local edits; connectivity_plus probe |
| Sync Center (status, log, manual sync, resync) | Implemented | Log kept in `kv` |
| Settings (server config, theme, replay onboarding) | Implemented | URL + anon key in secure storage |
| About screen (version, counts, runtime) | Implemented | Uses package_info_plus |
| Download tracker (firmware / documents / guides checklist) | Implemented, tested | `downloads` table, repository, sync, model-to-constraint test, dedicated screen at More → Download tracker; track from a firmware record, add/edit/remove, status flow, checksum match/mismatch recorded manually, opens official source; never downloads a file |
| Attachment upload UI | **Not implemented** | `repair-attachments` bucket + RLS policies are provisioned in SQL, but there is no upload/browse UI in the app |
| Background / periodic sync | Not implemented | Sync runs on app activity and manual trigger, not via WorkManager |
| Realtime updates | Not implemented | Sync is pull/push on demand; no Realtime websocket subscription |
| On-device flashing/EDL/BROM/FRP bypass | **Intentionally not implemented** | Out of scope by design; no code path exists |

## 5. Architecture assessment

Strengths:

- Clean layering: screens never touch SQL or HTTP; state via Riverpod; repositories encapsulate
  transactions and queueing; remote access behind a `RemoteGateway` interface, which made the sync
  engine testable without a server.
- Single seed source (Python) generating deterministic UUIDv5 ids for both local JSON and Postgres
  SQL removes drift between offline and online data and lets sync merge by primary key.
- Safety invariants are enforced in three places: generator, `DiagnosticEngine`, and the recovery
  controller/UI.
- Seeding and catalog refresh are idempotent, and locally edited firmware is protected from being
  overwritten by older seeds.

Trade-offs and weak spots:

- **Row-level LWW can lose concurrent edits** to the same record from two devices. Acceptable for a
  single-technician-per-account workflow; not suitable for two technicians editing the same job
  simultaneously without adding field-level merge or server-side version checks.
- **Pull is table-by-table with `updated_at > since`**. `favorites` and `audit_logs` have no
  `updated_at`; favorites are pulled in full and audit logs are merged by id. For very large
  accounts this should move to keyset pagination.
- **Guest claim moves rows by rewriting `user_id`** locally and queueing upserts. If the same
  guest data is also claimed on another device (not possible with the current UI), ids would
  collide; deterministic ids mostly avoid duplicates.
- **No local DB encryption.** Data is protected by the Android app sandbox and device encryption.
- **`app_links` pinned to 6.2.0** because 6.4.1 breaks Gradle configuration on Flutter 3.24.5 (see
  DEVELOPMENT.md). Remove the override when upgrading Flutter.
- **Sync status and errors are shown via SnackBars and a log**; there is no background retry
  scheduler, so pending rows sync on next app activity or manual tap.
- **Catalog size is deliberately small** (verified-only). It is a foundation, not an exhaustive
  repair database; expanding it means extending the Python sources and regenerating.

## 6. Security and privacy assessment

- RLS is enabled on all 25 tables and tested: owner-only workshop rows, admin-only catalog writes,
  append-only audit logs, no role self-escalation, per-user storage folders, and denial for a
  demoted account even when its JWT claims carry admin role hints.
- There is no public account creation in the app; every account is created manually by the owner
  and is an administrator by database trigger. The critical operational control is therefore the
  Supabase Dashboard setting **Allow new users to sign up = off** (not enforceable from SQL or this
  repository — see SECURITY.md); an account that must lose admin rights can be demoted in
  `public.user_roles` and is then blocked by RLS.
- Admin UI state comes only from a database-verified role (`isAdmin` is never cached locally);
  forging it in the client would only reveal buttons, because RLS rejects the writes.
- The app only uses the anon key; `service_role` is never referenced.
- Validators reject non-HTTPS URLs.
- USB channel is read-only and permission-gated.
- Open items before production: replace debug signing with a private keystore; run the RLS suite
  against the hosted project; decide on local DB encryption/backup exclusion; add a data retention
  policy for soft-deleted tombstones and diagnostics sessions; add dependency and secret scanning
  in CI (see `.github/workflows/ci.yml` for the current baseline).

## 7. Recommended next steps

1. **Hardware bring-up**: install `app-debug.apk` on a phone, test enumeration with 2–3 target
   phones in ADB / fastboot / MTP / EDL modes; fix OEM-specific ADB handshake issues.
2. **Hosted backend smoke test**: create a Supabase project, apply migrations + seed, turn **Allow
   new users to sign up** off in Authentication, create a user in Dashboard → Users (auto-confirm)
   and confirm the trigger inserted an `admin` row plus profile, sign in / reset password / sign
   out in the app, confirm a demoted account is refused catalog writes, run the
   two-device scenario in SUPABASE_SETUP.md section 7, and add an integration test using a test
   project.
3. **Release engineering**: private signing key in CI secrets, build an AAB, enable R8 with rules,
   add `flutter build appbundle` to CI, tag a version, publish an internal-testing release.
4. **Feature polish**: optional attachment upload using the provisioned bucket, WorkManager-based
   periodic sync, catalog expansion through the Python pipeline, and integration tests on a
   Firebase Test Lab / emulator matrix.
5. **Flutter upgrade**: move to a current Flutter stable, drop the `app_links` override, and
   re-run format/analyze/tests/builds.
