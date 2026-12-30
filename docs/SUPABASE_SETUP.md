# Supabase setup

Phone Master Pro is offline-first: **Supabase is optional**. Without it the app runs from the
bundled catalog, stores everything in SQLite and simply keeps changes queued locally. Follow this
guide when you want cloud accounts, shared catalog updates and sync between devices.

> **Never put the `service_role` / secret key in the app.** The mobile client only ever uses the
> project URL and the **anon (publishable)** key. Row Level Security (RLS) is what protects data;
> the anon key is designed to be shipped in clients.

## 1. What you need

- A Supabase project (any plan) with the `auth`, `storage` and `postgres` services enabled.
- One of:
  - the Supabase CLI (`supabase link --project-ref <ref>` then `supabase db push`), or
  - `psql` access to the project's Postgres connection string (Session pooler / direct connection).
- The files in this repository:
  - `supabase/migrations/20261228000100_schema.sql` — 25 tables, constraints, indexes, triggers
  - `supabase/migrations/20261228000200_rls.sql` — grants, RLS policies, new-user trigger
  - `supabase/migrations/20261228000300_storage.sql` — private `repair-attachments` bucket + policies
  - `supabase/migrations/20261230000100_admin_auth.sql` — administrator role for every new Auth
    user (trigger), administrator backfill for all existing accounts, no automatic technicians
  - `supabase/seed.sql` — idempotent seed generated from the same catalog as the app bundle

## 2. Apply the schema

### Option A — Supabase CLI (recommended)

```bash
supabase link --project-ref YOUR_PROJECT_REF
supabase db push          # applies supabase/migrations/*.sql in filename order
```

The CLI's migration history table records what was applied. Do not edit a migration that has
already been pushed to a shared project; add a new migration instead.

### Option B — psql

Connect as the `postgres` role (the database owner) and run in order:

```bash
export DATABASE_URL='postgresql://postgres:...@db.YOUR_PROJECT.supabase.co:5432/postgres'
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/20261228000100_schema.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/20261228000200_rls.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/20261228000300_storage.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/20261230000100_admin_auth.sql
```

**Do not run `supabase/tests/00_shim.sql` on a real Supabase project.** That file only exists to
stand in for Supabase-managed `auth` / `storage` schemas during local validation. On a real project
those schemas, the `anon` / `authenticated` roles and `auth.uid()` already exist.

### What the migrations create

- **16 catalog tables**: `brands`, `processors`, `devices`, `device_processors`, `firmware`,
  `firmware_download_sources`, `drivers`, `servicing_tools`, `tool_compatibility`,
  `diagnostic_categories`, `diagnostic_procedures`, `repair_guides`, `repair_guide_steps`,
  `fault_codes`, `announcements`, `application_settings`.
- **2 account tables**: `profiles`, `user_roles`.
- **7 per-technician tables**: `customers`, `repair_jobs`, `repair_history`, `device_connections`,
  `downloads`, `favorites`, `audit_logs` (all carry `user_id uuid not null references auth.users`).
- `updated_at` triggers, `handle_new_user()` (creates a `profiles` row and an **`admin`** role in
  `user_roles` for every new `auth.users` row), `user_roles.role` defaulting to `admin`,
  `is_admin()` (`security definer`, reads `user_roles`), and RLS enabled on every table.
- Migration `20261230000100_admin_auth.sql` replaces `handle_new_user()` and the
  `on_auth_user_created` trigger so every new Supabase Auth account — whether created in the
  Dashboard, with the Admin API or by SQL — automatically receives the administrator role. It also
  backfills a profile and the `admin` role for every account that already exists in `auth.users`.
  No technician account is ever created automatically. The `technician` value stays valid in the
  check constraint only so an administrator can explicitly demote an account later.
- The private `repair-attachments` storage bucket (10 MB limit; `image/jpeg`, `image/png`,
  `image/webp`, `application/pdf`), with per-user folder policies keyed on
  `<auth.uid()>/<repair-job-id>/<filename>`.

## 3. Seed the shared catalog

```bash
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/seed.sql
```

