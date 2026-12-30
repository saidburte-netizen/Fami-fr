# Phone Master Pro

A professional Android phone-repair workspace built with Flutter. Phone Master Pro combines a
verified technical catalog (processors, phone models, firmware records, drivers, guides, fault codes
and guided diagnostics), a customer / repair-job / history workflow, USB inspection and an
offline-first sync engine.

**The app runs fully offline out of the box.** The bundled catalog ships as a JSON asset and is
loaded into an on-device SQLite database on first launch. Cloud accounts and multi-device sync via
Supabase are optional and can be configured later in **More → Settings** (or at build time).

> ## Safety boundary (by design)
> Phone Master Pro **does not flash, erase, unlock or bypass anything on a phone**. There is no
> on-device flashing, EDL / BROM / Download-mode / fastboot / Odin transfer, FRP bypass, IMEI
> repair or lock-screen bypass code anywhere in this repository. The app identifies USB modes,
> prepares and documents the workstation workflow, links official tools and manufacturer-signed
> firmware pages, and records what was done. Flashing and unlocking are explicitly workstation
> procedures in this app.

---

## Feature overview

| Area | What it does |
| --- | --- |
| **Onboarding & auth** | Welcome tour, sign in / sign out / password reset for **administrator-created accounts** with Supabase, or **Continue offline** to open a guest workspace immediately. There is no public registration: the project owner creates every account in Supabase Authentication, a database trigger grants the administrator role, and admin access is verified against the database (never a local flag). |
| **Dashboard** | Active job and ready-for-pickup counts, catalog highlights, announcements from the catalog, quick actions, sessions in progress, saved items. |
| **Devices & diagnostics** | Phone models with brand filter and search, Processor Center (vendor, architecture, process node, GPU, USB modes, identification and recovery notes), device ↔ processor links, and the Recovery Assistant with 13 guided decision trees. |
| **Recovery Assistant** | Step-by-step symptom triage. Every procedure starts at a **basic-checks safety checkpoint**; any outcome that recommends flashing is unreachable until the checkpoint has been confirmed. Sessions are saved to local history. |
| **Connected devices** | Real Android USB host inspection through a Kotlin platform channel: list USB devices, classify ADB / fastboot / MTP / PTP / EDL (Qualcomm 9008) / MediaTek BROM / Samsung / Apple / UNISOC modes, request USB permission, and probe your **own** phone over ADB (`getprop` dump parsed for model, build, SoC hints). Recognised phone details can be saved as a connection record and used to prefill a repair job. |
| **Jobs** | Repair jobs with status pipeline (intake → diagnosing → awaiting parts → in repair → testing → ready → delivered / cancelled), priority, IMEI last 4 digits, diagnosis, estimated cost, notes; timeline history; customers with soft delete; recent history and audit log. |
| **Library** | Offline search across the catalog; Knowledge base guides with warnings, tools and ordered steps; Firmware Center (verified official-source records, filters by brand / model / codename, admin add / edit / archive / restore); Flashing Center with workstation workflow and a local preflight checklist; Unlocking Center with owner-authorised official routes only; Driver library and servicing tools with compatibility; Fault codes; bookmarks. |
| **Download tracker** | A checklist for files you fetch yourself from official sources on a workstation — the app never downloads or flashes anything. Track firmware straight from a firmware record, add documents or guides, follow status (to fetch → fetching on workstation → checking checksum → fetched / problem / cancelled), record whether the published checksum matched, open the official source, edit or remove entries. Entries sync with the account and are hard-deleted like favorites. |
| **Sync** | SQLite-first offline engine: coalesced queue per row, pull-then-push sync ordered for foreign keys, last-write-wins conflict resolution by `updated_at`, soft deletes, hard deletes for favorites/downloads, guest workspace claim, automatic debounced sync after edits, connectivity awareness, manual sync / full resync and a sync log. |
| **More** | Profile, workspace / guest claim, Download tracker, Sync center, Settings (theme, server configuration, storage info, replay onboarding), About (version, catalog counts, runtime status, licences). |

The UI is responsive: five bottom tabs on phones, a navigation rail from 900 px wide, dark and
light themes (dark navy / cyan by default).

---

## Technology

