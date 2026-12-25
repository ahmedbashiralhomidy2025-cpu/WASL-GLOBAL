-- WASL GLOBAL production-oriented starter schema.
-- Apply ONLY to a dedicated WASL Supabase project. Never run against VYNZA.
-- Client authorization is enforced by RLS; never put service_role/secret keys in Flutter.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 80),
  handle text unique check (handle is null or handle ~ '^[a-z0-9_]{3,30}$'),
  bio text not null default '' check (char_length(bio) <= 500),
  avatar_url text,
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

-- Billing records are server-managed only. No client policies are intentionally created.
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

-- Keep updated_at consistent without trusting client-provided timestamps.
create or replace function public.wasl_set_updated_at()
returns trigger
language plpgsql
set search_path = ''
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

-- Profiles contain only public-facing fields. Never add private credentials here.
drop policy if exists "Profiles are publicly readable" on public.profiles;
drop policy if exists "Public can read public profile fields" on public.profiles for select to anon, authenticated using (true);;
create policy "Public can read public profile fields"
on public.profiles for select to anon, authenticated using (true);

drop policy if exists "Users manage their own profile" on public.profiles;
drop policy if exists "Users insert their own profile" on public.profiles for insert to authenticated;
create policy "Users insert their own profile"
on public.profiles for insert to authenticated
with check ((select auth.uid()) = id);

drop policy if exists "Users update their own profile" on public.profiles for update to authenticated;
create policy "Users update their own profile"
on public.profiles for update to authenticated
using ((select auth.uid()) = id)
with check ((select auth.uid()) = id);

drop policy if exists "Users delete their own profile" on public.profiles for delete to authenticated;
create policy "Users delete their own profile"
on public.profiles for delete to authenticated
using ((select auth.uid()) = id);

drop policy if exists "Published pages are public; owners can read drafts" on public.business_pages;
drop policy if exists "Published pages are public" on public.business_pages for select to anon, authenticated;
create policy "Published pages are public"
on public.business_pages for select to anon, authenticated
using (is_published or (select auth.uid()) = owner_id);

drop policy if exists "Owners manage their pages" on public.business_pages;
drop policy if exists "Owners insert pages" on public.business_pages for insert to authenticated;
create policy "Owners insert pages"
on public.business_pages for insert to authenticated
with check ((select auth.uid()) = owner_id);

drop policy if exists "Owners update pages" on public.business_pages for update to authenticated;
create policy "Owners update pages"
on public.business_pages for update to authenticated
using ((select auth.uid()) = owner_id)
with check ((select auth.uid()) = owner_id);

drop policy if exists "Owners delete pages" on public.business_pages for delete to authenticated;
create policy "Owners delete pages"
on public.business_pages for delete to authenticated
using ((select auth.uid()) = owner_id);

drop policy if exists "Products on published pages are public" on public.products;
drop policy if exists "Products on published pages are public" on public.products for select to anon, authenticated;
create policy "Products on published pages are public"
on public.products for select to anon, authenticated
using (
  exists (
    select 1 from public.business_pages p
    where p.id = page_id and (p.is_published or p.owner_id = (select auth.uid()))
  )
);

drop policy if exists "Page owners manage products" on public.products;
drop policy if exists "Page owners insert products" on public.products for insert to authenticated;
create policy "Page owners insert products"
on public.products for insert to authenticated
with check (
  exists (select 1 from public.business_pages p
          where p.id = page_id and p.owner_id = (select auth.uid()))
);

drop policy if exists "Page owners update products" on public.products for update to authenticated;
create policy "Page owners update products"
on public.products for update to authenticated
using (
  exists (select 1 from public.business_pages p
          where p.id = page_id and p.owner_id = (select auth.uid()))
)
with check (
  exists (select 1 from public.business_pages p
          where p.id = page_id and p.owner_id = (select auth.uid()))
);

drop policy if exists "Page owners delete products" on public.products for delete to authenticated;
create policy "Page owners delete products"
on public.products for delete to authenticated
using (
  exists (select 1 from public.business_pages p
          where p.id = page_id and p.owner_id = (select auth.uid()))
);

drop policy if exists "Page links on published pages are public" on public.page_links;
drop policy if exists "Page links on published pages are public" on public.page_links for select to anon, authenticated;
create policy "Page links on published pages are public"
on public.page_links for select to anon, authenticated
using (
  exists (select 1 from public.business_pages p
          where p.id = page_id and (p.is_published or p.owner_id = (select auth.uid())))
);

drop policy if exists "Page owners insert links" on public.page_links for insert to authenticated;
create policy "Page owners insert links"
on public.page_links for insert to authenticated
with check (
  exists (select 1 from public.business_pages p
          where p.id = page_id and p.owner_id = (select auth.uid()))
);

drop policy if exists "Page owners update links" on public.page_links for update to authenticated;
create policy "Page owners update links"
on public.page_links for update to authenticated
using (
  exists (select 1 from public.business_pages p
          where p.id = page_id and p.owner_id = (select auth.uid()))
)
with check (
  exists (select 1 from public.business_pages p
          where p.id = page_id and p.owner_id = (select auth.uid()))
);

drop policy if exists "Page owners delete links" on public.page_links for delete to authenticated;
create policy "Page owners delete links"
on public.page_links for delete to authenticated
using (
  exists (select 1 from public.business_pages p
          where p.id = page_id and p.owner_id = (select auth.uid()))
);

-- Intentionally no anon/authenticated policies on subscriptions.
-- Only trusted server-side code using the service role may write billing state.

-- Public read-only media buckets; uploads are isolated by the authenticated user's UUID folder.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('wasl-avatars', 'wasl-avatars', true, 5242880, array['image/jpeg','image/png','image/webp']),
  ('wasl-business', 'wasl-business', true, 10485760, array['image/jpeg','image/png','image/webp']),
  ('wasl-products', 'wasl-products', true, 10485760, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists "WASL public media read" on storage.objects;
drop policy if exists "WASL public media read" on storage.objects for select to anon, authenticated;
create policy "WASL public media read"
on storage.objects for select to anon, authenticated
using (bucket_id in ('wasl-avatars','wasl-business','wasl-products'));

drop policy if exists "WASL users upload own media" on storage.objects;
drop policy if exists "WASL users upload own media" on storage.objects for insert to authenticated;
create policy "WASL users upload own media"
on storage.objects for insert to authenticated
with check (
  bucket_id in ('wasl-avatars','wasl-business','wasl-products')
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists "WASL users update own media" on storage.objects;
drop policy if exists "WASL users update own media" on storage.objects for update to authenticated;
create policy "WASL users update own media"
on storage.objects for update to authenticated
using (
  bucket_id in ('wasl-avatars','wasl-business','wasl-products')
  and (storage.foldername(name))[1] = (select auth.uid())::text
)
with check (
  bucket_id in ('wasl-avatars','wasl-business','wasl-products')
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists "WASL users delete own media" on storage.objects;
drop policy if exists "WASL users delete own media" on storage.objects for delete to authenticated;
create policy "WASL users delete own media"
on storage.objects for delete to authenticated
using (
  bucket_id in ('wasl-avatars','wasl-business','wasl-products')
  and (storage.foldername(name))[1] = (select auth.uid())::text
);
