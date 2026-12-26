-- WASL moderation operations: audited moderator decisions and safe content disabling.
alter table public.content_reports
  add column if not exists reviewed_by uuid references auth.users(id) on delete set null,
  add column if not exists resolution_note text not null default '' check (char_length(resolution_note) <= 2000);

alter table public.page_links
  add column if not exists is_active boolean not null default true;

create table if not exists public.moderation_actions (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.content_reports(id) on delete restrict,
  moderator_id uuid not null references auth.users(id) on delete restrict,
  action text not null check (action in ('reviewing','actioned','dismissed')),
  target_type text not null check (target_type in ('profile','business_page','product','page_link')),
  target_id uuid not null,
  note text not null default '' check (char_length(note) <= 2000),
  created_at timestamptz not null default now()
);
create index if not exists moderation_actions_report_idx
  on public.moderation_actions(report_id, created_at desc);
alter table public.moderation_actions enable row level security;
revoke all on public.moderation_actions from anon, authenticated;
grant all on public.moderation_actions to service_role;

create or replace function public.admin_resolve_content_report(
  p_report_id uuid,
  p_moderator_id uuid,
  p_status text,
  p_note text default ''
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  r public.content_reports%rowtype;
  affected integer;
begin
  if p_status not in ('reviewing','actioned','dismissed') then
    raise exception 'Invalid moderation status';
  end if;
  if char_length(coalesce(p_note,'')) > 2000 then
    raise exception 'Resolution note is too long';
  end if;

  select * into r from public.content_reports
  where id = p_report_id for update;
  if not found then
    raise exception 'Report not found';
  end if;

  if p_status = 'actioned' then
    case r.target_type
      when 'profile' then
        update public.profiles set is_public = false where id = r.target_id;
      when 'business_page' then
        update public.business_pages set is_published = false where id = r.target_id;
      when 'product' then
        update public.products set is_available = false where id = r.target_id;
      when 'page_link' then
        update public.page_links set is_active = false where id = r.target_id;
    end case;
    get diagnostics affected = row_count;
    if affected = 0 then
      raise exception 'Reported content no longer exists';
    end if;
  end if;

  update public.content_reports
  set status = p_status,
      reviewed_by = p_moderator_id,
      reviewed_at = now(),
      resolution_note = coalesce(p_note,'')
  where id = p_report_id;

  insert into public.moderation_actions
    (report_id, moderator_id, action, target_type, target_id, note)
  values
    (p_report_id, p_moderator_id, p_status, r.target_type, r.target_id, coalesce(p_note,''));

  return jsonb_build_object('success', true, 'report_id', p_report_id, 'status', p_status);
end;
$$;

revoke all on function public.admin_resolve_content_report(uuid, uuid, text, text) from public, anon, authenticated;
grant execute on function public.admin_resolve_content_report(uuid, uuid, text, text) to service_role;
