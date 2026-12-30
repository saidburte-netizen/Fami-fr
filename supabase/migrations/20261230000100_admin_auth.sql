-- Phone Master Pro - 0004 administrator-controlled authentication
--
-- The app has no public sign-up. Accounts are created manually by the project owner
-- in Supabase Authentication, and every account is an administrator:
--   * the auth.users AFTER INSERT trigger grants the 'admin' role in public.user_roles;
--   * the backfill below grants 'admin' to every account that already exists;
--   * no trigger or default creates technician accounts any more.
--
-- 'technician' stays a valid value in the check constraint so an existing row is never
-- rejected or deleted. It is only reachable if an administrator explicitly demotes an
-- account later; RLS (public.is_admin() in 0002) then denies every admin-only operation
-- and every admin-only catalog policy no matter what the client displays.
--
-- This file is idempotent so the RLS test suite can re-run it to prove the backfill.

-- Any role row inserted without an explicit role is an administrator.
alter table public.user_roles alter column role set default 'admin';

-- Every new Supabase Auth account becomes a profile plus an administrator role.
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
  values (new.id, 'admin')
  on conflict (user_id) do update set role = 'admin';

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Backfill 1: every existing Supabase Auth account has a profile row.
insert into public.profiles (id, email)
select u.id, u.email
from auth.users u
on conflict (id) do nothing;

-- Backfill 2: every existing account is an administrator. Existing role rows keep their
-- id and created_at; only the role value is raised to 'admin'.
insert into public.user_roles (user_id, role)
select u.id, 'admin'
from auth.users u
on conflict (user_id) do update set role = 'admin';

-- Existing RLS policies in 0002 already call public.is_admin(), which reads
-- public.user_roles for auth.uid() and role = 'admin'. No policy is loosened here.