- **Flutter 3.24.5 / Dart 3.5.4**, Material 3
- **flutter_riverpod 2.6.1** — state management and dependency injection
- **go_router 14.8.1** — `StatefulShellRoute.indexedStack` with five branches and nested routes
- **sqflite 2.4.1** — on-device SQLite (the source of truth)
- **supabase_flutter 2.15.4** (PostgREST + GoTrue) — optional backend
- **flutter_secure_storage 9.2.4** — Supabase URL / anon key at rest on device (Keystore-backed)
- **Kotlin platform channel** `com.phonemasterpro.app/usb_host` — USB host enumeration, permission, ADB probe
- **url_launcher**, **connectivity_plus**, **crypto**, **uuid**, **intl**, **path**, **path_provider**, **package_info_plus**
- Tests use **sqflite_common_ffi** (in-memory and temp-file SQLite)
- No `shared_preferences`, no Rust, no native binary blobs in the repository.

Package / application id: `com.phonemasterpro.app` · minSdk 23 · targetSdk 34 · compileSdk 36.

---

## Getting started

Requirements: Flutter 3.24.5 (Dart 3.5.4), Android SDK (compile SDK 36, build-tools for API 34+),
JDK 17.

```bash
flutter pub get
flutter run                     # debug on a connected Android device
```

Build artifacts:

```bash
flutter build apk --debug
flutter build apk --release     # currently signed with the debug keystore — see SECURITY.md
```

The release APK is written to `build/app/outputs/flutter-apk/app-release.apk`.

### Optional: connect Supabase

Either enter the project URL and **anon (publishable)** key in **More → Settings → Server & sync**,
or bake compile-time defaults in at build time:

```bash
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
```

Never embed the `service_role` key in the app. Full backend setup — schema, RLS, seed, storage
bucket and verification — is in **[docs/SUPABASE_SETUP.md](docs/SUPABASE_SETUP.md)**.

The app remains fully usable when Supabase is not configured: offline login, guest workspace and
all local features work; online sign-in and sync explain what is missing.

### Accounts and administrator access

- **No public account creation.** The registration screen, route, buttons and the sign-up method
  in the backend gateway were removed. Old `/register` / `/signup` links redirect to sign-in (or
  home when already signed in).
- **Accounts are created by the project owner** in Supabase Authentication (Dashboard → Users →
  Add user, or the Admin API). In-app, users can only sign in, sign out and request a password
  reset. A failed sign-in shows a clear message that covers a wrong password and an account that
  does not exist.
- **Every account is an administrator.** Migration `20261230000100_admin_auth.sql` makes the
  `auth.users` insert trigger grant the `admin` role in `public.user_roles` and backfills every
  existing account. No technician accounts are created automatically.
- **The database is the authority.** `AuthController` never reads a role from local storage; on
  sign-in and on every refresh it queries `public.user_roles` through `RemoteGateway.isAdmin()`.
  Restored sessions start with admin access off until the database confirms the role, and a
  failed verification fails closed. Admin screens (firmware add/edit/archive/restore) are gated on
  that verified role, and RLS (`public.is_admin()`) rejects admin-only writes from anyone else
  even if the client claims otherwise.
- **Disable public sign-up in Supabase.** Because the trigger promotes every new Auth user to
  administrator, the dashboard setting *Allow new users to sign up* must be turned **off**. See
  [docs/SUPABASE_SETUP.md](docs/SUPABASE_SETUP.md) section 4.

---

## Repository layout

```text
android/                         Kotlin USB host channel, Gradle config, launcher icons
assets/seed/catalog.json         Bundled catalog generated from tool/ (single source of truth)
assets/branding/                 App icon source images
lib/
  main.dart, app/                Bootstrap, MaterialApp.router, GoRouter, routes
  core/                          Theme, ids, formatters, validators, USB/ADB protocol, DiagnosticEngine
  data/models/                   Immutable models (catalog, workshop)
  data/local/                    SQLite schema + CatalogRepository + WorkshopRepository
  data/remote/                   RemoteGateway (Supabase / unconfigured) + SyncService
  platform/                      USB service + models (MethodChannel bridge)
  state/                         Riverpod controllers and query providers
  features/                      auth, shell, home, devices, diagnostics, jobs, library, more
  widgets/                       Shared UI kit, workstation workflow card, server config card
supabase/migrations/             25 tables, RLS policies, triggers (incl. admin grant), storage policies
supabase/tests/                  Local auth/storage shim + RLS/constraint test suite
supabase/seed.sql                Idempotent seed generated from the same Python catalog
tool/                            Python seed sources + generator → assets/seed/catalog.json + seed.sql
scripts/validate_migrations.sh   Disposable-Postgres validation (migrations, seed idempotency, RLS)
test/                            Unit, database, sync, and widget tests
docs/                            Architecture, setup, testing, security, technical assessment
```

