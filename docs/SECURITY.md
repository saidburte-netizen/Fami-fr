# Security notes

This document describes the security posture of Phone Master Pro, what is intentionally **not**
implemented, and what must be changed before a production release.

## 1. Safety boundary (no destructive or bypass features)

Phone Master Pro is a repair-workstation assistant. It deliberately contains no code that flashes,
erases, unlocks or bypasses a phone. Specifically, there is no implementation of:

- on-device flashing, partition write, `fastboot flash`, Download-mode / Odin / EDL / BROM /
  MediaTek SP Flash Tool transfer, or Firehose / programmer loading;
- FRP bypass, lock-screen bypass, account bypass, IMEI or serial rewriting;
- bootloader unlock exploit execution, test-point short instructions for bypass, or leaked
  manufacturer credentials.

What the app does instead:

- enumerates USB devices and classifies their mode (ADB, fastboot, MTP, PTP, EDL, BROM, Samsung,
  Apple, UNISOC) from **read-only** USB descriptors;
- opens a read-only ADB shell session **only** for a device the user explicitly granted permission
  to, and only runs `getprop`;
- documents flashing and unlocking as **workstation** workflows (official tools, verified official
  firmware source pages, preflight checklist, local non-blocking checklist state) and records what
  the technician did.

The Unlocking Center only lists owner-authorised official routes (manufacturer bootloader unlock
programmes, carrier unlock through the carrier, account recovery through Google/Samsung/Apple
official channels). It explicitly tells the user not to use bypass services.

The Diagnostics engine enforces at runtime (and the seed generator enforces at build time) that a
flash-recommending outcome cannot be reached without first passing a `basic_checks` safety
checkpoint. See `lib/core/diagnostic_engine.dart` and the `diagnostic engine safety` tests.

Any future contribution that adds on-device flashing, bypass or credential-bypass behaviour is out
of scope for this project.

## 2. Secrets and credentials

- **Never commit** a Supabase `service_role` key, database password, personal access token or
  signing keystore. `.gitignore` excludes build output, `.dart_tool`, local properties and common
  keystore patterns if added; reviewers should still check `git diff --cached` before committing.
- The app only accepts a Supabase **project URL** and the **anon (publishable)** key. The UI warns
  the user not to paste the `service_role` key. Data protection relies on RLS, not on hiding the
  anon key.
- **Public sign-up must be disabled in the Supabase Dashboard** (Authentication → Sign In /
  Providers → *Allow new users to sign up* off). Migration 0004 grants the administrator role to
  every new `auth.users` row, so if the hosted sign-up endpoint were left enabled, anyone holding
  the public anon key could create an administrator account through the Auth API. The Flutter app
  contains no sign-up UI, route or gateway method; the Dashboard switch closes the direct API
  path. This setting is outside the repository and must be verified on the live project.
- The URL and anon key entered in Settings are stored with `flutter_secure_storage` 9.2.4
  (Android Keystore-backed encryption at rest), under the keys `pmp_supabase_url` and
  `pmp_supabase_anon_key`.
- Compile-time values passed with `--dart-define=SUPABASE_URL/SUPABASE_ANON_KEY` are embedded in
  the APK in plain form. That is acceptable for the anon key (it is designed to be public) and is
  not acceptable for any secret key.