Every statement uses `on conflict ... do nothing`, so the seed is idempotent and safe to re-run.
It contains verified-only content only: official firmware pages, drivers, tools, guides, fault
codes, diagnostic procedures and app settings. Ids are deterministic UUIDv5 values shared with
`assets/seed/catalog.json`, so a device that was seeded offline and then syncs merges rows instead
of duplicating them.

To regenerate both artifacts after editing the Python catalog sources under `tool/`:

```bash
python3 tool/generate_seed.py
```

## 4. Auth configuration (administrator-controlled accounts)

The app has **no public registration**: there is no sign-up screen, route, button or gateway method.
The project owner is the only source of accounts.

In **Authentication**:

1. **Turn off public sign-up.** In Authentication → Sign In / Providers (labelled "User Signups"
   in some Dashboard versions) disable **Allow new users to sign up**. This step is mandatory:
   the database trigger grants the administrator role to *every* new `auth.users` row, so if
   public sign-up stayed enabled anyone holding the (public) anon key could create an
   administrator account through the Auth API. The app itself never calls sign-up; this dashboard
   setting closes the direct API path.
2. **Enable the Email provider** with email + password sign-in. Keep "Confirm email" on unless
   you confirm accounts yourself when creating them.
3. **Create each account manually**: Authentication → Users → **Add user** → *Create new user*,
   enter the email and a strong password, and tick **Auto confirm user** (otherwise the person
   must confirm via email first, and the app shows "This account has not confirmed its email
   address yet"). Dashboard-created users fire the same `on_auth_user_created` trigger, so they
   become administrators immediately. `full_name` / `workshop_name` metadata can be left empty;
   the user can fill in the profile after signing in.
4. **Password resets**: the sign-in screen's **Forgot password?** link asks Supabase to email a
   reset link. No deep-link redirect URL is needed for the built-in flow; add your site URL if
   you later use a redirect.

Never create accounts from the app or expose a sign-up proxy: the only account-creation paths are
the Supabase Dashboard / Admin API operated by the owner (with the `service_role` key, which must
never be shipped in the app).

## 5. The administrator role

Every account created by the owner is an administrator — there is no manual promotion step:

- the `on_auth_user_created` trigger inserts `(new.id, 'admin')` into `public.user_roles` and
  creates the matching `profiles` row;
- migration `20261230000100_admin_auth.sql` backfills `admin` for every existing `auth.users`
  account (and a profile if one was missing).

Check the result in the SQL editor:

```sql
select u.email, r.role
from auth.users u
left join public.user_roles r on r.user_id = u.id
order by u.created_at;
```

Every row should show `admin`. If an account somehow has no role, re-running the migration file
(or `insert into public.user_roles (user_id, role) values ('<uuid>', 'admin') on conflict
(user_id) do update set role = 'admin';`) restores it.

**How the app uses the role.** On sign-in and on each refresh, `SupabaseGateway.isAdmin()` asks
the database (`select role from public.user_roles where user_id = auth.uid() and role = 'admin'`).
The returned role is never written to local storage: restored sessions start non-admin and are
re-verified with the database; if the check fails, sign-in fails and a restored session stays
non-admin. The firmware add / edit / archive / restore controls and the firmware editor route are
only available to a database-verified administrator, and the editor offers **Re-check access**
otherwise. `AuthState.isAdmin` is a UI convenience only — the server-side RLS policies call
`public.is_admin()`, so a tampered client gains nothing.

**Optional demotion.** An account can be demoted for emergency lockout:

```sql
update public.user_roles set role = 'technician' where user_id = '<uuid>';
```

A demoted account can still sign in and use its own workshop data (owner-only policies) but every
admin-only write is rejected by RLS and the firmware editor shows "Administrator access required".
No account is created as a technician automatically.

## 6. Point the app at the project

Two equivalent ways:

1. **On device (recommended for testers):** More → Settings → Server & sync → enter the project
   URL (`https://YOUR-PROJECT.supabase.co`) and the **anon** key. Save. Credentials are stored in
   `flutter_secure_storage` (Android Keystore-backed), and the SDK is re-initialised at runtime.
   Only `https://` project URLs are accepted.
2. **At build time:**

   ```bash
   flutter build apk --release \
     --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
   ```

   Cleared credentials fall back to these compile-time defaults (if any).

Where to find them: Project Settings → API → **Project URL** and **anon public** key. Never copy
the `service_role` key into the app or into a commit.

## 7. Verify from the app

1. In the Supabase Dashboard (**Authentication → Users → Add user → Create new user**, with
   **Auto confirm user** ticked) create the account you will use. Launch the app, complete
   onboarding and sign in with that email/password. The sign-in screen has no registration link;
   a wrong password or unknown email shows the same clear failure message. After signing in the
   Profile screen shows the **Administrator** badge and Library → Firmware center offers
   **Add firmware record**.
2. **More → Sync center → Sync now.** First sync pulls the catalog and pushes any locally queued
   rows; the sync log records pulled/pushed counts.
3. Create a customer and a repair job offline (airplane mode), then go online. The pending counter
   drops after the automatic debounced sync and the rows appear in Supabase Studio.
4. Sign in on a second device with the same account and sync: the rows and later edits appear.
   Deletes propagate as soft deletes (`deleted_at`); favorites and downloads are hard-deleted.
5. Guest mode rows stay local until the user signs in and confirms **Claim workspace**; they are
   then re-owned by the account and queued.

## 8. RLS model (what the database enforces)

| Table group | anon | authenticated non-admin (demoted `technician` or no role row) | admin (`user_roles.role = 'admin'`) |
| --- | --- | --- | --- |
| Catalog (brands … application_settings) | `SELECT` (firmware only non-deleted; announcements only active; settings only public) | same `SELECT` | full `SELECT/INSERT/UPDATE/DELETE` |
| `profiles` | none | select / insert / update **own** row | select all |
| `user_roles` | none | select **own** row only; cannot write | manage all rows |
| `customers`, `repair_jobs`, `repair_history`, `device_connections`, `downloads`, `favorites`, `audit_logs` | none | `SELECT/INSERT/UPDATE/DELETE` only rows with `user_id = auth.uid()` | own rows only (unless also the owner) |
| `storage.objects` (`repair-attachments`) | none | paths under `<auth.uid()>/…` only | via authenticated policies |

Every account the owner creates is an administrator (see section 5), so the middle column only
applies to an account explicitly demoted in `public.user_roles`, or one whose role row is missing.
Those accounts keep their own workshop data but are denied every admin-only operation.

Additional database guarantees:

- Role checks come only from `public.user_roles` via `public.is_admin()`; role claims in a JWT or
  anything the client displays are ignored by RLS (the test suite grants `admin` role claims to a
  demoted user and confirms catalog writes are still rejected).
- `audit_logs` is append-only: update and delete are denied by policy; admins can read all rows.
- Any authenticated user cannot insert or update a row with someone else's `user_id` (`with check`).
- Duplicate favorite per `(user_id, entity_type, entity_id)` is rejected by a unique index.
- `is_admin()` is `security definer` with a fixed `search_path`; execute is granted to `anon` and
  `authenticated` only (needed inside policies).

These rules are exercised by `supabase/tests/01_rls_test.sql`.

## 9. Local validation without a Supabase project

`scripts/validate_migrations.sh` creates a disposable database on a local PostgreSQL 16 instance,
installs the shim (`00_shim.sql`), applies all migrations, runs `seed.sql` twice, executes the RLS
test suite and drops the database. Use only a disposable local/CI cluster:

```bash
# example: local cluster on port 5433
PGHOST=127.0.0.1 PGPORT=5433 PGUSER=postgres ./scripts/validate_migrations.sh
```

Expected tail: `OK: migrations, seed idempotency and RLS tests passed.`

What this validates: SQL syntax, foreign keys/constraints, trigger behaviour, seed idempotency,
25 public tables, and every RLS policy against simulated `anon` / `authenticated` roles. What it
does **not** validate: Supabase's hosted PostgREST layer, GoTrue, JWT handling, Realtime, or
dashboard-only features. A live project should be smoke-tested with section 7 above.
