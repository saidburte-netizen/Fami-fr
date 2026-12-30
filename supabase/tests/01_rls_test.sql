-- RLS and constraint tests. Run AFTER 00_shim.sql, migrations and seed.sql.
-- Everything runs in one transaction and is rolled back, so it is safe on a disposable database.
\set ON_ERROR_STOP on
begin;

-- ---------------------------------------------------------------------------- fixture setup (privileged)
-- Test identities are inserted here (not in the shim) so that the auth trigger created by
-- the migrations fires and provisions their profiles and roles. No role is written by
-- hand: every new Supabase Auth account must automatically become an administrator.
insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-1111-4111-8111-111111111111', 'admin@pmp.test', '{"full_name":"Admin Tester","workshop_name":"PMP HQ"}'),
  ('22222222-2222-4222-8222-222222222222', 'tech1@pmp.test', '{"full_name":"Tech One","workshop_name":"Bench A"}'),
  ('33333333-3333-4333-8333-333333333333', 'tech2@pmp.test', '{"full_name":"Tech Two","workshop_name":"Bench B"}')
on conflict (id) do nothing;

insert into public.announcements (id, title, body, severity, active, published_at, expires_at) values
  ('aaaaaaaa-0000-4000-8000-000000000001', 'Hidden draft', 'Should never be visible to non-admins', 'info', false, now(), null),
  ('aaaaaaaa-0000-4000-8000-000000000002', 'Expired notice', 'Expired announcement', 'info', true, now() - interval '10 days', now() - interval '1 day');
insert into public.firmware (id, brand_name, model_name, codename, source_url, verification_status, deleted_at) values
  ('bbbbbbbb-0000-4000-8000-000000000001', 'Google', 'Deleted test entry', 'delcodename', 'https://example.com/deleted', 'community_unverified', now());

-- ---------------------------------------------------------------------------- 1. RLS enabled everywhere
do $$
declare missing text;
begin
  select string_agg(c.relname, ', ' order by c.relname) into missing
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity;
  if missing is not null then
    raise exception 'RLS is not enabled on: %', missing;
  end if;

  if (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
      where n.nspname = 'public' and c.relkind = 'r') <> 25 then
    raise exception 'Expected 25 tables in public schema';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------- 2. auth trigger: every new account is an administrator
