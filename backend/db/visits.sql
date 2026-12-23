-- ============================================================
-- Immo242 — Table visits (parcours de visite locataire → propriétaire)
-- À exécuter dans Supabase : SQL Editor
-- ============================================================

create table if not exists public.visits (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null,
  owner_id text not null,
  tenant_id text not null,
  tenant_phone text,
  visit_status text not null default 'UNLOCKED'
    check (visit_status in ('UNLOCKED', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED')),
  pin_code text,
  pin_expires_at timestamptz,
  owner_rating integer check (owner_rating between 1 and 5),
  validated_at timestamptz,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.visits
  add column if not exists id uuid not null default gen_random_uuid(),
  add column if not exists property_id uuid,
  add column if not exists owner_id text,
  add column if not exists tenant_id text,
  add column if not exists tenant_phone text,
  add column if not exists visit_status text not null default 'UNLOCKED',
  add column if not exists pin_code text,
  add column if not exists pin_expires_at timestamptz,
  add column if not exists owner_rating integer,
  add column if not exists validated_at timestamptz,
  add column if not exists completed_at timestamptz,
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

alter table public.visits
  alter column id set default gen_random_uuid(),
  alter column visit_status set default 'UNLOCKED',
  alter column created_at set default now(),
  alter column updated_at set default now();

-- Listings are stored in owner_properties and tenant_id is an anonymous UUID.
-- Remove legacy foreign keys that still point to properties/users.
do $$
declare
  fk_name text;
begin
  for fk_name in
    select distinct constraint_row.conname
    from pg_constraint constraint_row
    join pg_attribute column_row
      on column_row.attrelid = constraint_row.conrelid
      and column_row.attnum = any(constraint_row.conkey)
    where constraint_row.conrelid = 'public.visits'::regclass
      and constraint_row.contype = 'f'
      and column_row.attname in ('property_id', 'tenant_id')
  loop
    execute format('alter table public.visits drop constraint %I', fk_name);
  end loop;
end
$$;

do $$
declare
  constraint_name text;
begin
  for constraint_name in
    select conname
    from pg_constraint
    where conrelid = 'public.visits'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%visit_status%'
  loop
    execute format('alter table public.visits drop constraint %I', constraint_name);
  end loop;
end
$$;

alter table public.visits
  add constraint visits_visit_status_check
  check (visit_status in ('UNLOCKED', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED'))
  not valid;

create index if not exists visits_owner_idx
  on public.visits (owner_id, created_at desc);
create index if not exists visits_property_idx
  on public.visits (property_id);
create index if not exists visits_pin_idx
  on public.visits (property_id, pin_code)
  where visit_status = 'UNLOCKED';

alter table public.visits enable row level security;

grant usage on schema public to service_role;
grant select, insert, update, delete
  on table public.visits
  to service_role;

-- ============================================================
-- Buckets Storage utilisés par le backend (service role = bypass RLS)
-- property-photos : PUBLIC (photos des annonces)
-- owner-documents : PRIVÉ (pièces d'identité, URLs signées admin)
-- ============================================================
insert into storage.buckets (id, name, public)
values
  ('property-photos', 'property-photos', true),
  ('owner-documents', 'owner-documents', false)
on conflict (id) do nothing;

update storage.buckets set public = false where id = 'owner-documents';
update storage.buckets set public = true  where id = 'property-photos';

notify pgrst, 'reload schema';
