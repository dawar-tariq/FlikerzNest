-- Flickerz Nest — Customer Support Tickets
-- Run this entire file once in Supabase SQL Editor.
-- Safe to re-run. Preserves the previous public.support_messages table and data.
begin;

create table if not exists public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  source_type text not null default 'member'
    check (source_type in ('member','stream_report')),
  stream_report_id uuid unique references public.stream_reports(id) on delete set null,
  category text not null default 'general'
    check (category in ('general','account','playback','billing','suggestion','other','stream_report')),
  subject text not null check (char_length(btrim(subject)) between 3 and 160),
  description text not null check (char_length(btrim(description)) between 3 and 5000),
  status text not null default 'open'
    check (status in ('open','in_progress','resolved','closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  resolved_at timestamptz,
  constraint support_ticket_source_consistency check (
    (source_type = 'member' and stream_report_id is null)
    or (source_type = 'stream_report' and stream_report_id is not null)
  )
);

create index if not exists support_tickets_user_updated_idx
  on public.support_tickets(user_id, updated_at desc);
create index if not exists support_tickets_status_updated_idx
  on public.support_tickets(status, updated_at desc);

create table if not exists public.support_replies (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.support_tickets(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete restrict,
  body text not null check (char_length(btrim(body)) between 1 and 5000),
  created_at timestamptz not null default now()
);
create index if not exists support_replies_ticket_created_idx
  on public.support_replies(ticket_id, created_at);

create table if not exists public.support_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  ticket_id uuid not null references public.support_tickets(id) on delete cascade,
  reply_id uuid not null unique references public.support_replies(id) on delete cascade,
  title text not null default 'Flickerz Nest Support',
  body text not null,
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists support_notifications_unread_idx
  on public.support_notifications(user_id, created_at desc) where read_at is null;

alter table public.support_tickets enable row level security;
alter table public.support_replies enable row level security;
alter table public.support_notifications enable row level security;

drop policy if exists support_tickets_read_owner_or_admin on public.support_tickets;
create policy support_tickets_read_owner_or_admin on public.support_tickets
  for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin());

drop policy if exists support_tickets_create_member on public.support_tickets;
create policy support_tickets_create_member on public.support_tickets
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and source_type = 'member'
    and stream_report_id is null
    and status = 'open'
    and resolved_at is null
  );

drop policy if exists support_tickets_update_admin on public.support_tickets;
create policy support_tickets_update_admin on public.support_tickets
  for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists support_tickets_delete_admin on public.support_tickets;
create policy support_tickets_delete_admin on public.support_tickets
  for delete to authenticated using (public.is_admin());

drop policy if exists support_replies_read_ticket_owner_or_admin on public.support_replies;
create policy support_replies_read_ticket_owner_or_admin on public.support_replies
  for select to authenticated
  using (
    public.is_admin()
    or exists (
      select 1 from public.support_tickets t
      where t.id = support_replies.ticket_id and t.user_id = (select auth.uid())
    )
  );

drop policy if exists support_replies_insert_admin_only on public.support_replies;
create policy support_replies_insert_admin_only on public.support_replies
  for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and public.is_admin()
    and exists (select 1 from public.support_tickets t where t.id = support_replies.ticket_id)
  );

drop policy if exists support_replies_delete_admin_only on public.support_replies;
create policy support_replies_delete_admin_only on public.support_replies
  for delete to authenticated using (public.is_admin());

drop policy if exists support_notifications_read_owner_or_admin on public.support_notifications;
create policy support_notifications_read_owner_or_admin on public.support_notifications
  for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin());

drop policy if exists support_notifications_mark_read_owner on public.support_notifications;
create policy support_notifications_mark_read_owner on public.support_notifications
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

revoke all on public.support_tickets, public.support_replies, public.support_notifications from public, anon;
grant select, insert, update, delete on public.support_tickets to authenticated;
grant select, insert, delete on public.support_replies to authenticated;
grant select on public.support_notifications to authenticated;
-- Members can acknowledge a notification, but cannot rewrite its ticket, text or owner.
grant update (read_at) on public.support_notifications to authenticated;

-- Each existing and future broken-stream report becomes its own support ticket.
-- The unique stream_report_id prevents duplicate tickets when this migration is rerun.
create or replace function public.sync_stream_report_to_support_ticket()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reason text;
  v_description text;
