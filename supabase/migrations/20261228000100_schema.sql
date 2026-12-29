-- Phone Master Pro - 0001 schema
-- Shared technical catalog + per-technician workshop data.
-- Safe additive migration: creates tables only; it does not drop or modify existing objects.

create extension if not exists pgcrypto;

-- ============================================================================ identity
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text,
  full_name text check (char_length(full_name) <= 120),
  workshop_name text check (char_length(workshop_name) <= 160),
  phone text check (char_length(phone) <= 40),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users (id) on delete cascade,
  role text not null default 'technician' check (role in ('admin', 'technician')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ============================================================================ shared catalog
create table public.brands (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (char_length(name) between 1 and 80),
  country text,
  website text check (website is null or website ~ '^https://'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.processors (
  id uuid primary key default gen_random_uuid(),
  vendor_group text not null,
  vendor text,
  family text,
  marketing_name text not null unique,
  model_number text,
  architecture text,
  process_nm text,
  gpu text,
  release_year integer check (release_year is null or release_year between 1990 and 2100),
  summary text,
  identification_procedure text,
  usb_modes jsonb not null default '[]'::jsonb check (jsonb_typeof(usb_modes) = 'array'),
  diagnostic_procedure text,
  recovery_procedure text,
  known_errors jsonb not null default '[]'::jsonb check (jsonb_typeof(known_errors) = 'array'),
  compatibility_warnings text,
  docs_url text check (docs_url is null or docs_url ~ '^https://'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.devices (
  id uuid primary key default gen_random_uuid(),
  brand_id uuid not null references public.brands (id) on delete restrict,
  model_name text not null,
  model_numbers jsonb not null default '[]'::jsonb check (jsonb_typeof(model_numbers) = 'array'),
  codename text,
  release_year integer check (release_year is null or release_year between 1990 and 2100),
  launch_os text,
  notes text,
  verified boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (brand_id, model_name)
);

create table public.device_processors (
  device_id uuid not null references public.devices (id) on delete cascade,
  processor_id uuid not null references public.processors (id) on delete cascade,
  is_primary boolean not null default false,
  primary key (device_id, processor_id)
);

create table public.firmware (
  id uuid primary key default gen_random_uuid(),
  brand_id uuid references public.brands (id) on delete set null,
  device_id uuid references public.devices (id) on delete set null,
  brand_name text not null,
  model_name text not null,
  codename text not null,
  region text,
  android_version text,
  build_number text,
  firmware_version text,
  source_type text not null default 'official_page' check (source_type in ('official_page', 'direct_file', 'official_tool', 'official_support')),
  source_name text,
  source_url text not null check (source_url ~ '^https://'),
  file_size_bytes bigint check (file_size_bytes is null or file_size_bytes >= 0),
  checksum text,
  checksum_algorithm text,
  compatibility_notes text,
  release_notes text,
  published_at timestamptz,
  verification_status text not null default 'community_unverified' check (verification_status in ('official_source', 'checksum_verified', 'community_unverified')),
  verified boolean not null default false,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.firmware_download_sources (
  id uuid primary key default gen_random_uuid(),
  brand_name text not null,
  title text not null,
  url text not null check (url ~ '^https://'),
  source_type text,
  description text,
  verified boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.drivers (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  category text not null,
  vendor text,
  supported_os jsonb not null default '[]'::jsonb check (jsonb_typeof(supported_os) = 'array'),
  description text,
  installation_steps jsonb not null default '[]'::jsonb check (jsonb_typeof(installation_steps) = 'array'),
  official_url text not null check (official_url ~ '^https://'),
  compatibility text,
  troubleshooting jsonb not null default '[]'::jsonb check (jsonb_typeof(troubleshooting) = 'array'),
  android_installable boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.servicing_tools (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  vendor text,
  category text,
  description text,
  official_url text not null check (official_url ~ '^https://'),
  license text,
  platforms jsonb not null default '[]'::jsonb check (jsonb_typeof(platforms) = 'array'),
  authorized_channels_only boolean not null default false,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.tool_compatibility (
  id uuid primary key default gen_random_uuid(),
  tool_id uuid not null references public.servicing_tools (id) on delete cascade,
  processor_id uuid not null references public.processors (id) on delete cascade,
  notes text,
  unique (tool_id, processor_id)
);

create table public.diagnostic_categories (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  name text not null,
  description text,
  icon text,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.diagnostic_procedures (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.diagnostic_categories (id) on delete restrict,
  slug text not null unique,
  title text not null,
  summary text,
  possible_causes jsonb not null default '[]'::jsonb,
  initial_checks jsonb not null default '[]'::jsonb,
  diagnostic_steps jsonb not null default '[]'::jsonb,
  software_steps jsonb not null default '[]'::jsonb,
  hardware_steps jsonb not null default '[]'::jsonb,
  required_tools jsonb not null default '[]'::jsonb,
  difficulty text not null default 'moderate' check (difficulty in ('easy', 'moderate', 'advanced', 'expert')),
  risks jsonb not null default '[]'::jsonb,
  next_steps jsonb not null default '[]'::jsonb,
  red_flags jsonb not null default '[]'::jsonb,
  decision_tree jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.repair_guides (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  title text not null,
  category text not null,
  brand_name text not null default 'All brands',
  model_name text not null default 'Generic procedure',
  processor text not null default 'Generic',
  symptoms jsonb not null default '[]'::jsonb,
  tools_required jsonb not null default '[]'::jsonb,
  warnings jsonb not null default '[]'::jsonb,
  difficulty text not null default 'moderate' check (difficulty in ('easy', 'moderate', 'advanced', 'expert')),
  overview text,
  related_slugs jsonb not null default '[]'::jsonb,
  tags jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.repair_guide_steps (
  id uuid primary key default gen_random_uuid(),
  guide_id uuid not null references public.repair_guides (id) on delete cascade,
  step_order integer not null check (step_order > 0),
  title text not null,
  body text not null,
  warning text,
  unique (guide_id, step_order)
);

create table public.fault_codes (
  id uuid primary key default gen_random_uuid(),
  code text not null,
  brand_name text not null default 'Generic',
  category text,
  description text,
  causes jsonb not null default '[]'::jsonb,
  resolution text,
  severity text not null default 'medium' check (severity in ('info', 'low', 'medium', 'high', 'critical')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (code, brand_name)
);

create table public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null,
  severity text not null default 'info' check (severity in ('info', 'success', 'warning', 'critical')),
  active boolean not null default true,
  published_at timestamptz not null default now(),
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.application_settings (
  key text primary key,
  value jsonb not null default '{}'::jsonb,
  description text,
  is_public boolean not null default false,
  updated_at timestamptz not null default now()
);

-- ============================================================================ user-owned workshop data
create table public.customers (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 160),
  phone text,
  email text,
  address text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.repair_jobs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  customer_id uuid references public.customers (id) on delete set null,
  device_label text not null check (char_length(device_label) between 1 and 200),
  brand text,
  model text,
  imei_tail text check (imei_tail is null or imei_tail ~ '^[0-9]{4}$'),
  reported_issue text,
  diagnosis text,
  status text not null default 'intake' check (status in ('intake', 'diagnosing', 'awaiting_parts', 'in_repair', 'testing', 'ready', 'delivered', 'cancelled')),
  priority text not null default 'normal' check (priority in ('low', 'normal', 'high', 'urgent')),
  technician_notes text,
  estimated_cost numeric(10, 2) check (estimated_cost is null or estimated_cost >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.repair_history (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  job_id uuid references public.repair_jobs (id) on delete cascade,
  action text not null,
  details text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.device_connections (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  job_id uuid references public.repair_jobs (id) on delete set null,
  device_label text not null,
  vendor text,
  product text,
  manufacturer text,
  model text,
  codename text,
  android_version text,
  build_number text,
  processor text,
  connection_types jsonb not null default '[]'::jsonb,
  properties jsonb not null default '{}'::jsonb,
  raw_usb jsonb not null default '{}'::jsonb,
  connected_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.downloads (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in ('guide', 'firmware', 'document')),
  entity_id text,
  title text not null,
  source_url text,
  status text not null default 'queued' check (status in ('queued', 'downloading', 'verifying', 'completed', 'failed', 'cancelled')),
  bytes_received bigint not null default 0 check (bytes_received >= 0),
  total_bytes bigint check (total_bytes is null or total_bytes >= 0),
  checksum text,
  checksum_algorithm text,
  checksum_verified boolean,
  error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.favorites (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  entity_type text not null check (entity_type in ('guide', 'processor', 'device', 'firmware', 'driver', 'diagnostic', 'tool')),
  entity_id text not null,
  created_at timestamptz not null default now(),
  unique (user_id, entity_type, entity_id)
);

create table public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users (id) on delete set null default auth.uid(),
  action text not null,
  entity_type text,
  entity_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- ============================================================================ indexes
create index processors_vendor_group_idx on public.processors (vendor_group);
create index devices_brand_idx on public.devices (brand_id);
create index device_processors_processor_idx on public.device_processors (processor_id);
create index firmware_device_idx on public.firmware (device_id);
create index firmware_codename_idx on public.firmware (lower(codename));
create index firmware_active_idx on public.firmware (deleted_at) where deleted_at is null;
create index firmware_download_sources_brand_idx on public.firmware_download_sources (brand_name);
create index tool_compatibility_processor_idx on public.tool_compatibility (processor_id);
create index diagnostic_procedures_category_idx on public.diagnostic_procedures (category_id);
create index repair_guides_category_idx on public.repair_guides (category);
create index repair_guide_steps_guide_idx on public.repair_guide_steps (guide_id, step_order);
create index fault_codes_code_idx on public.fault_codes (lower(code));
create index announcements_active_idx on public.announcements (active, published_at desc);
create index customers_user_updated_idx on public.customers (user_id, updated_at desc);
create index repair_jobs_user_updated_idx on public.repair_jobs (user_id, updated_at desc);
create index repair_jobs_customer_idx on public.repair_jobs (customer_id);
create index repair_jobs_status_idx on public.repair_jobs (status);
create index repair_history_user_updated_idx on public.repair_history (user_id, updated_at desc);
create index repair_history_job_idx on public.repair_history (job_id);
create index device_connections_user_updated_idx on public.device_connections (user_id, updated_at desc);
create index downloads_user_updated_idx on public.downloads (user_id, updated_at desc);
create index favorites_user_idx on public.favorites (user_id);
create index audit_logs_user_created_idx on public.audit_logs (user_id, created_at desc);