do $$
begin
  if (select count(*) from public.profiles) <> 3 then raise exception 'handle_new_user did not create 3 profiles'; end if;
  if (select count(*) from public.user_roles) <> 3 then raise exception 'unexpected number of role rows'; end if;
  if exists (select 1 from public.user_roles where role <> 'admin') then
    raise exception 'new Supabase Auth accounts must automatically receive the administrator role';
  end if;
  if (select role from public.user_roles where user_id = '22222222-2222-4222-8222-222222222222') <> 'admin' then
    raise exception 'trigger did not grant administrator role to a new account';
  end if;
  if (select role from public.user_roles where user_id = '33333333-3333-4333-8333-333333333333') <> 'admin' then
    raise exception 'trigger did not grant administrator role to a new account';
  end if;
  if (select count(*) from public.user_roles where role = 'technician') <> 0 then
    raise exception 'technician accounts must not be created automatically';
  end if;
  if (select column_default from information_schema.columns
      where table_schema = 'public' and table_name = 'user_roles' and column_name = 'role') not like '''admin''%' then
    raise exception 'user_roles.role must default to admin';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------- 2b. existing accounts are backfilled to administrator
-- Simulate accounts that were created before this rule: demote every role to technician
-- and strip one role row and one profile, as an old install could have. Re-running the
-- idempotent migration must bring every existing auth.users account back to administrator.
update public.user_roles set role = 'technician';
delete from public.user_roles where user_id = '33333333-3333-4333-8333-333333333333';
delete from public.profiles where id = '33333333-3333-4333-8333-333333333333';

\ir ../migrations/20261230000100_admin_auth.sql

do $$
begin
  if (select count(*) from public.profiles) <> 3 then raise exception 'backfill did not restore the missing profile'; end if;
  if (select count(*) from public.user_roles) <> 3 then raise exception 'backfill did not restore the missing role row'; end if;
  if exists (select 1 from public.user_roles where role <> 'admin') then
    raise exception 'backfill did not grant the administrator role to every existing account';
  end if;
end;
$$;

-- The re-created trigger must still grant admin to a brand-new account (tested with a
-- throwaway account that is removed again so later counts stay at three identities).
insert into auth.users (id, email, raw_user_meta_data) values
  ('44444444-4444-4444-8444-444444444444', 'new-admin@pmp.test', '{"full_name":"New Admin"}');
do $$
begin
  if (select role from public.user_roles where user_id = '44444444-4444-4444-8444-444444444444') <> 'admin' then
    raise exception 're-created trigger did not grant the administrator role';
  end if;
end;
$$;
delete from auth.users where id = '44444444-4444-4444-8444-444444444444';
do $$
begin
  if (select count(*) from public.profiles) <> 3 or (select count(*) from public.user_roles) <> 3 then
    raise exception 'throwaway account was not cleaned up';
  end if;
end;
$$;

-- For the remaining RLS sections, keep one administrator (admin@pmp.test) and demote the
-- two technicians explicitly. This is the "role revoked on the server" case: their JWT is
-- still valid, but no admin-only operation may succeed based on the client or token alone.
update public.user_roles set role = 'technician'
where user_id in ('22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333');

-- ============================================================================ technician 1 (tech1)
set local role authenticated;
select set_config('request.jwt.claim.sub', '22222222-2222-4222-8222-222222222222', true);

-- 3. own rows can be created
insert into public.customers (id, user_id, name, phone) values
  ('cccccccc-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'Alice Customer', '555-0101');
insert into public.repair_jobs (id, user_id, customer_id, device_label, brand, model, status) values
  ('dddddddd-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'cccccccc-0000-4000-8000-000000000001', 'Pixel 6', 'Google', 'Pixel 6', 'intake');
insert into public.repair_history (id, user_id, job_id, action, details) values
  ('eeeeeeee-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'dddddddd-0000-4000-8000-000000000001', 'created', 'Job created by tech1');
insert into public.favorites (user_id, entity_type, entity_id) values
  ('22222222-2222-4222-8222-222222222222', 'guide', 'bootloop-triage');
insert into public.device_connections (user_id, device_label, vendor, product) values
  ('22222222-2222-4222-8222-222222222222', 'Pixel 6', '0x18d1', '0x4ee7');
insert into public.downloads (user_id, kind, entity_id, title, status) values
  ('22222222-2222-4222-8222-222222222222', 'guide', 'bootloop-triage', 'Bootloop triage', 'completed');

do $$
begin
  if (select count(*) from public.customers) <> 1 then raise exception 'tech1 should see exactly 1 customer'; end if;
  if (select count(*) from public.repair_jobs) <> 1 then raise exception 'tech1 should see exactly 1 job'; end if;
  if (select count(*) from public.favorites) <> 1 then raise exception 'tech1 should see exactly 1 favorite'; end if;
  if (select name from public.customers where id = 'cccccccc-0000-4000-8000-000000000001') <> 'Alice Customer' then
    raise exception 'tech1 cannot read own customer';
  end if;
  if (select count(*) from public.profiles) <> 1 then raise exception 'tech1 should only see own profile'; end if;
  if (select full_name from public.profiles) <> 'Tech One' then raise exception 'tech1 profile content mismatch'; end if;
  if (select count(*) from public.user_roles) <> 1 then raise exception 'tech1 should only see own role'; end if;
  if (select count(*) from public.brands) < 12 then raise exception 'catalog not readable by technician'; end if;
end;
$$;

-- 4. cannot create rows owned by another user
do $$
declare ok boolean;
begin
  ok := false;
  begin
    insert into public.customers (user_id, name) values ('33333333-3333-4333-8333-333333333333', 'Forged');
    ok := true;
  exception when insufficient_privilege then ok := false;
  end;
  if ok then raise exception 'tech1 inserted a customer owned by tech2'; end if;

  ok := false;
  begin
    insert into public.repair_jobs (user_id, device_label) values ('33333333-3333-4333-8333-333333333333', 'Forged phone');
    ok := true;
  exception when insufficient_privilege then ok := false;
  end;
  if ok then raise exception 'tech1 inserted a repair job owned by tech2'; end if;

  ok := false;
  begin
    insert into public.favorites (user_id, entity_type, entity_id) values ('33333333-3333-4333-8333-333333333333', 'guide', 'x');
    ok := true;
  exception when insufficient_privilege then ok := false;
  end;
  if ok then raise exception 'tech1 inserted a favorite owned by tech2'; end if;
end;
$$;

-- 5. duplicate favorite is rejected by the unique constraint
do $$
declare ok boolean := false;
begin
  begin
    insert into public.favorites (user_id, entity_type, entity_id) values
      ('22222222-2222-4222-8222-222222222222', 'guide', 'bootloop-triage');
    ok := true;
  exception when unique_violation then ok := false;
  end;
  if ok then raise exception 'duplicate favorite was accepted'; end if;
end;
$$;

-- 6. audit logs: append-only, own rows visible
insert into public.audit_logs (action, entity_type, entity_id, details) values ('job.create', 'repair_job', 'dddddddd-0000-4000-8000-000000000001', '{"source":"test"}');

do $$
declare n int; ok boolean := false;
begin
  if (select count(*) from public.audit_logs) <> 1 then raise exception 'tech1 should see exactly own audit log'; end if;
  if (select user_id from public.audit_logs limit 1) <> '22222222-2222-4222-8222-222222222222' then
    raise exception 'audit log default user_id must be auth.uid()';
  end if;

  -- update must affect zero rows (or be denied by privileges)
  begin
    update public.audit_logs set action = 'tampered';
    get diagnostics n = row_count;
  exception when insufficient_privilege then n := 0;
  end;
  if n > 0 then raise exception 'audit_logs update succeeded (row count %)', n; end if;

  -- delete must affect zero rows (or be denied by privileges)
  begin
    delete from public.audit_logs;
    get diagnostics n = row_count;
  exception when insufficient_privilege then n := 0;
  end;
  if n > 0 then raise exception 'audit_logs delete succeeded (row count %)', n; end if;

  if (select count(*) from public.audit_logs) <> 1 then raise exception 'audit log missing after tamper attempts'; end if;
end;
$$;

-- 7. catalog writes are denied to technicians
-- Role hints carried in token claims must never matter: only the user_roles row counts.
-- (tech1's role row was set to 'technician' above, while these claims say "admin".)
select set_config('request.jwt.claim.role', 'admin', true);
select set_config('request.jwt.claims',
  '{"sub":"22222222-2222-4222-8222-222222222222","role":"admin","app_metadata":{"role":"admin","is_admin":true}}',
  true);
do $$
declare n int; ok boolean;
begin
  update public.brands set country = 'Hacked' where name = 'Google';
  get diagnostics n = row_count;
  if n > 0 then raise exception 'tech1 updated a brand'; end if;

  delete from public.processors;
  get diagnostics n = row_count;
  if n > 0 then raise exception 'tech1 deleted processors'; end if;

  delete from public.firmware;
  get diagnostics n = row_count;
  if n > 0 then raise exception 'tech1 deleted firmware'; end if;

  ok := false;
  begin
    insert into public.brands (name, country) values ('Rogue Brand', 'Nowhere');
    ok := true;
  exception when insufficient_privilege then ok := false;
  end;
  if ok then raise exception 'tech1 inserted a brand'; end if;

  ok := false;
  begin
    insert into public.firmware (brand_name, model_name, codename, source_url) values ('Rogue', 'Rogue', 'rogue', 'https://example.com/rogue');
    ok := true;
  exception when insufficient_privilege then ok := false;
  end;
  if ok then raise exception 'tech1 inserted firmware'; end if;

  ok := false;
  begin
    insert into public.repair_guides (slug, title, category) values ('rogue-guide', 'Rogue guide', 'misc');
    ok := true;
  exception when insufficient_privilege then ok := false;
  end;
  if ok then raise exception 'tech1 inserted a repair guide'; end if;

  ok := false;
  begin
    insert into public.announcements (title, body) values ('Rogue notice', 'Should fail');
    ok := true;
  exception when insufficient_privilege then ok := false;
  end;
  if ok then raise exception 'tech1 inserted an announcement'; end if;

  ok := false;
  begin
    insert into public.application_settings (key, value) values ('rogue_key', '{}'::jsonb);
    ok := true;
  exception when insufficient_privilege then ok := false;
  end;
  if ok then raise exception 'tech1 inserted an application setting'; end if;
end;
$$;

-- 8. privilege escalation through user_roles is blocked
do $$
declare n int; ok boolean := false;
begin
  update public.user_roles set role = 'admin' where user_id = '22222222-2222-4222-8222-222222222222';
  get diagnostics n = row_count;
  if n > 0 then raise exception 'technician promoted themselves to admin'; end if;

  begin
    insert into public.user_roles (user_id, role) values ('33333333-3333-4333-8333-333333333333', 'admin');
    ok := true;
  exception when insufficient_privilege then ok := false;
  end;
  if ok then raise exception 'technician inserted an admin role for another user'; end if;
end;
$$;

-- 9. anonymous access has no customer data
reset role;
set local role anon;
do $$
declare n int;
begin
  select count(*) into n from public.customers;
  if n <> 0 then raise exception 'anon can see customers (%)', n; end if;
  select count(*) into n from public.repair_jobs;
  if n <> 0 then raise exception 'anon can see repair jobs (%)', n; end if;
  select count(*) into n from public.profiles;
  if n <> 0 then raise exception 'anon can see profiles (%)', n; end if;
  select count(*) into n from public.audit_logs;
  if n <> 0 then raise exception 'anon can see audit logs (%)', n; end if;
  select count(*) into n from public.brands;
  if n < 12 then raise exception 'anon cannot read catalog brands (%)', n; end if;
  select count(*) into n from public.repair_guides;
  if n <> 18 then raise exception 'anon should see 18 guides, got %', n; end if;
  select count(*) into n from public.announcements;
  if n <> 3 then raise exception 'anon should see exactly 3 active announcements, got %', n; end if;
  if exists (select 1 from public.announcements where title in ('Hidden draft', 'Expired notice')) then
    raise exception 'inactive or expired announcement leaked to anon';
  end if;
  if exists (select 1 from public.firmware where codename = 'delcodename') then
    raise exception 'soft-deleted firmware leaked to anon';
  end if;
  if (select count(*) from public.firmware) <> 4 then raise exception 'anon should see 4 active firmware rows'; end if;
  if (select count(*) from public.diagnostic_procedures) <> 13 then raise exception 'anon should see 13 procedures'; end if;
  if (select count(*) from public.unlocking_workflows) <> 0 then raise exception 'unexpected table'; end if;
exception when undefined_table then
  null; -- no unlocking_workflows table in the database (bundled asset only) - expected
end;
$$;

-- ============================================================================ technician 2 (tech2)
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '33333333-3333-4333-8333-333333333333', true);

insert into public.customers (id, user_id, name) values
  ('cccccccc-0000-4000-8000-000000000002', '33333333-3333-4333-8333-333333333333', 'Bob Customer');
insert into public.audit_logs (action, entity_type) values ('job.create', 'repair_job');

do $$
declare n int;
begin
  if (select count(*) from public.customers) <> 1 then raise exception 'tech2 should see only own customer'; end if;
  if exists (select 1 from public.customers where id = 'cccccccc-0000-4000-8000-000000000001') then
    raise exception 'tech2 can read tech1 customer';
  end if;
  if (select count(*) from public.repair_jobs) <> 0 then raise exception 'tech2 can see tech1 jobs'; end if;
  if (select count(*) from public.audit_logs) <> 1 then raise exception 'tech2 should see only own audit log'; end if;

  update public.customers set name = 'Tampered' where id = 'cccccccc-0000-4000-8000-000000000001';
  get diagnostics n = row_count;
  if n > 0 then raise exception 'tech2 updated tech1 customer'; end if;
end;
$$;

-- ============================================================================ administrator
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-4111-8111-111111111111', true);

do $$
declare n int;
begin
  -- customers stay private even from administrators (owner-only design)
  select count(*) into n from public.customers;
  if n <> 0 then raise exception 'admin should not see customer rows via RLS (%)', n; end if;
  -- admin can review profiles and roles
  select count(*) into n from public.profiles;
  if n <> 3 then raise exception 'admin should see 3 profiles, got %', n; end if;
  select count(*) into n from public.user_roles;
  if n <> 3 then raise exception 'admin should see 3 roles, got %', n; end if;
  -- admin sees soft-deleted firmware and inactive announcements
  if not exists (select 1 from public.firmware where codename = 'delcodename') then raise exception 'admin should see soft-deleted firmware'; end if;
  if not exists (select 1 from public.announcements where title = 'Hidden draft') then raise exception 'admin should see inactive announcements'; end if;

  -- catalog management works for admins
  update public.brands set country = 'United States of America' where name = 'Google';
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'admin could not update a brand'; end if;

  insert into public.brands (name, country) values ('Test Brand', 'Testland');
  insert into public.firmware (brand_name, model_name, codename, source_url, verification_status, created_by)
    values ('Test Brand', 'Test Phone', 'testcodename', 'https://example.com/fw', 'community_unverified', auth.uid());
  insert into public.repair_guides (slug, title, category) values ('admin-test-guide', 'Admin test guide', 'software_repair');
  insert into public.announcements (title, body) values ('Admin test notice', 'Visible');

  -- admin role management works
  update public.user_roles set role = 'admin' where user_id = '33333333-3333-4333-8333-333333333333';
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'admin could not promote a user'; end if;
  update public.user_roles set role = 'technician' where user_id = '33333333-3333-4333-8333-333333333333';
end;
$$;

-- ============================================================================ profile self-update
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '22222222-2222-4222-8222-222222222222', true);
do $$
declare n int;
begin
  update public.profiles set full_name = 'Tech One Updated', workshop_name = 'Bench A+' where id = '22222222-2222-4222-8222-222222222222';
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'tech1 could not update own profile'; end if;
  update public.profiles set full_name = 'Tampered' where id = '33333333-3333-4333-8333-333333333333';
  get diagnostics n = row_count;
  if n > 0 then raise exception 'tech1 updated another user profile'; end if;
end;
$$;

-- ============================================================================ storage policies
do $$
declare n int; ok boolean := false;
begin
  insert into storage.objects (bucket_id, name) values ('repair-attachments', '22222222-2222-4222-8222-222222222222/dddddddd-0000-4000-8000-000000000001/photo.jpg');

  begin
    insert into storage.objects (bucket_id, name) values ('repair-attachments', '33333333-3333-4333-8333-333333333333/dddddddd-0000-4000-8000-000000000001/steal.jpg');
    ok := true;
  exception when insufficient_privilege then ok := false;
  end;
  if ok then raise exception 'tech1 uploaded into tech2 storage folder'; end if;

  select count(*) into n from storage.objects;
  if n <> 1 then raise exception 'tech1 should see exactly 1 storage object, got %', n; end if;
end;
$$;

reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '33333333-3333-4333-8333-333333333333', true);
do $$
declare n int; ok boolean := false;
begin
  select count(*) into n from storage.objects;
  if n <> 0 then raise exception 'tech2 can see tech1 storage objects (%)', n; end if;
  begin
    insert into storage.objects (bucket_id, name) values ('repair-attachments', '22222222-2222-4222-8222-222222222222/job/evil.jpg');
    ok := true;
  exception when insufficient_privilege then ok := false;
  end;
  if ok then raise exception 'tech2 uploaded into tech1 storage folder'; end if;
end;
$$;

reset role;
set local role anon;
do $$
declare n int;
begin
  select count(*) into n from storage.objects;
  if n <> 0 then raise exception 'anon can see storage objects (%)', n; end if;
end;
$$;

reset role;
do $$
declare n int;
begin
  -- Sanity: privileged (service) role sees both users' rows after the transaction-scoped tests.
  select count(*) into n from public.customers;
  if n <> 2 then raise exception 'expected 2 customers at end of test, got %', n; end if;
  select count(*) into n from public.audit_logs;
  if n <> 2 then raise exception 'expected 2 audit logs at end of test, got %', n; end if;
end;
$$;

rollback;
\echo 'RLS test suite passed.'
