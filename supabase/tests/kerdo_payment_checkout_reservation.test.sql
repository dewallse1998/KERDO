begin;
select plan(14);

select has_column('public','kerdo_payment_intents','checkout_url','payment intent retains checkout URL field');
select has_index('public','kerdo_payment_intents','kerdo_one_open_payment_intent_per_booking',
  'only one creating or pending payment attempt is indexed per booking');

insert into auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
values
 ('31000000-0000-4000-8000-000000000011','authenticated','authenticated','checkout-provider@example.invalid','',pg_catalog.now(),'{"provider":"email"}','{}',pg_catalog.now(),pg_catalog.now()),
 ('31000000-0000-4000-8000-000000000012','authenticated','authenticated','checkout-customer@example.invalid','',pg_catalog.now(),'{"provider":"email"}','{}',pg_catalog.now(),pg_catalog.now());

insert into kerdo_private.user_roles(user_id,role,granted_by)
values ('31000000-0000-4000-8000-000000000011','provider','31000000-0000-4000-8000-000000000011');
insert into public.kerdo_provider_accounts(user_id,approved_by)
values ('31000000-0000-4000-8000-000000000011','31000000-0000-4000-8000-000000000011');
insert into public.kerdo_service_listings(provider_user_id,title,description,base_price_idr)
values ('31000000-0000-4000-8000-000000000011','Checkout Test Service','Synthetic service for checkout reservation tests',100000);

create temporary table kerdo_checkout_test_context(booking_id uuid);
grant select,insert on kerdo_checkout_test_context to authenticated,service_role;
create temporary table kerdo_checkout_failure_context(booking_id uuid);
grant select,insert on kerdo_checkout_failure_context to authenticated,service_role;

set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','31000000-0000-4000-8000-000000000012',true);
select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
insert into kerdo_checkout_test_context(booking_id)
select public.kerdo_create_booking(
  '31000000-0000-4000-8000-000000000099',
  (select service_id from public.kerdo_service_listings limit 1),
  pg_catalog.now() + interval '2 days',
  'Checkout Reservation Test Address, Denpasar',
  null
);
insert into kerdo_checkout_failure_context(booking_id)
select public.kerdo_create_booking(
  '31000000-0000-4000-8000-000000000098',
  (select service_id from public.kerdo_service_listings limit 1),
  pg_catalog.now() + interval '3 days',
  'Checkout Failure Test Address, Denpasar',
  null
);

reset role;
set local role service_role;
select pg_catalog.set_config('request.jwt.claim.role','service_role',true);

insert into public.kerdo_payment_intents(
  booking_id,customer_user_id,provider_order_id,amount_idr,checkout_url,status
)
select booking_id,'31000000-0000-4000-8000-000000000012',
       'kerdo-creating-order',115000,null,'creating'
from kerdo_checkout_test_context;
update public.kerdo_bookings
   set payment_status='pending'
 where booking_id=(select booking_id from kerdo_checkout_test_context);

select ok(
  public.kerdo_apply_midtrans_notification(
    'kerdo-creating-order',pg_catalog.repeat('f',64),'pending',null
  ),
  'pending notification received during reservation is acknowledged'
);
select is(
  (select status from public.kerdo_payment_intents where provider_order_id='kerdo-creating-order'),
  'creating',
  'pending notification cannot finalize a checkout before its redirect URL is saved'
);
select is(
  (select payment_status from public.kerdo_bookings
   where booking_id=(select booking_id from kerdo_checkout_test_context)),
  'pending',
  'reservation retains the booking pending state during checkout creation'
);

select is(
  (select status from public.kerdo_payment_intents where provider_order_id='kerdo-creating-order'),
  'creating',
  'payment reservation exists before remote gateway checkout is ready'
);

select is(
  (select checkout_url from public.kerdo_payment_intents where provider_order_id='kerdo-creating-order'),
  null::text,
  'checkout URL remains null while gateway request is in progress'
);

select throws_ok(
  $$ insert into public.kerdo_payment_intents(
       booking_id,customer_user_id,provider_order_id,amount_idr,checkout_url,status
     )
     select booking_id,'31000000-0000-4000-8000-000000000012',
            'kerdo-second-creating-order',115000,null,'creating'
     from kerdo_checkout_test_context $$,
  '23505',null,
  'concurrent checkout cannot reserve a second creating attempt'
);

select throws_ok(
  $$ insert into public.kerdo_payment_intents(
       booking_id,customer_user_id,provider_order_id,amount_idr,checkout_url,status
     )
     select booking_id,'31000000-0000-4000-8000-000000000012',
            'kerdo-second-pending-order',115000,
            'https://app.sandbox.midtrans.com/snap/v1/transactions/test','pending'
     from kerdo_checkout_test_context $$,
  '23505',null,
  'pending attempt cannot race with a creating reservation'
);

update public.kerdo_payment_intents
   set checkout_url='https://app.sandbox.midtrans.com/snap/v1/transactions/ready',
       status='pending'
 where provider_order_id='kerdo-creating-order';

select is(
  (select status from public.kerdo_payment_intents where provider_order_id='kerdo-creating-order'),
  'pending',
  'reservation can be finalized after the gateway returns a checkout URL'
);

select is(
  (select checkout_url from public.kerdo_payment_intents where provider_order_id='kerdo-creating-order'),
  'https://app.sandbox.midtrans.com/snap/v1/transactions/ready',
  'finalized payment intent stores the gateway checkout URL'
);

insert into public.kerdo_payment_intents(
  booking_id,customer_user_id,provider_order_id,amount_idr,checkout_url,status
)
select booking_id,'31000000-0000-4000-8000-000000000012',
       'kerdo-failing-order',115000,null,'creating'
from kerdo_checkout_failure_context;
update public.kerdo_bookings
   set payment_status='pending'
 where booking_id=(select booking_id from kerdo_checkout_failure_context);

select ok(
  public.kerdo_fail_payment_checkout(
    (select payment_intent_id from public.kerdo_payment_intents
     where provider_order_id='kerdo-failing-order')
  ),
  'gateway failure atomically closes its creating reservation'
);
select is(
  (select status from public.kerdo_payment_intents where provider_order_id='kerdo-failing-order'),
  'failed',
  'failed gateway reservation is no longer blocking a retry'
);
select is(
  (select payment_status from public.kerdo_bookings
   where booking_id=(select booking_id from kerdo_checkout_failure_context)),
  'failed',
  'booking payment state reflects failed checkout only after no open attempt remains'
);

reset role;
select * from finish();
rollback;
