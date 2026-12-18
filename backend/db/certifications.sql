-- ============================================================
-- Immo242 — Migration : certifications, notifications, images
-- À exécuter dans Supabase : SQL Editor
-- ============================================================

-- 1. Colonne pour stocker plusieurs URLs d'images par logement
alter table public.owner_properties
  add column if not exists image_urls jsonb not null default '[]'::jsonb;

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

-- 4. Buckets Supabase Storage (publics : les URLs sont servies sans auth)
insert into storage.buckets (id, name, public)
values
  ('property-images', 'property-images', true),
  ('certification-docs', 'certification-docs', true)
on conflict (id) do nothing;

-- 5. Policies Storage : le backend utilise la service role key
--    (bypass RLS), donc pas de policy supplémentaire nécessaire
--    pour l'upload. Lecture publique assurée par les buckets publics.
