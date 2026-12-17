begin;

select plan(36);

select has_table('public', 'kerdo_booking_events', 'append-only booking event table exists');
select has_column('public', 'kerdo_bookings', 'updated_at', 'booking update timestamp exists');
select has_function(
    'public',
    'kerdo_transition_booking',
    array['uuid', 'text', 'text'],
    'booking transition RPC exists'
);

insert into auth.users (
    id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
 ('40000000-0000-4000-8000-000000000001','authenticated','authenticated','lifecycle-customer@example.invalid','',pg_catalog.now(), '{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now()),
 ('40000000-0000-4000-8000-000000000002','authenticated','authenticated','lifecycle-provider-a@example.invalid','',pg_catalog.now(), '{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now()),
 ('40000000-0000-4000-8000-000000000003','authenticated','authenticated','lifecycle-provider-b@example.invalid','',pg_catalog.now(), '{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now());

insert into kerdo_private.user_roles (user_id, role, granted_by)
values
 ('40000000-0000-4000-8000-000000000002','provider','40000000-0000-4000-8000-000000000002'),
 ('40000000-0000-4000-8000-000000000003','provider','40000000-0000-4000-8000-000000000002');

insert into public.kerdo_provider_accounts (user_id, approved_by)
values
 ('40000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000002'),
 ('40000000-0000-4000-8000-000000000003','40000000-0000-4000-8000-000000000002');

set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','40000000-0000-4000-8000-000000000002',true);

with inserted as (
    insert into public.kerdo_service_listings(
        provider_user_id, title, description, base_price_idr
    )
    values (
        '40000000-0000-4000-8000-000000000002',
        'Lifecycle Test Service',
        'Synthetic listing for booking state lifecycle test',
        75000
    )
    returning service_id
)
select pg_catalog.set_config('test.lifecycle_service', service_id::text, true)
from inserted;

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','40000000-0000-4000-8000-000000000001',true);
select pg_catalog.set_config(
    'test.lifecycle_schedule',
    (pg_catalog.now() + interval '2 days')::text,
    true
);

select pg_catalog.set_config(
    'test.lifecycle_booking',
    public.kerdo_create_booking(
        '50000000-0000-4000-8000-000000000001',
        pg_catalog.current_setting('test.lifecycle_service')::uuid,
        pg_catalog.current_setting('test.lifecycle_schedule')::timestamptz,
        'Lifecycle Test Address, Denpasar',
        'Synthetic lifecycle test'
    )::text,
    true
);

select is(
    (select status from public.kerdo_bookings
     where booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid),
    'requested',
    'new booking starts in requested state'
);
select is(
    (select count(*)::integer from public.kerdo_booking_events
     where booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid),
    1,
    'booking creation writes the initial audit event'
);

select throws_ok(
    $$ select public.kerdo_transition_booking(
        pg_catalog.current_setting('test.lifecycle_booking')::uuid,
        'accepted', null
    ) $$,
    '42501', null,
    'customer cannot accept a booking as provider'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','40000000-0000-4000-8000-000000000003',true);

select throws_ok(
    $$ select public.kerdo_transition_booking(
        pg_catalog.current_setting('test.lifecycle_booking')::uuid,
        'accepted', null
    ) $$,
    '42501', null,
    'a different verified provider cannot transition the booking'
);
select is(
    (select count(*)::integer from public.kerdo_booking_events
     where booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid),
    0,
    'unassigned provider cannot read booking events'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','40000000-0000-4000-8000-000000000002',true);

select lives_ok(
    $$ select public.kerdo_transition_booking(
        pg_catalog.current_setting('test.lifecycle_booking')::uuid,
        'accepted', 'Provider accepted the request'
    ) $$,
    'assigned verified provider can accept a booking'
);
select is(
    (select status from public.kerdo_bookings
     where booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid),
    'accepted',
    'booking state is updated to accepted'
);
select is(
    (select count(*)::integer from public.kerdo_booking_events
     where booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid),
    2,
    'acceptance appends one audit event'
);
select is(
    public.kerdo_transition_booking(
        pg_catalog.current_setting('test.lifecycle_booking')::uuid,
        'accepted', 'Duplicate accept retry'
    ),
    'accepted',
    'repeating the current state returns the current state'
);
select is(
    (select count(*)::integer from public.kerdo_booking_events
     where booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid),
    2,
    'idempotent transition retry does not duplicate the event'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','40000000-0000-4000-8000-000000000001',true);

select throws_ok(
    $q$ select public.kerdo_transition_booking(
        pg_catalog.current_setting('test.lifecycle_booking')::uuid,
        'in_progress', null
    ) $q$,
    '42501', null,
    'customer cannot start provider fulfillment'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','40000000-0000-4000-8000-000000000002',true);

select throws_ok(
    $q$ select public.kerdo_transition_booking(
        pg_catalog.current_setting('test.lifecycle_booking')::uuid,
        'in_progress', null
    ) $q$,
    '55000', null,
    'assigned provider cannot start fulfillment before payment is confirmed'
);
select is(
    (select status from public.kerdo_bookings
     where booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid),
    'accepted',
    'unpaid fulfillment attempt leaves booking accepted'
);

reset role;
set local role service_role;
select pg_catalog.set_config('request.jwt.claim.role','service_role',true);
insert into public.kerdo_payment_intents(
    booking_id,customer_user_id,provider_order_id,amount_idr,checkout_url
)
select booking.booking_id,booking.customer_user_id,'kerdo-lifecycle-paid-order',
       booking.customer_total_idr,'https://app.sandbox.midtrans.com/snap/v1/transactions/test'
from public.kerdo_bookings as booking
where booking.booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid;

select ok(
    public.kerdo_apply_midtrans_notification(
        'kerdo-lifecycle-paid-order','lifecycle-payment-confirmed','paid','lifecycle-midtrans-tx'
    ),
    'trusted payment notification confirms payment before fulfillment'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','40000000-0000-4000-8000-000000000002',true);

select lives_ok(
    $$ select public.kerdo_transition_booking(
        pg_catalog.current_setting('test.lifecycle_booking')::uuid,
        'in_progress', 'Work started'
    ) $$,
    'assigned provider can start fulfillment'
);
select is(
    (select status from public.kerdo_bookings
     where booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid),
    'in_progress',
    'booking state is updated to in_progress'
);
select is(
    (select count(*)::integer from public.kerdo_booking_events
     where booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid),
    3,
    'start of fulfillment appends an audit event'
);

select lives_ok(
    $$ select public.kerdo_transition_booking(
        pg_catalog.current_setting('test.lifecycle_booking')::uuid,
        'completed', 'Provider marked the work complete'
    ) $$,
    'assigned provider can mark fulfillment completed'
);
select is(
    (select status from public.kerdo_bookings
     where booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid),
    'completed',
    'booking state is updated to completed'
);
select is(
    (select count(*)::integer from public.kerdo_booking_events
     where booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid),
    4,
    'completion appends an audit event'
);
select throws_ok(
    $$ select public.kerdo_transition_booking(
        pg_catalog.current_setting('test.lifecycle_booking')::uuid,
        'accepted', null
    ) $$,
    '55000', null,
    'completed booking cannot move back to accepted'
);
select is(
    public.kerdo_transition_booking(
        pg_catalog.current_setting('test.lifecycle_booking')::uuid,
        'completed', 'Repeated completion notification'
    ),
    'completed',
    'repeated completion request is an idempotent no-op'
);
select is(
    (select count(*)::integer from public.kerdo_booking_events
     where booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid),
    4,
    'repeated completion does not create another event'
);
select is(
    (select count(*)::integer from public.kerdo_booking_events),
    4,
    'assigned provider can read lifecycle events'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','40000000-0000-4000-8000-000000000001',true);

select is(
    (select count(*)::integer from public.kerdo_booking_events),
    4,
    'customer can read events for their own booking'
);
select throws_ok(
    $$ update public.kerdo_booking_events
       set event_note = 'tampered'
       where booking_id = pg_catalog.current_setting('test.lifecycle_booking')::uuid $$,
    '42501', null,
    'customer cannot modify immutable booking events'
);
select throws_ok(
    $$ insert into public.kerdo_booking_events(booking_id, to_status)
       values (
         pg_catalog.current_setting('test.lifecycle_booking')::uuid,
         'completed'
       ) $$,
    '42501', null,
    'customer cannot forge booking events'
);

select pg_catalog.set_config(
    'test.lifecycle_rejected_booking',
    public.kerdo_create_booking(
        '50000000-0000-4000-8000-000000000002',
        pg_catalog.current_setting('test.lifecycle_service')::uuid,
        (pg_catalog.now() + interval '3 days'),
        'Second Lifecycle Address, Denpasar',
        null
    )::text,
    true
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','40000000-0000-4000-8000-000000000002',true);

select lives_ok(
    $$ select public.kerdo_transition_booking(
        pg_catalog.current_setting('test.lifecycle_rejected_booking')::uuid,
        'rejected', 'Provider cannot fulfil this request'
    ) $$,
    'provider can reject a requested booking'
);
select is(
    (select status from public.kerdo_bookings
     where booking_id = pg_catalog.current_setting('test.lifecycle_rejected_booking')::uuid),
    'rejected',
    'rejected booking becomes terminal'
);
select is(
    (select count(*)::integer from public.kerdo_booking_events
     where booking_id = pg_catalog.current_setting('test.lifecycle_rejected_booking')::uuid),
    2,
    'rejection is recorded after the initial request event'
);
select throws_ok(
    $$ select public.kerdo_transition_booking(
        pg_catalog.current_setting('test.lifecycle_rejected_booking')::uuid,
        'accepted', null
    ) $$,
    '55000', null,
    'rejected booking cannot be accepted later'
);
select is(
    public.kerdo_transition_booking(
        pg_catalog.current_setting('test.lifecycle_rejected_booking')::uuid,
        'rejected', 'Duplicate rejection retry'
    ),
    'rejected',
    'repeated rejection is idempotent'
);
select is(
    (select count(*)::integer from public.kerdo_booking_events
     where booking_id = pg_catalog.current_setting('test.lifecycle_rejected_booking')::uuid),
    2,
    'repeated rejection does not create a duplicate event'
);

reset role;
select * from finish();
rollback;
