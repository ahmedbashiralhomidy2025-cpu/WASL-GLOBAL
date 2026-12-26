-- Explicitly deny direct client access to server-managed configuration and audit data.
drop policy if exists commerce_settings_deny_clients on public.commerce_settings;
create policy commerce_settings_deny_clients on public.commerce_settings
  for all to anon, authenticated using (false) with check (false);

drop policy if exists moderation_actions_deny_clients on public.moderation_actions;
create policy moderation_actions_deny_clients on public.moderation_actions
  for all to anon, authenticated using (false) with check (false);

drop policy if exists subscriptions_deny_clients on public.subscriptions;
create policy subscriptions_deny_clients on public.subscriptions
  for all to anon, authenticated using (false) with check (false);
