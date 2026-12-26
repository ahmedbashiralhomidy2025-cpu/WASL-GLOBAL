-- WASL GLOBAL trust, safety, and future commerce foundation.
-- User reports/blocks are scoped by RLS. Financial writes are server-only.
create table if not exists public.user_blocks (
  blocker_id uuid not null references auth.users(id) on delete cascade,
  blocked_user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_user_id),
  constraint user_blocks_no_self check (blocker_id <> blocked_user_id)
);
create index if not exists user_blocks_blocked_idx on public.user_blocks(blocked_user_id);
create table if not exists public.content_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users(id) on delete cascade,
  reported_user_id uuid references auth.users(id) on delete set null,
  target_type text not null check (target_type in ('profile','business_page','product','page_link')),
  target_id uuid not null,
  reason text not null check (reason in ('spam','fraud','harassment','hate','sexual_content','violence','copyright','scam','other')),
  details text not null default '' check (char_length(details) <= 2000),
  status text not null default 'pending' check (status in ('pending','reviewing','actioned','dismissed')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);
create index if not exists content_reports_queue_idx on public.content_reports(status, created_at);
create index if not exists content_reports_reporter_idx on public.content_reports(reporter_id, created_at desc);
alter table public.user_blocks enable row level security;
alter table public.content_reports enable row level security;
drop policy if exists user_blocks_owner_read on public.user_blocks;
create policy user_blocks_owner_read on public.user_blocks for select to authenticated using ((select auth.uid()) = blocker_id);
drop policy if exists user_blocks_owner_insert on public.user_blocks;
create policy user_blocks_owner_insert on public.user_blocks for insert to authenticated with check ((select auth.uid()) = blocker_id);
drop policy if exists user_blocks_owner_delete on public.user_blocks;
create policy user_blocks_owner_delete on public.user_blocks for delete to authenticated using ((select auth.uid()) = blocker_id);
drop policy if exists content_reports_submit_own on public.content_reports;
create policy content_reports_submit_own on public.content_reports for insert to authenticated with check ((select auth.uid()) = reporter_id);
drop policy if exists content_reports_read_own on public.content_reports;
create policy content_reports_read_own on public.content_reports for select to authenticated using ((select auth.uid()) = reporter_id);
create table if not exists public.wallet_accounts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  currency_code char(3) not null default 'USD',
  available_balance numeric(14,2) not null default 0 check (available_balance >= 0),
  pending_balance numeric(14,2) not null default 0 check (pending_balance >= 0),
  updated_at timestamptz not null default now()
);
create table if not exists public.wallet_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  transaction_type text not null check (transaction_type in ('sale','commission','refund','payout','adjustment')),
  amount numeric(14,2) not null check (amount > 0),
  currency_code char(3) not null,
  reference text unique,
  status text not null check (status in ('pending','posted','reversed','failed')),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists wallet_transactions_user_idx on public.wallet_transactions(user_id, created_at desc);
create table if not exists public.commission_records (
  id uuid primary key default gen_random_uuid(),
  order_reference text not null unique,
  seller_id uuid not null references auth.users(id) on delete restrict,
  gross_amount numeric(14,2) not null check (gross_amount > 0),
  commission_rate numeric(6,5) not null check (commission_rate >= 0 and commission_rate <= 1),
  commission_amount numeric(14,2) not null check (commission_amount >= 0),
  seller_net_amount numeric(14,2) not null check (seller_net_amount >= 0),
  currency_code char(3) not null,
  status text not null check (status in ('pending','settled','refunded','reversed')),
  created_at timestamptz not null default now()
);
create index if not exists commission_records_seller_idx on public.commission_records(seller_id, created_at desc);
alter table public.wallet_accounts enable row level security;
alter table public.wallet_transactions enable row level security;
alter table public.commission_records enable row level security;
revoke all on public.wallet_accounts, public.wallet_transactions, public.commission_records from anon, authenticated;
grant all on public.wallet_accounts, public.wallet_transactions, public.commission_records to service_role;
