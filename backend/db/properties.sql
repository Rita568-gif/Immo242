-- Immo242 — Annonces propriétaires utilisées par backend/route/properties.js
-- Exécuter dans Supabase SQL Editor avant visits.sql.

create table if not exists public.properties (
  id uuid primary key default gen_random_uuid(),
  owner_id text not null,
  landlord_id text,
  title text not null,
  description text,
  property_type text not null,
  type text,
  listing_type text not null default 'RENT'
    check (listing_type in ('RENT', 'SALE')),
  status text not null default 'AVAILABLE'
    check (status in ('AVAILABLE', 'RENTED', 'ARCHIVED')),
  price numeric(14, 2) not null check (price > 0),
  price_xaf numeric(14, 2),
  neighborhood text not null,
  city text not null,
  exact_address text not null,
  contact_phone text not null,
  images jsonb not null default '[]'::jsonb,
  photos_public jsonb not null default '[]'::jsonb,
  is_verified boolean not null default false,
  visit_count integer not null default 0,
  latitude double precision,
  longitude double precision,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Add fields non-destructively when a properties table already exists.
alter table public.properties
  add column if not exists owner_id text,
  add column if not exists landlord_id text,
  add column if not exists title text,
  add column if not exists description text,
  add column if not exists property_type text,
  add column if not exists type text,
  add column if not exists listing_type text not null default 'RENT',
  add column if not exists status text not null default 'AVAILABLE',
  add column if not exists price numeric(14, 2),
  add column if not exists price_xaf numeric(14, 2),
  add column if not exists neighborhood text,
  add column if not exists city text,
  add column if not exists exact_address text,
  add column if not exists contact_phone text,
  add column if not exists images jsonb not null default '[]'::jsonb,
  add column if not exists photos_public jsonb not null default '[]'::jsonb,
  add column if not exists is_verified boolean not null default false,
  add column if not exists visit_count integer not null default 0,
  add column if not exists latitude double precision,
  add column if not exists longitude double precision,
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

-- Preserve ownership of legacy rows when the older landlord_id column exists.
do $$
begin
  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'properties'
      and column_name = 'landlord_id'
  ) then
    execute 'update public.properties set owner_id = landlord_id::uuid where owner_id is null';
  end if;
end
$$;

create index if not exists properties_owner_created_idx
  on public.properties (owner_id, created_at desc);

insert into storage.buckets (id, name, public)
values ('property-photos', 'property-photos', true)
on conflict (id) do update set public = true;
