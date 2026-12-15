-- Auditable, provider-authorized booking progression.
-- Cancellation/refund remain excluded pending business rules. Payment state is enforced
-- here before fulfillment. Requires the identity, booking, and payment migrations.

begin;

alter table public.kerdo_bookings
    drop constraint if exists kerdo_bookings_status_check;

alter table public.kerdo_bookings
    add constraint kerdo_bookings_status_check
    check (status in ('requested', 'accepted', 'in_progress', 'completed', 'rejected'));

alter table public.kerdo_bookings
    add column if not exists updated_at timestamptz not null default pg_catalog.now();

create table public.kerdo_booking_events (
    event_id uuid primary key default pg_catalog.gen_random_uuid(),
    booking_id uuid not null
        references public.kerdo_bookings(booking_id) on delete restrict,
    actor_user_id uuid
        references auth.users(id) on delete set null,
    from_status text
        check (from_status is null or from_status in (
            'requested', 'accepted', 'in_progress', 'completed', 'rejected'
        )),
    to_status text not null
        check (to_status in (
            'requested', 'accepted', 'in_progress', 'completed', 'rejected'
        )),
    event_note text
        check (event_note is null or pg_catalog.char_length(event_note) <= 500),
    created_at timestamptz not null default pg_catalog.now()
);

create index kerdo_booking_events_booking_created_idx
    on public.kerdo_booking_events (booking_id, created_at, event_id);

alter table public.kerdo_booking_events enable row level security;
revoke all on public.kerdo_booking_events from public, anon, authenticated;
grant select on public.kerdo_booking_events to authenticated;

create policy "kerdo_booking_events_participants_read"
    on public.kerdo_booking_events
    for select
    to authenticated
    using (
        exists (
            select 1
              from public.kerdo_bookings as booking
             where booking.booking_id = kerdo_booking_events.booking_id
               and (
                    booking.customer_user_id = (select auth.uid())
                    or booking.provider_user_id = (select auth.uid())
               )
        )
    );

create or replace function public.kerdo_record_booking_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
    insert into public.kerdo_booking_events (
        booking_id, actor_user_id, from_status, to_status, event_note
    )
    values (
        new.booking_id, new.customer_user_id, null, new.status, 'Booking requested'
    );
    return new;
end;
$function$;

revoke all on function public.kerdo_record_booking_created()
    from public, anon, authenticated;

create trigger kerdo_bookings_record_created
    after insert on public.kerdo_bookings
    for each row
    execute function public.kerdo_record_booking_created();

create or replace function public.kerdo_transition_booking(
    p_booking_id uuid,
    p_next_status text,
    p_event_note text default null
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
    v_actor_id uuid := (select auth.uid());
    v_provider_id uuid;
    v_current_status text;
    v_payment_status text;
    v_note text := nullif(pg_catalog.btrim(p_event_note), '');
begin
    if v_actor_id is null then
        raise exception 'authenticated provider required' using errcode = '42501';
    end if;

    if p_booking_id is null or p_next_status is null then
        raise exception 'booking and next status are required' using errcode = '22023';
    end if;

    if p_next_status not in ('accepted', 'in_progress', 'completed', 'rejected') then
        raise exception 'unsupported booking transition target' using errcode = '22023';
    end if;

    if v_note is not null and pg_catalog.char_length(v_note) > 500 then
        raise exception 'event note is too long' using errcode = '22023';
    end if;

    select booking.provider_user_id, booking.status, booking.payment_status
      into v_provider_id, v_current_status, v_payment_status
      from public.kerdo_bookings as booking
     where booking.booking_id = p_booking_id
     for update;

    if not found then
        raise exception 'booking not found' using errcode = 'P0002';
    end if;

    if v_actor_id <> v_provider_id
       or not exists (
            select 1
              from kerdo_private.user_roles as roles
              join public.kerdo_provider_accounts as verified
                on verified.user_id = roles.user_id
             where roles.user_id = v_actor_id
               and roles.role = 'provider'
       ) then
        raise exception 'assigned verified provider required' using errcode = '42501';
    end if;

    -- Safe retries are no-ops and do not create duplicate audit events.
    if v_current_status = p_next_status then
        return v_current_status;
    end if;

    if not (
        (v_current_status = 'requested' and p_next_status in ('accepted', 'rejected'))
        or (v_current_status = 'accepted' and p_next_status = 'in_progress')
        or (v_current_status = 'in_progress' and p_next_status = 'completed')
    ) then
        raise exception 'booking transition is not allowed from current state'
            using errcode = '55000';
    end if;

    if v_current_status = 'accepted'
       and p_next_status = 'in_progress'
       and v_payment_status is distinct from 'paid' then
        raise exception 'payment must be confirmed before fulfillment starts'
            using errcode = '55000';
    end if;

    update public.kerdo_bookings
       set status = p_next_status,
           updated_at = pg_catalog.now()
     where booking_id = p_booking_id;

    insert into public.kerdo_booking_events (
        booking_id, actor_user_id, from_status, to_status, event_note
    )
    values (
        p_booking_id, v_actor_id, v_current_status, p_next_status, v_note
    );

    return p_next_status;
end;
$function$;

revoke all on function public.kerdo_transition_booking(uuid, text, text)
    from public, anon, authenticated;
grant execute on function public.kerdo_transition_booking(uuid, text, text)
    to authenticated;

commit;