begin
  v_reason := case new.reason
    when 'black' then 'Black screen / never loads'
    when 'buffer' then 'Keeps buffering'
    when 'wrong' then 'Wrong movie or episode'
    when 'audio' then 'No sound / wrong language'
    else 'Something else'
  end;
  v_description := v_reason ||
    case when nullif(btrim(coalesce(new.note,'')), '') is not null
      then E'\n\nMember note: ' || btrim(new.note) else '' end ||
    E'\n\nTitle: ' || coalesce(new.title,'Unknown title') ||
    E'\nMedia type: ' || coalesce(new.media_type,'unknown') ||
    case when new.season is not null then E'\nSeason: ' || new.season::text else '' end ||
    case when new.episode is not null then E'\nEpisode: ' || new.episode::text else '' end ||
    case when new.server is not null then E'\nServer: ' || new.server else '' end;

  insert into public.support_tickets
    (user_id, source_type, stream_report_id, category, subject, description, status, created_at, updated_at)
  values
    (new.user_id, 'stream_report', new.id, 'stream_report',
     left('Playback issue: ' || coalesce(new.title,'Unknown title'),160),
     left(v_description,5000),
     case when new.status = 'fixed' then 'resolved' when new.status = 'ignored' then 'closed' else 'open' end,
     coalesce(new.created_at,now()), now())
  on conflict (stream_report_id) do update
    set status = excluded.status, updated_at = now();

  return new;
end;
$$;

drop trigger if exists stream_report_support_ticket_sync on public.stream_reports;
create trigger stream_report_support_ticket_sync
  after insert or update of status on public.stream_reports
  for each row execute function public.sync_stream_report_to_support_ticket();

-- Backfill reports submitted before this migration.
insert into public.support_tickets
  (user_id, source_type, stream_report_id, category, subject, description, status, created_at, updated_at)
select
  r.user_id, 'stream_report', r.id, 'stream_report',
  left('Playback issue: ' || coalesce(r.title,'Unknown title'),160),
  left(
    (case r.reason
      when 'black' then 'Black screen / never loads'
      when 'buffer' then 'Keeps buffering'
      when 'wrong' then 'Wrong movie or episode'
      when 'audio' then 'No sound / wrong language'
      else 'Something else' end) ||
    case when nullif(btrim(coalesce(r.note,'')), '') is not null then E'\n\nMember note: ' || btrim(r.note) else '' end ||
    E'\n\nTitle: ' || coalesce(r.title,'Unknown title') ||
    E'\nMedia type: ' || coalesce(r.media_type,'unknown') ||
    case when r.season is not null then E'\nSeason: ' || r.season::text else '' end ||
    case when r.episode is not null then E'\nEpisode: ' || r.episode::text else '' end ||
    case when r.server is not null then E'\nServer: ' || r.server else '' end,
    5000),
  case when r.status = 'fixed' then 'resolved' when r.status = 'ignored' then 'closed' else 'open' end,
  r.created_at, coalesce(r.resolved_at,r.created_at)
from public.stream_reports r
on conflict (stream_report_id) do nothing;

-- Keep the ticket status aligned when admins resolve/reopen a source report.
create or replace function public.sync_support_ticket_from_stream_report()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.support_tickets
     set status = case
       when new.status = 'fixed' then 'resolved'
       when new.status = 'ignored' then 'closed'
       else 'open'
     end,
     resolved_at = case when new.status = 'fixed' then coalesce(new.resolved_at,now()) else null end,
     updated_at = now()
   where stream_report_id = new.id;
  return new;
end;
$$;
drop trigger if exists stream_report_support_status_sync on public.stream_reports;
create trigger stream_report_support_status_sync
  after update of status on public.stream_reports
  for each row execute function public.sync_support_ticket_from_stream_report();

-- An admin response creates a durable notification for the ticket owner.
create or replace function public.notify_member_of_support_reply()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
begin
  select user_id into v_user_id
    from public.support_tickets where id = new.ticket_id;
  -- Only an official staff reply should notify the member; never notify a member about their own message.
  if v_user_id is not null and public.is_admin() then
    insert into public.support_notifications(user_id,ticket_id,reply_id,body)
    values (v_user_id,new.ticket_id,new.id,left(new.body,500));
  end if;
  update public.support_tickets set updated_at = now() where id = new.ticket_id;
  return new;
end;
$$;
drop trigger if exists support_reply_notify_member on public.support_replies;
create trigger support_reply_notify_member
  after insert on public.support_replies
  for each row execute function public.notify_member_of_support_reply();

-- Enable realtime for live ticket/reply/notification updates when publication exists.
do $$
declare t text;
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach t in array array['support_tickets','support_replies','support_notifications'] loop
      if not exists (
        select 1 from pg_publication_tables
        where pubname='supabase_realtime' and schemaname='public' and tablename=t
      ) then
        execute format('alter publication supabase_realtime add table public.%I', t);
      end if;
    end loop;
  end if;
exception when others then
  raise notice 'Realtime publication update skipped: %', sqlerrm;
end $$;

commit;

-- Verification: these should return 3 tables and counts for migrated reports.
-- select table_name from information_schema.tables
-- where table_schema='public' and table_name in ('support_tickets','support_replies','support_notifications');
-- select source_type,status,count(*) from public.support_tickets group by 1,2 order by 1,2;
