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
- `updated_at` triggers, `handle_new_user()` (creates a `profiles` row and a `technician` role on
  sign-up), `is_admin()` (`security definer`, reads `user_roles`), and RLS enabled on every table.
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

## 4. Auth configuration

In **Authentication → Providers → Email**:

- Enable Email. Keep "Confirm email" on for production (the app tells users to confirm before
  signing in).
- Add your site / redirect URLs if you later use password-reset deep links. The app's reset flow
  currently asks the user to follow the email link in their browser; no deep-link redirect URL is
  required for the built-in flows to work.
- Sign-up metadata (`full_name`, `workshop_name`) is stored by the `handle_new_user` trigger.

The trigger creates `profiles` and a `technician` row in `user_roles` for every new auth user.
Sign-up is intentionally **not** an admin sign-up.

## 5. Granting the admin role

Only admins can write shared catalog tables (notably firmware records). The app never lets a user
grant roles to themselves. As the project owner, promote a technician in the SQL editor:

```sql
insert into public.user_roles (user_id, role)
select id, 'admin' from auth.users where email = 'owner@example.com'
on conflict (user_id) do update set role = 'admin';
```

The technician then signs out and back in (or taps **Refresh** on Profile / reopens the app) so
`AuthController` reloads `is_admin()` and unlocks firmware add / edit / archive / restore.

To revoke admin: `update public.user_roles set role = 'technician' where user_id = '...';`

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

1. Launch, complete onboarding, create an account or sign in with email/password.
2. **More → Sync center → Sync now.** First sync pulls the catalog and pushes any locally queued
   rows; the sync log records pulled/pushed counts.
3. Create a customer and a repair job offline (airplane mode), then go online. The pending counter
   drops after the automatic debounced sync and the rows appear in Supabase Studio.
4. Sign in on a second device with the same account and sync: the rows and later edits appear.
   Deletes propagate as soft deletes (`deleted_at`); favorites and downloads are hard-deleted.
5. Guest mode rows stay local until the user signs in and confirms **Claim workspace**; they are
   then re-owned by the account and queued.

## 8. RLS model (what the database enforces)

| Table group | anon | authenticated technician | admin |
| --- | --- | --- | --- |
| Catalog (brands … application_settings) | `SELECT` (firmware only non-deleted; announcements only active; settings only public) | same `SELECT` | full `SELECT/INSERT/UPDATE/DELETE` |
| `profiles` | none | select / insert / update **own** row | select all |
| `user_roles` | none | select **own** row only; cannot write | manage all rows |
| `customers`, `repair_jobs`, `repair_history`, `device_connections`, `downloads`, `favorites`, `audit_logs` | none | `SELECT/INSERT/UPDATE/DELETE` only rows with `user_id = auth.uid()` | own rows only (unless also the owner) |
| `storage.objects` (`repair-attachments`) | none | paths under `<auth.uid()>/…` only | via authenticated policies |

Additional database guarantees:

- `audit_logs` is append-only for technicians: update and delete are denied by policy; admins can
  read.
- A technician cannot insert or update a row with someone else's `user_id` (`with check`).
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