---

## Verification

```bash
dart format --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
flutter build apk --release
PGPORT=5432 ./scripts/validate_migrations.sh   # disposable local Postgres with the test shim
```

Current verified results (local sandbox Ubuntu 24.04 aarch64 + GitHub Actions, Flutter 3.24.5):

- `dart format --set-exit-if-changed lib test` — clean
- `flutter analyze` — no issues
- `flutter test` — 66 tests passing (core safety/unit incl. auth error messages, download-tracker
  model/constraint checks, SQLite repositories, sync engine with a fake gateway, auth controller
  role-verification tests, widget flows covering sign-in / sign-out / password reset / no public
  sign-up / DB-verified admin gating and the download tracker)
- `scripts/validate_migrations.sh` against PostgreSQL 16 (local shim, port 5433, and CI) — passed,
  including the new-account trigger, the existing-account administrator backfill, role-claim
  spoofing denial and the administrator RLS checks
- APK builds — debug (201.2 MB) and release (60.3 MB, debug-signed) built and verified in GitHub
  Actions (Flutter + Postgres jobs green for v1.0.0 in run 52542937360, for v1.1.0 in tag run
  52559382458, and for **v1.2.0** in tag run
  [52705377430](https://github.com/saidburte-netizen/Fami-fr/actions/runs/52705377430), which also
  attached the APKs to the release). The local sandbox Gradle rebuild was stopped after 45+ minutes
  of memory/disk contention, so local build completion is not claimed. Sizes, SHA-256 hashes and
  full evidence are in **[docs/TESTING.md](docs/TESTING.md)**.
- Release APKs — attached to [release v1.2.0](https://github.com/saidburte-netizen/Fami-fr/releases/tag/v1.2.0)
  (`PhoneMasterPro-1.2.0-release-debugsigned.apk`, `PhoneMasterPro-1.2.0-debug.apk`,
  `SHA256SUMS.txt`); v1.1.0 assets remain on
  [release v1.1.0](https://github.com/saidburte-netizen/Fami-fr/releases/tag/v1.1.0) and v1.0.0
  assets on [release v1.0.0](https://github.com/saidburte-netizen/Fami-fr/releases/tag/v1.0.0).

---

## Documentation

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — layers, data model, offline/sync design, safety invariants
- [docs/SUPABASE_SETUP.md](docs/SUPABASE_SETUP.md) — backend deployment, RLS model, seed, verification
- [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) — local toolchain, commands, regenerating the seed, extending the app
- [docs/TESTING.md](docs/TESTING.md) — test strategy, what is covered, what could not be executed here
- [docs/SECURITY.md](docs/SECURITY.md) — secrets, storage, release signing, RLS model, threat notes
- [docs/TECHNICAL_ASSESSMENT.md](docs/TECHNICAL_ASSESSMENT.md) — honest capability and limitation review

## Limitations (short version)

- **No hardware was available to this build**: USB host inspection and ADB probing compile and are
  covered by protocol-layer unit tests, but have not been exercised against a physical phone.
- **No live Supabase project was available**: Postgres migrations, RLS and seed idempotency were
  validated on a local PostgreSQL 16 cluster using a small auth/storage shim; end-to-end sync
  against a real Supabase deployment was not executed here. The sync engine itself is covered by
  tests against an in-memory fake gateway.
- The catalog is intentionally small and verified-only: 12 brands, 19 processors, 11 devices,
  4 Pixel firmware records with official source pages, 5 firmware source pages, 7 drivers, 5
  servicing tools, 11 diagnostic categories, 13 procedures, 18 guides with 115 steps,
  8 fault codes, 3 announcements and 5 unlocking workflow references. It is a foundation to extend,
  not an exhaustive repair database.
- The release APK is signed with the debug keystore so it can be installed for testing; replace it
  with a private release keystore before any public distribution.
