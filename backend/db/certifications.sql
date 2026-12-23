-- ============================================================
-- Immo242 — Migration : certifications, notifications, images
-- À exécuter dans Supabase : SQL Editor
-- ============================================================

-- 1. Colonne pour stocker plusieurs URLs d'images par logement
alter table public.owner_properties
  add column if not exists image_urls jsonb not null default '[]'::jsonb;

-- 1b. Champs supplémentaires du formulaire de publication
alter table public.owner_properties
  add column if not exists description text,
  add column if not exists listing_type text not null default 'RENT',
  add column if not exists exact_address text,
  add column if not exists latitude double precision,
  add column if not exists longitude double precision;

-- 2. Demandes de certification des propriétaires
create table if not exists public.certification_requests (
  id uuid primary key default gen_random_uuid(),
  owner_id text not null,
  id_document_url text not null,
  proof_of_residence_url text not null,
  status text not null default 'PENDING'
    check (status in ('PENDING', 'APPROVED', 'REJECTED')),
  admin_note text,
  reviewed_by text,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists certification_requests_owner_idx
  on public.certification_requests (owner_id, created_at desc);
create index if not exists certification_requests_status_idx
  on public.certification_requests (status, created_at desc);

alter table public.certification_requests enable row level security;

-- 3. Notifications in-app pour les utilisateurs
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id text not null,
  type text not null default 'INFO',
  message text not null,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists notifications_user_idx
  on public.notifications (user_id, created_at desc);

alter table public.notifications enable row level security;

grant usage on schema public to service_role;
grant select, insert, update
  on table public.certification_requests
  to service_role;
grant select, insert, update
  on table public.notifications
  to service_role;

-- 4. Buckets Supabase Storage
--    property-photos : public (photos de logements visibles par tous)
--    owner-documents : PRIVÉ (pièces d'identité, accès via URLs signées admin uniquement)
insert into storage.buckets (id, name, public)
values
  ('property-photos', 'property-photos', true),
  ('owner-documents', 'owner-documents', false)
on conflict (id) do nothing;

-- Si les buckets existent déjà avec un autre réglage, on corrige :
update storage.buckets set public = true  where id = 'property-photos';
update storage.buckets set public = false where id = 'owner-documents';

-- 5. Policies Storage : le backend utilise la service role key
--    (bypass RLS), donc pas de policy supplémentaire nécessaire
--    pour l'upload. Le bucket owner-documents étant privé,
--    personne ne peut lire les documents sans URL signée.

-- 6. La table users utilise les colonnes create_at / update_at
--    (fautes de frappe héritées) alors que le backend lit created_at.
--    On ajoute les bonnes colonnes et on recopie les valeurs existantes.
alter table public.users
  add column if not exists created_at timestamptz default now(),
  add column if not exists updated_at timestamptz default now();

update public.users
set created_at = create_at
where created_at is null and create_at is not null;

update public.users
set updated_at = update_at
where updated_at is null and update_at is not null;
