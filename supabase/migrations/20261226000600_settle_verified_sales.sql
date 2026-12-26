-- Release seller proceeds only after a trusted provider settlement confirmation.
create or replace function public.settle_verified_sale(p_order_reference text)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  sale public.commission_records%rowtype;
begin
  select * into sale
  from public.commission_records
  where order_reference = p_order_reference
  for update;

  if not found then
    raise exception 'Sale record not found';
  end if;

  if sale.status = 'settled' then
    return jsonb_build_object('success', true, 'duplicate', true, 'order_reference', p_order_reference, 'status', 'settled');
  end if;

  if sale.status <> 'pending' then
    raise exception 'Sale is not eligible for settlement';
  end if;

  update public.wallet_accounts
  set pending_balance = pending_balance - sale.seller_net_amount,
      available_balance = available_balance + sale.seller_net_amount,
      updated_at = now()
  where user_id = sale.seller_id
    and currency_code = sale.currency_code
    and pending_balance >= sale.seller_net_amount;

  if not found then
    raise exception 'Pending seller balance is missing or insufficient';
  end if;

  update public.wallet_transactions
  set status = 'posted'
  where reference = 'sale:' || p_order_reference
    and user_id = sale.seller_id
    and status = 'pending';

  update public.commission_records
  set status = 'settled'
  where order_reference = p_order_reference;

  return jsonb_build_object('success', true, 'duplicate', false, 'order_reference', p_order_reference,
    'seller_net_amount', sale.seller_net_amount, 'currency_code', sale.currency_code, 'status', 'settled');
end;
$$;
revoke all on function public.settle_verified_sale(text) from public, anon, authenticated;
grant execute on function public.settle_verified_sale(text) to service_role;
