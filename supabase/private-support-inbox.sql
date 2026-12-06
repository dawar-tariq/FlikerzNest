-- Flickerz Nest private member support inbox
-- Run once in Supabase SQL Editor. Safe to re-run.
begin;

create table if not exists public.support_messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 5000),
  created_at timestamptz not null default now()
);

create index if not exists support_messages_thread_idx
  on public.support_messages(user_id, created_at);

alter table public.support_messages enable row level security;

drop policy if exists support_messages_read_participant on public.support_messages;
create policy support_messages_read_participant
  on public.support_messages for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin());

drop policy if exists support_messages_send_member_or_admin on public.support_messages;
create policy support_messages_send_member_or_admin
  on public.support_messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and (
      user_id = (select auth.uid())
      or public.is_admin()
    )
  );

grant select, insert on public.support_messages to authenticated;
revoke all on public.support_messages from anon;

commit;

-- Expected access:
-- * Members can read their own thread and send messages only in their thread.
-- * Admins can read all threads and reply as themselves to any member.
-- * Anonymous visitors cannot read or send private messages.
