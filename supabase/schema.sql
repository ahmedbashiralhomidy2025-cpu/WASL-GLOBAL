-- WASL GLOBAL initial schema.
-- Apply in a new, dedicated Supabase project. Never reuse VYNZA production data.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  handle text unique,
  bio text not null default '',
  avatar_url text,
  preferred_locale text not null default 'en',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.business_pages (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  slug text not null unique,
  title text not null,
  description text not null default '',
  logo_url text,
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  page_id uuid not null references public.business_pages(id) on delete cascade,
  title text not null,
  description text not null default '',
  price numeric(12,2),
  currency_code char(3),
  image_url text,
  is_available boolean not null default true,
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
alter table public.business_pages enable row level security;
alter table public.products enable row level security;

create policy "Profiles are publicly readable"
on public.profiles for select using (true);

create policy "Users manage their own profile"
on public.profiles for all
using (auth.uid() = id)
with check (auth.uid() = id);

create policy "Published pages are public; owners can read drafts"
on public.business_pages for select
using (is_published or auth.uid() = owner_id);

create policy "Owners manage their pages"
on public.business_pages for all
using (auth.uid() = owner_id)
with check (auth.uid() = owner_id);

create policy "Products on published pages are public"
on public.products for select
using (
  exists (
    select 1 from public.business_pages p
    where p.id = page_id and (p.is_published or p.owner_id = auth.uid())
  )
);

create policy "Page owners manage products"
on public.products for all
using (
  exists (
    select 1 from public.business_pages p
    where p.id = page_id and p.owner_id = auth.uid()
  )
)
with check (
  exists (
    select 1 from public.business_pages p
    where p.id = page_id and p.owner_id = auth.uid()
  )
);
