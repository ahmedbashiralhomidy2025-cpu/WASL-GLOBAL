-- Grant only the user-facing operations protected by the RLS policies.
grant select, insert, delete on public.user_blocks to authenticated;
grant select, insert on public.content_reports to authenticated;
grant all on public.user_blocks, public.content_reports to service_role;
