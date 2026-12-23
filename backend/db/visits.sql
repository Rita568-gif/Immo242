-- ============================================================
-- Immo242 — Table visits (parcours de visite locataire → propriétaire)
-- À exécuter dans Supabase : SQL Editor
-- ============================================================

create table if not exists public.visits (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null references public.properties(id) on delete cascade,
  owner_id text not null,
  tenant_id text not null,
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
