-- Participant-only messaging for accepted bookings.
begin;

create table public.kerdo_conversations (
  conversation_id uuid primary key default pg_catalog.gen_random_uuid(),
  booking_id uuid not null unique
    references public.kerdo_bookings(booking_id) on delete cascade,
  created_at timestamptz not null default pg_catalog.now(),
  updated_at timestamptz not null default pg_catalog.now()
);

create table public.kerdo_messages (
  message_id uuid primary key default pg_catalog.gen_random_uuid(),
  conversation_id uuid not null
    references public.kerdo_conversations(conversation_id) on delete cascade,
  sender_user_id uuid not null references auth.users(id) on delete restrict,
  body text not null
    check (pg_catalog.char_length(pg_catalog.btrim(body)) between 1 and 4000),
  created_at timestamptz not null default pg_catalog.now()
);

create index kerdo_messages_conversation_created_idx
  on public.kerdo_messages(conversation_id, created_at, message_id);

alter table public.kerdo_conversations enable row level security;
alter table public.kerdo_messages enable row level security;
revoke all on public.kerdo_conversations from public, anon, authenticated;
revoke all on public.kerdo_messages from public, anon, authenticated;
grant select on public.kerdo_conversations to authenticated;
grant select, insert (conversation_id, sender_user_id, body)
  on public.kerdo_messages to authenticated;

create policy "kerdo_conversations_accepted_booking_participants_read"
  on public.kerdo_conversations
  for select
  to authenticated
  using (
    exists (
      select 1
        from public.kerdo_bookings as booking
       where booking.booking_id = kerdo_conversations.booking_id
         and booking.status in ('accepted', 'in_progress', 'completed')
         and (
           booking.customer_user_id = (select auth.uid())
           or booking.provider_user_id = (select auth.uid())
         )
    )
  );

create policy "kerdo_messages_accepted_booking_participants_read"
  on public.kerdo_messages
  for select
  to authenticated
  using (
    exists (
      select 1
        from public.kerdo_conversations as conversation
        join public.kerdo_bookings as booking
          on booking.booking_id = conversation.booking_id
       where conversation.conversation_id = kerdo_messages.conversation_id
         and booking.status in ('accepted', 'in_progress', 'completed')
         and (
           booking.customer_user_id = (select auth.uid())
           or booking.provider_user_id = (select auth.uid())
         )
    )
  );

create policy "kerdo_messages_participant_send_as_self"
  on public.kerdo_messages
  for insert
  to authenticated
  with check (
    sender_user_id = (select auth.uid())
    and exists (
      select 1
        from public.kerdo_conversations as conversation
        join public.kerdo_bookings as booking
          on booking.booking_id = conversation.booking_id
       where conversation.conversation_id = kerdo_messages.conversation_id
         and booking.status in ('accepted', 'in_progress', 'completed')
         and (
           booking.customer_user_id = (select auth.uid())
           or booking.provider_user_id = (select auth.uid())
         )
    )
  );

create or replace function public.kerdo_create_conversation_for_booking()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.kerdo_conversations(booking_id)
  values (new.booking_id)
  on conflict (booking_id) do nothing;
  return new;
end;
$function$;

revoke all on function public.kerdo_create_conversation_for_booking()
  from public, anon, authenticated;

create trigger kerdo_bookings_create_conversation
  after insert on public.kerdo_bookings
  for each row
  execute function public.kerdo_create_conversation_for_booking();

insert into public.kerdo_conversations(booking_id)
select booking.booking_id
from public.kerdo_bookings as booking
on conflict (booking_id) do nothing;

create or replace function public.kerdo_touch_conversation_on_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  update public.kerdo_conversations
     set updated_at = pg_catalog.now()
   where conversation_id = new.conversation_id;
  return new;
end;
$function$;

revoke all on function public.kerdo_touch_conversation_on_message()
  from public, anon, authenticated;

create trigger kerdo_messages_touch_conversation
  after insert on public.kerdo_messages
  for each row
  execute function public.kerdo_touch_conversation_on_message();

do $publication$
begin
  if exists (
    select 1 from pg_catalog.pg_publication
    where pubname = 'supabase_realtime'
  ) then
    begin
      execute 'alter publication supabase_realtime add table public.kerdo_messages';
    exception when duplicate_object then
      null;
    end;
  end if;
end
$publication$;

commit;