- Supabase Auth session tokens are held by the Supabase SDK's local session storage
  (`SharedPreferences` via the SDK's default local storage on Android). They are user session
  tokens, not server secrets; signing out clears the session.
- Validators require `https://` for Supabase URLs and all official catalog URLs. The Android
  manifest does not enable cleartext traffic.

## 3. Database and RLS model

All 25 tables in the `public` schema have Row Level Security enabled. Summary:

| Data | anon | authenticated non-admin (`technician` or no role row) | admin (`user_roles.role = 'admin'`) |
| --- | --- | --- | --- |
| Shared catalog (16 tables) | read public rows (firmware: non-deleted only; announcements: active only; settings: `is_public`) | same | read + insert / update / delete |
| `profiles` | none | select / insert / update own row | select all |
| `user_roles` | none | select own row only | manage all |
| Workshop tables: `customers`, `repair_jobs`, `repair_history`, `device_connections`, `downloads`, `favorites`, `audit_logs` | none | select / insert / update / delete rows where `user_id = auth.uid()` | own rows only |
| Storage `repair-attachments` | none | objects under `<auth.uid()>/…` | same as non-admin unless also owner |

Details and caveats:

- **Administrator-controlled accounts.** There is no public registration anywhere in the app:
  `RegisterScreen`, `Routes.register`, the "Create account" buttons and `RemoteGateway.signUp`
  were removed (legacy `/register` and `/signup` links redirect to sign-in or home). Accounts are
  created only by the project owner in Supabase Authentication. `authErrorMessage()` turns
  Supabase's `Invalid login credentials` (returned for both a wrong password and an unknown email)
  into a clear message that names both causes and explains who creates accounts.
- **Every account is an administrator, granted by the database.** Migration
  `20261230000100_admin_auth.sql` makes `handle_new_user()` (the `on_auth_user_created` trigger on
  `auth.users`) insert `(new.id, 'admin')` into `public.user_roles`, changes the `user_roles.role`
  default to `admin`, and backfills `admin` for every existing `auth.users` account (plus a
  missing profile). No trigger, default or migration creates technician accounts.
  `technician` remains a valid value only so an administrator can explicitly demote an account;
  it grants no admin rights.
- **Role checks are database reads, never frontend values.** `SupabaseGateway.isAdmin()` queries
  `public.user_roles` for `user_id = auth.uid() and role = 'admin'` on every call and propagates
  errors. `AuthController` does not cache the role in SQLite (the legacy `profile_is_admin` key is
  purged and never read); a restored session starts with `isAdmin = false` and is re-verified with
  the database, so an offline or failed check leaves admin access off. Sign-in fails closed if the
  role query fails. The firmware editor and admin catalog actions are only shown for the verified
  role and offer **Re-check access** otherwise.
- **RLS is still the enforcement point.** `is_admin()` is `security definer` with
  `set search_path = public`, and reads `user_roles` so policies do not recurse. Execute is granted
  to `anon` and `authenticated`; the function only returns a boolean for the current `auth.uid()`.
  Forging `isAdmin` in the client only changes which buttons appear; admin-only catalog writes
  still fail the `public.is_admin()` policies. RLS ignores role hints in JWT claims or request
  settings.
- `handle_new_user()` and `handle_user_email_change()` are `security definer` triggers on
  `auth.users`; they only create/update the matching profile and the `admin` role row.
- A non-admin cannot escalate their role: `user_roles` has no insert/update policy for
  non-admins and `user_id` is the primary key. Only verified admins may manage roles.
- Insert/update policies for workshop tables use `with check (user_id = auth.uid())`, so a client
  cannot create or move a row into another user's account.
- `audit_logs` is append-only (select/insert own; no update/delete policy); admins may read.
- `favorites` has a unique index on `(user_id, entity_type, entity_id)`.
- The sync service additionally rejects any remote row whose `user_id` does not match the signed-in
  user, as defense in depth (tested in `sync_service_test.dart`).

Validation: `supabase/tests/01_rls_test.sql` exercises these policies against PostgreSQL 16 with a
local auth/storage shim (see TESTING.md). This has not been run against a live Supabase project in
this environment; do that before relying on it in production.

## 4. Guest mode and local data

- Offline/guest mode uses the reserved local `user_id = 'local-guest'`. Guest rows are never
  pushed to the server until the user signs in and confirms **Claim workspace**, which re-owns
  them locally and queues them. Sync skips guest rows otherwise.
- Diagnostic sessions and local `kv` data stay on the device and are never synced.
- All local data lives in the app's private SQLite database and app sandbox; there is no export to
  shared storage. Uninstalling the app removes it. Device backups are governed by the OS defaults
  (the app does not explicitly opt out of Android auto-backup).
- Soft deletes keep a `deleted_at` tombstone so deletions can sync; the row payload remains on
  device/server until a future purge. This is a privacy consideration if a device is transferred.
- Repair attachments storage bucket is provisioned by migration `0003`, but the current UI does
  not upload attachments; it stores metadata URLs only.

## 5. Network and WebView

- No WebView is used. External links open in the user's browser via `url_launcher`.
- The app makes HTTPS requests only to the configured Supabase project (and none when
  unconfigured, apart from opening URLs the user taps).
- Downloads are not fetched by the app: the Download tracker records items to fetch from official
  pages (title, source URL, expected checksum, status and checksum match/mismatch entered by the
  technician); clicking opens the official page in the browser. No background downloader, file
  picker or sideloaded executable exists.
- Android manifest requests only `INTERNET`, `ACCESS_NETWORK_STATE` and optional
  `android.hardware.usb.host` feature (not required). It does not request storage, location,
  contacts or phone-state permissions.

## 6. Android build and signing

- `android/app/build.gradle` currently signs the **release** build with `signingConfigs.debug`
  so CI artifacts can be installed for testing. The debug keystore is public and shared; this
  build must **not** be published to Google Play or distributed as a trusted release.
- Before public distribution:
  1. Generate a private upload keystore, keep it out of git, and provide it to CI via secrets.
  2. Replace `signingConfig = signingConfigs.debug` with a release signing config fed by
     `key.properties` (not committed).
  3. Enable code shrinking/obfuscation as appropriate and review the merged manifest.
- The app uses `minSdk 23`, `targetSdk 34`, `compileSdk 36`, AGP 8.7.3, Gradle 8.9, Kotlin 1.9.25.
- Builds are reproducible from source with the public toolchain; no prebuilt native libraries are
  checked in.
- The app runs in debug mode only when built with `--debug`; CI artifacts include a debug APK for
  testers and a release-mode APK (debug-signed) for smoke tests.

## 7. USB / ADB attack surface

- `listUsbDevices` reads descriptors through the public Android `UsbManager` API.
- `requestUsbPermission` uses a `PendingIntent` for a package-scoped broadcast action
  `com.phonemasterpro.app.USB_PERMISSION`; the receiver is registered dynamically and validates the
  device id before returning. On Android 14+ the intent is created with `FLAG_MUTABLE` where
  required by the USB permission flow; the receiver is not exported and is unregistered after the
  answer.
- `probeAdb` only runs on a device for which Android granted USB permission, and only sends:
  CNXN (version 0x01000001, max payload 4096, banner `host::features=cmd`), AUTH signature
  using a 2048-bit RSA key generated in the Android Keystore (alias `pmp_adb_key`; the private key
  never leaves the Keystore and is used through `Signature`), and `OPEN shell:getprop`. It parses
  the returned properties and closes the USB interface afterwards. It does not send shell commands
  other than `getprop` and does not implement `exec`, push/pull or file transfer.
- The ADB public key generated by the app is not an account credential for any service; it only
  authenticates the app as an ADB host to the user's own phone after the user accepts the RSA
  prompt on the phone.

## 8. Threat notes and limitations

- **Rooted/jailbroken device**: an attacker with root can read app sandbox data and the SQLite DB;
  the app does not implement tamper detection or DB encryption. Use Android's file-based encryption
  and device locks.
- **Public sign-up left enabled in Supabase (critical misconfiguration)**: the database trigger
  promotes every new `auth.users` row to administrator. The app has no sign-up path, but anyone
  with the project URL and anon key could call the Auth API directly while "Allow new users to
  sign up" is on. Keep it off and re-check it after project changes; create accounts only through
  the Dashboard / Admin API.
- **Every account is an administrator by design**: create accounts only for trusted staff and
  give each person their own account. A compromised account can edit shared catalog rows. Use
  strong unique passwords, delete departed staff accounts in Supabase Auth, and demote an account
  in `public.user_roles` if it must keep personal data but lose admin rights (RLS then blocks
  catalog writes).
- **Lost/stolen device**: Auth session and cached catalog/workshop data remain until sign-out or
  app data clear. Users should sign out on shared devices.
- **Malicious catalog data from a compromised admin account**: admins can write catalog rows,
  including URLs. URL fields only allow `https://` via the app validators, and external pages open
  in the system browser, but content correctness (official firmware pages) depends on admin
  discipline. The bundled seed only carries verified official-source rows.
- **Local sync races**: conflict resolution is last-write-wins by `updated_at` at row granularity.
  Concurrent edits to the same row on two devices can lose the earlier edit; see ARCHITECTURE.md.
- **Time skew**: LWW relies on device clocks; a badly skewed clock can win or lose conflicts.
- **No certificate pinning**: the app relies on the Android system trust store and Supabase TLS.
- **No live Supabase validation yet**: migrations and RLS were tested on local PostgreSQL with a
  shim, so hosted-specific behaviours (PostgREST role switching, GoTrue JWT claims) still need a
  live-project security review before production.
- **Release signing**: debug-signed artifact is for testing only (see section 6).
