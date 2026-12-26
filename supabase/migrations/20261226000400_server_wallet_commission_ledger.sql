-- Server-ledger foundation. Clients may read only their own ledger; only service_role may post sales.
create table if not exists public.commerce_settings (
  singleton boolean primary key default true check (singleton),
  commission_rate numeric(6,5) not null default 0.05000 check (commission_rate >= 0 and commission_rate <= 0.30),
  enabled boolean not null default false,
  updated_at timestamptz not null default now()
);
insert into public.commerce_settings(singleton, commission_rate, enabled)
values (true, 0.05000, false)
on conflict (singleton) do nothing;
alter table public.commerce_settings enable row level security;
revoke all on public.commerce_settings from anon, authenticated;
grant all on public.commerce_settings to service_role;

drop policy if exists wallet_accounts_read_own on public.wallet_accounts;
create policy wallet_accounts_read_own on public.wallet_accounts
  for select to authenticated using ((select auth.uid()) = user_id);
drop policy if exists wallet_transactions_read_own on public.wallet_transactions;
create policy wallet_transactions_read_own on public.wallet_transactions
  for select to authenticated using ((select auth.uid()) = user_id);
drop policy if exists commission_records_read_own on public.commission_records;
create policy commission_records_read_own on public.commission_records
  for select to authenticated using ((select auth.uid()) = seller_id);
grant select on public.wallet_accounts, public.wallet_transactions, public.commission_records to authenticated;
revoke insert, update, delete on public.wallet_accounts, public.wallet_transactions, public.commission_records from anon, authenticated;

create or replace function public.record_verified_sale(
  p_order_reference text,
  p_seller_id uuid,
  p_gross_amount numeric,
  p_currency_code text
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  cfg public.commerce_settings%rowtype;
  rate numeric(6,5);
  fee numeric(14,2);
  seller_net numeric(14,2);
  existing public.commission_records%rowtype;
begin
  if p_order_reference is null or length(trim(p_order_reference)) < 6 or length(p_order_reference) > 160 then
    raise exception 'Invalid order reference';
  end if;
  if p_seller_id is null or p_gross_amount is null or p_gross_amount <= 0 or p_gross_amount > 10000000 then
    raise exception 'Invalid seller or amount';
  end if;
  if p_currency_code !~ '^[A-Z]{3}$' then
    raise exception 'Invalid currency code';
  end if;

  select * into cfg from public.commerce_settings where singleton = true;
  if not found or not cfg.enabled then
    raise exception 'Commerce ledger is disabled until payment provider and commission settings are approved';
  end if;
  rate := cfg.commission_rate;
  fee := round(p_gross_amount * rate, 2);
  seller_net := round(p_gross_amount - fee, 2);

  insert into public.commission_records
    (order_reference, seller_id, gross_amount, commission_rate, commission_amount, seller_net_amount, currency_code, status)
  values
    (p_order_reference, p_seller_id, p_gross_amount, rate, fee, seller_net, p_currency_code, 'pending')
  on conflict (order_reference) do nothing;

  if not found then
    select * into existing from public.commission_records where order_reference = p_order_reference;
    if existing.seller_id <> p_seller_id
      or existing.gross_amount <> p_gross_amount
      or existing.currency_code <> p_currency_code then
      raise exception 'Order reference already exists with different payment details';
    end if;
    return jsonb_build_object('success', true, 'duplicate', true, 'order_reference', p_order_reference,
      'commission_amount', existing.commission_amount, 'seller_net_amount', existing.seller_net_amount);
  end if;

  insert into public.wallet_accounts(user_id, currency_code, pending_balance)
  values (p_seller_id, p_currency_code, seller_net)
  on conflict (user_id) do update
    set pending_balance = public.wallet_accounts.pending_balance + excluded.pending_balance,
        updated_at = now()
    where public.wallet_accounts.currency_code = excluded.currency_code;

  if not found then
    raise exception 'Seller wallet currency does not match payment currency';
  end if;

  insert into public.wallet_transactions
    (user_id, transaction_type, amount, currency_code, reference, status, metadata)
  values
    (p_seller_id, 'sale', seller_net, p_currency_code, 'sale:' || p_order_reference, 'pending',
     jsonb_build_object('order_reference', p_order_reference, 'gross_amount', p_gross_amount,
       'commission_amount', fee, 'commission_rate', rate));

  return jsonb_build_object('success', true, 'duplicate', false, 'order_reference', p_order_reference,
    'gross_amount', p_gross_amount, 'commission_amount', fee, 'seller_net_amount', seller_net,
    'currency_code', p_currency_code, 'status', 'pending');
end;
$$;
revoke all on function public.record_verified_sale(text, uuid, numeric, text) from public, anon, authenticated;
grant execute on function public.record_verified_sale(text, uuid, numeric, text) to service_role;
