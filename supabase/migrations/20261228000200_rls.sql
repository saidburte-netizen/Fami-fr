-- Phone Master Pro - 0002 functions, triggers, row level security and grants
-- Security model:
--   * Shared catalog: public read, admin-only writes (public.is_admin()).
--   * Profiles / roles: read own, update own profile; roles are admin-managed only.
--   * Workshop data (customers, jobs, history, connections, downloads, favorites, diagnostics): owner-only.
--   * Audit logs: append-only for the owning user; admins may read.

-- ============================================================================ helper functions
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.user_roles ur
    where ur.user_id = auth.uid() and ur.role = 'admin'
  );
$$;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, email, full_name, workshop_name)
  values (
    new.id,
    new.email,
    nullif(btrim(coalesce(new.raw_user_meta_data ->> 'full_name', '')), ''),
    nullif(btrim(coalesce(new.raw_user_meta_data ->> 'workshop_name', '')), '')
  )
  on conflict (id) do nothing;

  insert into public.user_roles (user_id, role)
  values (new.id, 'technician')
  on conflict (user_id) do nothing;

  return new;
end;
$$;

-- Keep the email in sync when Supabase Auth changes it.
create or replace function public.handle_user_email_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.profiles set email = new.email where id = new.id;
  return new;
end;
$$;

revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

drop trigger if exists on_auth_user_email_changed on auth.users;
create trigger on_auth_user_email_changed
  after update of email on auth.users
  for each row execute function public.handle_user_email_change();

-- ============================================================================ updated_at triggers
do $$
declare
  t text;
begin
  foreach t in array array[
    'profiles', 'user_roles', 'brands', 'processors', 'devices', 'firmware',
    'firmware_download_sources', 'drivers', 'servicing_tools', 'diagnostic_categories',
    'diagnostic_procedures', 'repair_guides', 'fault_codes', 'announcements',
    'application_settings', 'customers', 'repair_jobs', 'repair_history',
    'device_connections', 'downloads'
  ]
  loop
    execute format('drop trigger if exists set_updated_at on public.%I', t);
    execute format(
      'create trigger set_updated_at before update on public.%I for each row execute function public.set_updated_at()',
      t
    );
  end loop;
end;
$$;

-- ============================================================================ enable RLS everywhere
alter table public.profiles enable row level security;
alter table public.user_roles enable row level security;
alter table public.brands enable row level security;
alter table public.processors enable row level security;
alter table public.devices enable row level security;
alter table public.device_processors enable row level security;
alter table public.firmware enable row level security;
alter table public.firmware_download_sources enable row level security;
alter table public.drivers enable row level security;
alter table public.servicing_tools enable row level security;
alter table public.tool_compatibility enable row level security;
alter table public.diagnostic_categories enable row level security;
alter table public.diagnostic_procedures enable row level security;
alter table public.repair_guides enable row level security;
alter table public.repair_guide_steps enable row level security;
alter table public.fault_codes enable row level security;
alter table public.device_connections enable row level security;
alter table public.repair_jobs enable row level security;
alter table public.customers enable row level security;
alter table public.repair_history enable row level security;
alter table public.downloads enable row level security;
alter table public.favorites enable row level security;
alter table public.announcements enable row level security;
alter table public.application_settings enable row level security;
alter table public.audit_logs enable row level security;

-- ============================================================================ profiles & roles
create policy profiles_select_own on public.profiles
  for select to authenticated using (id = auth.uid());
create policy profiles_admin_select on public.profiles
  for select to authenticated using (public.is_admin());
create policy profiles_insert_own on public.profiles
  for insert to authenticated with check (id = auth.uid());
create policy profiles_update_own on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

create policy user_roles_select_own on public.user_roles
  for select to authenticated using (user_id = auth.uid());
create policy user_roles_admin_all on public.user_roles
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- ============================================================================ shared catalog (public read, admin write)
create policy brands_select on public.brands for select using (true);
create policy brands_admin on public.brands for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy processors_select on public.processors for select using (true);
create policy processors_admin on public.processors for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy devices_select on public.devices for select using (true);
create policy devices_admin on public.devices for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy device_processors_select on public.device_processors for select using (true);
create policy device_processors_admin on public.device_processors for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy firmware_select on public.firmware for select using (deleted_at is null or public.is_admin());
create policy firmware_admin on public.firmware for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy firmware_download_sources_select on public.firmware_download_sources for select using (true);
create policy firmware_download_sources_admin on public.firmware_download_sources for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy drivers_select on public.drivers for select using (true);
create policy drivers_admin on public.drivers for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy servicing_tools_select on public.servicing_tools for select using (true);
create policy servicing_tools_admin on public.servicing_tools for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy tool_compatibility_select on public.tool_compatibility for select using (true);
create policy tool_compatibility_admin on public.tool_compatibility for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy diagnostic_categories_select on public.diagnostic_categories for select using (true);
create policy diagnostic_categories_admin on public.diagnostic_categories for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy diagnostic_procedures_select on public.diagnostic_procedures for select using (true);
create policy diagnostic_procedures_admin on public.diagnostic_procedures for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy repair_guides_select on public.repair_guides for select using (true);
create policy repair_guides_admin on public.repair_guides for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy repair_guide_steps_select on public.repair_guide_steps for select using (true);
create policy repair_guide_steps_admin on public.repair_guide_steps for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy fault_codes_select on public.fault_codes for select using (true);
create policy fault_codes_admin on public.fault_codes for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy announcements_select on public.announcements
  for select using (public.is_admin() or (active and (expires_at is null or expires_at > now())));
create policy announcements_admin on public.announcements for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy application_settings_select on public.application_settings
  for select using (is_public or public.is_admin());
create policy application_settings_admin on public.application_settings for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- ============================================================================ owner-only workshop data
create policy customers_owner on public.customers
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy repair_jobs_owner on public.repair_jobs
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy repair_history_owner on public.repair_history
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy device_connections_owner on public.device_connections
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy downloads_owner on public.downloads
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy favorites_owner on public.favorites
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ============================================================================ audit logs (append-only)
create policy audit_logs_owner_insert on public.audit_logs
  for insert to authenticated with check (user_id = auth.uid());
create policy audit_logs_select on public.audit_logs
  for select to authenticated using (user_id = auth.uid() or public.is_admin());

-- ============================================================================ grants
grant usage on schema public to anon, authenticated;

-- Read access for both roles (RLS decides which rows are visible).
grant select on all tables in schema public to anon, authenticated;

-- Authenticated writes; RLS policies restrict rows. audit_logs stays append-only.
grant insert, update, delete on table
  public.profiles, public.user_roles,
  public.brands, public.processors, public.devices, public.device_processors, public.firmware,
  public.firmware_download_sources, public.drivers, public.servicing_tools, public.tool_compatibility,
  public.diagnostic_categories, public.diagnostic_procedures, public.repair_guides, public.repair_guide_steps,
  public.fault_codes, public.announcements, public.application_settings,
  public.customers, public.repair_jobs, public.repair_history, public.device_connections,
  public.downloads, public.favorites
to authenticated;

grant insert, select on table public.audit_logs to authenticated;
revoke update, delete, truncate on table public.audit_logs from authenticated, anon;

-- Service role (server-side only; never shipped in the Flutter app) bypasses RLS.
grant all on all tables in schema public to service_role;

-- Seed data (supabase/seed.sql) is applied by the privileged migration/seed role.
