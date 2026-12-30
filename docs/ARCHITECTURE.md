# Architecture

Phone Master Pro is an offline-first Flutter application. SQLite on the device is the working
copy of everything; Supabase is an optional backup, account system and shared catalog server.

## 1. Layers

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│  Presentation (lib/features, lib/widgets)                                    │
│  Screens + shared UI kit. Reads Riverpod providers, never touches SQL or HTTP│
├──────────────────────────────────────────────────────────────────────────────┤
│  State (lib/state)                                                           │
│  AuthController · SettingsController · SyncController · DevicesController    │
│  RecoveryController · data_providers (FutureProviders + refreshData)          │
├──────────────────────────────────────────────────────────────────────────────┤
│  Domain / data (lib/data, lib/core)                                          │
│  CatalogRepository · WorkshopRepository · SyncService · RemoteGateway        │
│  DiagnosticEngine · Validators · USB/ADB protocol helpers · formatters · ids  │
├──────────────────────────────────────────────────────────────────────────────┤
│  Platform (lib/platform, android/.../MainActivity.kt)                        │
│  AppDatabase (sqflite) · UsbService (MethodChannel usb_host) · secure storage │
└──────────────────────────────────────────────────────────────────────────────┘
```

### Bootstrap

`main()` opens the SQLite database (`AppDatabase.open`), reads optional Supabase credentials from
secure storage (`ConfigStore`) with `--dart-define=SUPABASE_URL/SUPABASE_ANON_KEY` as fallback,
initialises the Supabase SDK if configured, and puts the result in a `Bootstrap` object that is
injected through `bootstrapProvider.overrideWithValue`. If the database fails to open or the
Supabase SDK fails to initialise, the app still starts and shows an honest message on the splash
screen; online features simply stay unavailable.

`PhoneMasterProApp` is a `MaterialApp.router` whose `GoRouter` (in `lib/app/router.dart`) redirects
between `/splash`, onboarding, login, forgot-password and the five-branch
`StatefulShellRoute.indexedStack` (Home, Devices, Jobs, Library, More). There is no registration
route: legacy `/register` and `/signup` URLs redirect to sign-in (or home when already signed in).
Redirects react to auth and settings state through a `ChangeNotifier` refresh listenable.

### State management

- Riverpod 2 `StateNotifierProvider`s for mutable controllers, `FutureProvider`s (and `.family`
  variants) for queries.
- After any local mutation a screen calls `refreshData(ref)`: it bumps `refreshTickProvider`
  (invalidating all list/detail providers), refreshes the pending count and schedules a debounced
  sync (`SyncController.scheduleSync`). Offline, the debounce just refreshes the pending counter.
- `databaseProvider`, `catalogRepositoryProvider`, `workshopRepositoryProvider`, `gatewayProvider`
  and `connectivityProbeProvider` are overridable, which is how tests swap in a temporary database,
  a fake gateway and a fake connectivity signal.

### Authentication and administrator access

Authentication is administrator-controlled. There is no public sign-up: the app has no
registration screen or route (`Routes.register` is gone and old `/register` / `/signup` links
redirect to sign-in or home), and `RemoteGateway` exposes no `signUp` method. The project owner
creates every account manually in Supabase Authentication; in-app, users can sign in, sign out
and request a password reset. Sign-in failures are mapped by `authErrorMessage()` to a clear
message that covers a wrong password and an account that does not exist.

Migration `20261230000100_admin_auth.sql` makes the `on_auth_user_created` trigger grant the
`admin` role in `public.user_roles` for every new `auth.users` row and backfills every existing
account; no account is created as a technician. The database role is the single source of truth,
and the app only reads it from the database:

- `SupabaseGateway.signIn()` calls `isAdmin()` (a `select` on `public.user_roles` for `auth.uid()`)
  before returning the user, and propagates failures so sign-in fails closed.
- `AuthController._restore()` never reads a role from local storage. A restored session starts
  with `isAdmin = false` and calls `refreshProfile()`, which asks the gateway/database for the
  role before enabling anything. The legacy `profile_is_admin` key is purged, never read.
- `AuthController.refreshProfile()` is also triggered by the firmware center's "Re-check
  administrator access" action and the firmware editor's "Re-check access" button.
- Screens only use `AuthState.isAdmin` (the database-verified value) to decide what to show;
  RLS policies calling `public.is_admin()` decide what actually succeeds on the server.

## 2. Local database (SQLite)

Three kinds of tables share one database (`lib/data/local/app_database.dart`, schema version 1):

1. **Shared catalog** (read-mostly): `brands`, `processors`, `devices`, `device_processors`,
   `firmware`, `firmware_download_sources`, `drivers`, `servicing_tools`, `tool_compatibility`,
   `diagnostic_categories`, `diagnostic_procedures`, `repair_guides`, `repair_guide_steps`,
   `fault_codes`, `announcements`, `application_settings`.
2. **Per-technician workshop data** (synced, owned by `user_id`): `customers`, `repair_jobs`,
   `repair_history`, `device_connections`, `downloads`, `favorites`, `audit_logs`.
3. **Local-only data**: `unlocking_workflows` (bundled reference content), `diagnostic_sessions`
   (Recovery Assistant history), `kv` (settings, session flags, sync bookmarks) and `sync_queue`.

List-like fields (symptoms, steps, decision trees, connection types, audit details…) are stored as
JSON text and decoded by the models. Booleans are `INTEGER 0/1`. Timestamps are UTC ISO-8601
strings, so lexicographic comparison equals chronological comparison.

### Seeding

On startup `AppDatabase` reads `assets/seed/catalog.json`. Seeding is idempotent and versioned via
`kv.seed_version`; catalog rows are inserted if missing and refreshed only when the incoming row is
newer. Firmware rows are treated specially: a locally edited (`dirty = 1`) firmware record is never
overwritten by a seed run, and remote rows overwrite it only when strictly newer.

### Repositories

- **CatalogRepository** — queries/search over the catalog, guide steps, procedures, plus admin
  firmware mutations (`saveFirmware`, `softDeleteFirmware`, `restoreFirmware`) that set `dirty = 1`
  and enqueue the row.
- **WorkshopRepository** — every mutation writes inside a transaction and calls
  `AppDatabase.enqueue(txn, table, rowId, op)`. `enqueue` first deletes any existing queue entry
  for the same `(table, row_id)`, so repeated edits collapse into a single pending operation — the
  queue length is the number of rows needing sync, not the number of edits.
  Deletes of customers/jobs/connections are soft (`deleted_at`) and cascade locally as documented
  in the method (e.g. deleting a customer unlinks their jobs, mirroring `ON DELETE SET NULL`).
  Favorites and downloads are hard-deleted locally and enqueued as `delete`. Favorites use
  deterministic UUIDv5 ids derived from `userId|entityType|entityId`, so two devices creating the
  same bookmark converge instead of conflicting. Firmware added to the download tracker from a
  firmware record uses a deterministic id from `userId|firmware|firmwareId`; manually added
  documents/guides use random UUIDs. The tracker is a checklist only — no file is ever fetched by
  the app.
  `claimGuestData(userId)` re-owns all guest rows (`user_id = 'local-guest'`) for the signed-in
  account, re-keys favorites, de-duplicates against existing account favorites and queues
  everything.

## 3. Diagnostics safety invariant

`DiagnosticEngine` (`lib/core/diagnostic_engine.dart`) validates every decision tree:

- structural: start node exists, no unknown option targets, no dead ends, no cycles, questions have
  options, outcomes have titles;
- safety: **no outcome with `requires_flash = true` may be reachable from the start without first
  passing a node with a non-empty `checkpoint`**.

The generator (`tool/generate_seed.py`) runs the same checks before writing the seed, so an unsafe
procedure cannot be shipped. The 13 procedures all start at a node carrying the `basic_checks`
checkpoint. In the UI, the checkpoint node is presented as an explicit gate; `RecoveryController`
additionally tracks `passedCheckpoint` and sets `flashBlocked = true` if a flashing outcome were
ever reached without it (defence in depth — the UI then refuses to present it as a recommendation).
Outcomes that recommend firmware work link to the workstation workflow (`WorkstationWorkflowCard`),
never to an on-device flashing action.

## 4. USB / ADB platform channel

`MainActivity.kt` exposes a `MethodChannel("com.phonemasterpro.app/usb_host")` with four methods:

| Method | Purpose | Permissions |
| --- | --- | --- |
| `getSystemInfo` | Android version / SDK / device name for the About & Connected devices screens | none |
| `listUsbDevices` | Enumerate attached USB devices with vendor/product id, manufacturer/model strings, interface classes and whether permission is already granted | none (enumeration only) |
| `requestUsbPermission` | Requests the standard Android USB permission for one device id (system dialog; returns the user's answer; no USB endpoint access happens here) | runtime USB permission dialog |
| `probeAdb` | Raw USB control/bulk transfer implementing the ADB handshake (CNXN → AUTH → OPEN `shell:getprop`, read response) for the **selected** device; returns the `getprop` dump | requires granted permission; the user must have enabled USB debugging on their own phone |

`lib/core/usb_protocol.dart` is pure Dart and unit tested: interface classification
(`UsbInterfaceRef`, `classifyUsbDevice`), ADB banner parsing (`parseAdbBanner`), `getprop` dump
parsing and hardware hint extraction. `UsbConnectionKind` distinguishes ADB, fastboot, MTP, PTP,
EDL (`0x05C6:0x9008`), MediaTek BROM/preloader (`0x0E8D`), Samsung, Apple, UNISOC, mass storage and
RNDIS. Restricted service modes (EDL, BROM, download mode) are only **classified and described**:
the app never opens an EDL/BROM/download-mode session, never sends download or erase commands, and
`canProbeAdb` is false for those modes. The channel only ever probes ADB on devices already
authorised for ADB; the probe is read-only (`getprop`).

The Kotlin channel has not been exercised on physical hardware in this build (none was
available); see `docs/TESTING.md`.

## 5. Sync engine

`SyncService` works on top of `RemoteGateway`, an abstraction with two implementations:
`SupabaseGateway` (PostgREST selects/upserts/deletes against the 25-table schema) and
`UnconfiguredGateway` (clear error when no project is configured). Tests use a fake gateway.

### Pull (before push)

1. User tables are pulled in FK order: customers → repair_jobs → repair_history →
   device_connections → downloads → favorites → audit_logs. `since` is the last successful sync
   start time (or `null` for a full resync).
2. For each remote row:
   - missing locally → insert (unless the row id has a pending local hard delete, so an
     in-flight delete is never undone by the pull);
   - present locally and remote `updated_at` is strictly newer → remote wins, local row is
     replaced and **a pending local edit for that row is cancelled** (counted as a conflict);
   - present locally, local dirty and local is the same age or newer → keep local; it will be
     pushed in the same run (last write wins);
   - present locally, local clean → accept the remote mapping (converges even if the local clock
     is ahead).
   - `audit_logs` are append-only: an existing id is never duplicated or overwritten.
3. Shared catalog tables are pulled next (16 tables, including firmware). `firmware` keeps local
   dirty edits unless the remote row is strictly newer.
4. On a **full** sync, clean local rows in hard-delete tables (`favorites`, `downloads`) that no
   longer exist remotely and are not queued are removed.

### Push (queue-driven)

1. Only rows present in `sync_queue` are considered; the queue is grouped per table and pushed in
   FK order (customers → … → audit_logs), then `firmware`.
2. Hard deletes (`favorites`, `downloads`) are sent first via `deleteRows`.
3. Rows belonging to another workspace (e.g. guest rows while signed in) are skipped and stay
   queued until claimed; `SyncResult.skipped` reports how many.
4. Upserts are sent in batches of 200. `audit_logs` use `ignoreDuplicates: true` (append-only,
   idempotent retries).
5. After the request, the dirty flag is cleared **only if the row still has the timestamp that was
   sent** (no `updated_at` column: only if the row still exists). If the technician edited the row
   while the request was in flight, the newer queue entry survives for the next run; the count is
   reported as skipped.
6. Client-side defence in depth: a pulled row whose `user_id` differs from the signed-in user is
   rejected with an error instead of being imported.

### Timestamps, failures, logs

`since` (kv `last_sync_at`) advances only after a fully successful run. Any exception aborts the
run, returns `SyncResult(ok: false, error: …)` with partial counts, and leaves unpushed queue
entries intact for retry; upserts are idempotent by `id`, so retries never duplicate rows. Each
run appends a summary to `kv.sync_log` (last 25 entries) shown in the Sync Center.

`SyncController` wraps the service for the UI: connectivity probe (`ConnectivityProbe`), debounced
auto sync after edits, sync on reconnect, manual sync / full resync, pending counter and last
error, plus a guard against concurrent runs. Guest sessions never sync; `claimGuestData` moves
guest rows to the account and schedules a sync.

## 6. Catalog pipeline

`tool/` holds the catalog as Python modules (`seed_catalog.py`, `seed_diagnostics.py`,
`seed_guides.py`, `seed_common.py`). `python3 tool/generate_seed.py` writes both
`assets/seed/catalog.json` and `supabase/seed.sql`. Ids are deterministic UUIDv5 values derived
from a natural key, so local seed, SQL seed and remote rows agree. The generator enforces the
diagnostic safety invariant and the verified-only rule for firmware records (official source URL,
verification status, `verified = true` only when backed by a real source page).

## 7. Database schema and RLS

`supabase/migrations/20261228000100_schema.sql` creates the 25 public tables, constraints,
indexes and updated-at triggers. The 25 tables are:

- **16 catalog tables**: `brands`, `processors`, `devices`, `device_processors`, `firmware`,
  `firmware_download_sources`, `drivers`, `servicing_tools`, `tool_compatibility`,
  `diagnostic_categories`, `diagnostic_procedures`, `repair_guides`, `repair_guide_steps`,
  `fault_codes`, `announcements`, `application_settings`.
- **2 account tables**: `profiles`, `user_roles`.
- **7 user-data tables**: `customers`, `repair_jobs`, `repair_history`, `device_connections`,
  `downloads`, `favorites`, `audit_logs`.

`20261228000200_rls.sql` enables row-level security everywhere:

- catalog tables: `SELECT` for everyone (firmware only non-deleted rows unless admin), all writes
  require `public.is_admin()` (checked against `user_roles`);
- user tables: owner-only using `user_id = auth.uid()`;
- `audit_logs`: owner insert/select only, no update/delete path;
- `profiles`: own row select/insert/update, admins can read all; `user_roles`: own role visible,
  admins manage; a trigger on `auth.users` creates the profile and prevents non-admin role
  escalation;
- `updated_at` is maintained by trigger on update.

`20261230000100_admin_auth.sql` completes the administrator-controlled model: the
`on_auth_user_created` trigger inserts the `admin` role (and a profile) for every new
`auth.users` row, `user_roles.role` defaults to `admin`, and the migration backfills every
existing account. `technician` remains allowed only for explicit demotion; the RLS policies from
`0002` already call `public.is_admin()`, which reads the role row for `auth.uid()`, so no policy
depends on anything the client sends. The migration is idempotent and is re-run inside the RLS
test suite to prove the backfill.

`20261228000300_storage.sql` creates a private `repair-attachments` bucket with per-user folder
policies (`(storage.foldername(name))[1] = auth.uid()::text`) for photos/documents. The Flutter app
does not upload attachments yet; this is server-side groundwork.

## 8. Key design decisions

- **SQLite is the source of truth**; every screen works with zero network. Supabase is a
  replication target, never required for a single feature.
- **Seed is generated from one source** (Python) so the asset and SQL cannot drift.
- **Safety is enforced twice** (generator + Dart engine) for diagnostics, and once more in the UI
  controller.
- **No on-device destructive operations** exist anywhere, so there is nothing to "accidentally"
  enable.
- **Guest data is local-only until explicitly claimed**, preventing silent uploads from a shared
  bench phone.
