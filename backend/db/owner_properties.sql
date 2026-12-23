create table if not exists public.owner_properties (
  id uuid primary key default gen_random_uuid(),
  owner_id text not null,
  title text not null,
  price numeric(12, 2) not null check (price > 0),
  neighborhood text not null,
  city text not null,
  property_type text not null,
  image_url text,
  visit_count integer not null default 0,
  is_archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists owner_properties_owner_created_idx
  on public.owner_properties (owner_id, created_at desc);

alter table public.owner_properties enable row level security;

grant usage on schema public to service_role;
grant select, insert, update, delete
  on table public.owner_properties
  to service_role;
