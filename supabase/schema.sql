-- WASL GLOBAL core schema v1. Apply only to the dedicated WASL project.
-- Client-side access is protected by RLS. Never expose service-role or secret keys.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 80),
  handle text unique check (handle is null or handle ~ '^[a-z0-9_]{3,30}$'),
  bio text not null default '' check (char_length(bio) <= 500),
  avatar_url text,
  is_public boolean not null default false,
  preferred_locale text not null default 'en' check (char_length(preferred_locale) between 2 and 12),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.business_pages (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{2,49}$'),
  title text not null check (char_length(title) between 1 and 100),
  description text not null default '' check (char_length(description) <= 3000),
  logo_url text,
  cover_url text,
  contact_email text,
  contact_phone text,
  country_code char(2),
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists business_pages_owner_idx on public.business_pages(owner_id);
create index if not exists business_pages_published_idx on public.business_pages(is_published, slug);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  page_id uuid not null references public.business_pages(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 120),
  description text not null default '' check (char_length(description) <= 2000),
  price numeric(12,2) check (price is null or price >= 0),
  currency_code char(3),
  image_url text,
  is_available boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists products_page_sort_idx on public.products(page_id, sort_order, created_at desc);

create table if not exists public.page_links (
  id uuid primary key default gen_random_uuid(),
  page_id uuid not null references public.business_pages(id) on delete cascade,
  label text not null check (char_length(label) between 1 and 60),
  url text not null check (url ~* '^https?://'),
  icon_key text not null default 'link',
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists page_links_page_sort_idx on public.page_links(page_id, sort_order);

-- Subscription/payment state is server-managed only.
create table if not exists public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  plan_code text not null check (plan_code in ('free','pro','business')),
  status text not null check (status in ('pending','active','past_due','cancelled','expired')),
  provider text,
  provider_reference text unique,
  current_period_start timestamptz,
  current_period_end timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists subscriptions_user_idx on public.subscriptions(user_id, created_at desc);

create or replace function public.wasl_set_updated_at()
returns trigger language plpgsql set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at before update on public.profiles
for each row execute function public.wasl_set_updated_at();
drop trigger if exists business_pages_set_updated_at on public.business_pages;
create trigger business_pages_set_updated_at before update on public.business_pages
for each row execute function public.wasl_set_updated_at();
drop trigger if exists products_set_updated_at on public.products;
create trigger products_set_updated_at before update on public.products
for each row execute function public.wasl_set_updated_at();
drop trigger if exists subscriptions_set_updated_at on public.subscriptions;
create trigger subscriptions_set_updated_at before update on public.subscriptions
for each row execute function public.wasl_set_updated_at();

alter table public.profiles enable row level security;
alter table public.business_pages enable row level security;
alter table public.products enable row level security;
alter table public.page_links enable row level security;
alter table public.subscriptions enable row level security;

drop policy if exists profiles_public_read on public.profiles;
create policy profiles_public_read on public.profiles for select to anon, authenticated
using (is_public or (select auth.uid()) = id);
drop policy if exists profiles_owner_insert on public.profiles;
create policy profiles_owner_insert on public.profiles for insert to authenticated with check ((select auth.uid()) = id);
drop policy if exists profiles_owner_update on public.profiles;
create policy profiles_owner_update on public.profiles for update to authenticated
using ((select auth.uid()) = id) with check ((select auth.uid()) = id);
drop policy if exists profiles_owner_delete on public.profiles;
create policy profiles_owner_delete on public.profiles for delete to authenticated using ((select auth.uid()) = id);

drop policy if exists business_pages_public_or_owner_read on public.business_pages;
create policy business_pages_public_or_owner_read on public.business_pages for select to anon, authenticated
using (is_published or (select auth.uid()) = owner_id);
drop policy if exists business_pages_owner_insert on public.business_pages;
create policy business_pages_owner_insert on public.business_pages for insert to authenticated with check ((select auth.uid()) = owner_id);
drop policy if exists business_pages_owner_update on public.business_pages;
create policy business_pages_owner_update on public.business_pages for update to authenticated
using ((select auth.uid()) = owner_id) with check ((select auth.uid()) = owner_id);
drop policy if exists business_pages_owner_delete on public.business_pages;
create policy business_pages_owner_delete on public.business_pages for delete to authenticated using ((select auth.uid()) = owner_id);

drop policy if exists products_public_or_owner_read on public.products;
create policy products_public_or_owner_read on public.products for select to anon, authenticated
using (exists (select 1 from public.business_pages p where p.id = page_id and (p.is_published or p.owner_id = (select auth.uid()))));
drop policy if exists products_owner_insert on public.products;
create policy products_owner_insert on public.products for insert to authenticated
with check (exists (select 1 from public.business_pages p where p.id = page_id and p.owner_id = (select auth.uid())));
drop policy if exists products_owner_update on public.products;
create policy products_owner_update on public.products for update to authenticated
using (exists (select 1 from public.business_pages p where p.id = page_id and p.owner_id = (select auth.uid())))
with check (exists (select 1 from public.business_pages p where p.id = page_id and p.owner_id = (select auth.uid())));
drop policy if exists products_owner_delete on public.products;
create policy products_owner_delete on public.products for delete to authenticated
using (exists (select 1 from public.business_pages p where p.id = page_id and p.owner_id = (select auth.uid())));

drop policy if exists page_links_public_or_owner_read on public.page_links;
create policy page_links_public_or_owner_read on public.page_links for select to anon, authenticated
using (exists (select 1 from public.business_pages p where p.id = page_id and (p.is_published or p.owner_id = (select auth.uid()))));
drop policy if exists page_links_owner_insert on public.page_links;
create policy page_links_owner_insert on public.page_links for insert to authenticated
with check (exists (select 1 from public.business_pages p where p.id = page_id and p.owner_id = (select auth.uid())));
drop policy if exists page_links_owner_update on public.page_links;
create policy page_links_owner_update on public.page_links for update to authenticated
using (exists (select 1 from public.business_pages p where p.id = page_id and p.owner_id = (select auth.uid())))
with check (exists (select 1 from public.business_pages p where p.id = page_id and p.owner_id = (select auth.uid())));
drop policy if exists page_links_owner_delete on public.page_links;
create policy page_links_owner_delete on public.page_links for delete to authenticated
using (exists (select 1 from public.business_pages p where p.id = page_id and p.owner_id = (select auth.uid())));

grant select on public.profiles, public.business_pages, public.products, public.page_links to anon, authenticated;
grant insert, update, delete on public.profiles, public.business_pages, public.products, public.page_links to authenticated;
revoke all on public.subscriptions from anon, authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
 ('wasl-avatars','wasl-avatars',false,5242880,array['image/jpeg','image/png','image/webp']),
 ('wasl-business','wasl-business',true,10485760,array['image/jpeg','image/png','image/webp']),
 ('wasl-products','wasl-products',true,10485760,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists wasl_public_media_read on storage.objects;
create policy wasl_public_media_read on storage.objects for select to anon, authenticated
using (bucket_id in ('wasl-business','wasl-products'));

drop policy if exists wasl_avatar_owner_or_public_read on storage.objects;
create policy wasl_avatar_owner_or_public_read on storage.objects for select to anon, authenticated
using (
  bucket_id = 'wasl-avatars'
  and exists (
    select 1 from public.profiles p
    where p.id::text = (storage.foldername(name))[1]
      and (p.is_public or p.id = (select auth.uid()))
  )
);
drop policy if exists wasl_owner_media_insert on storage.objects;
create policy wasl_owner_media_insert on storage.objects for insert to authenticated
with check (bucket_id in ('wasl-avatars','wasl-business','wasl-products') and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists wasl_owner_media_update on storage.objects;
create policy wasl_owner_media_update on storage.objects for update to authenticated
using (bucket_id in ('wasl-avatars','wasl-business','wasl-products') and (storage.foldername(name))[1] = (select auth.uid())::text)
with check (bucket_id in ('wasl-avatars','wasl-business','wasl-products') and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists wasl_owner_media_delete on storage.objects;
create policy wasl_owner_media_delete on storage.objects for delete to authenticated
using (bucket_id in ('wasl-avatars','wasl-business','wasl-products') and (storage.foldername(name))[1] = (select auth.uid())::text);
