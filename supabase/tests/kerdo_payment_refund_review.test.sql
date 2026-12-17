begin;
select plan(13);

select has_table('public','kerdo_payment_refund_reviews','refund review inbox exists');

insert into auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
values
 ('30000000-0000-4000-8000-000000000011','authenticated','authenticated','refund-provider@example.invalid','',pg_catalog.now(),'{"provider":"email"}','{}',pg_catalog.now(),pg_catalog.now()),
 ('30000000-0000-4000-8000-000000000012','authenticated','authenticated','refund-customer@example.invalid','',pg_catalog.now(),'{"provider":"email"}','{}',pg_catalog.now(),pg_catalog.now());

insert into kerdo_private.user_roles(user_id,role,granted_by)
values ('30000000-0000-4000-8000-000000000011','provider','30000000-0000-4000-8000-000000000011');
insert into public.kerdo_provider_accounts(user_id,approved_by)
values ('30000000-0000-4000-8000-000000000011','30000000-0000-4000-8000-000000000011');
insert into public.kerdo_service_listings(provider_user_id,title,description,base_price_idr)
values ('30000000-0000-4000-8000-000000000011','Refund Test Service','Synthetic service for refund review tests',100000);

create temporary table kerdo_refund_test_context(booking_id uuid);
grant select,insert on kerdo_refund_test_context to authenticated,service_role;

set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000012',true);
select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
insert into kerdo_refund_test_context(booking_id)
select public.kerdo_create_booking(
  '30000000-0000-4000-8000-000000000099',
  (select service_id from public.kerdo_service_listings limit 1),
  pg_catalog.now() + interval '2 days',
  'Refund Review Test Address, Denpasar',
  null
);

reset role;
set local role service_role;
select pg_catalog.set_config('request.jwt.claim.role','service_role',true);

insert into public.kerdo_payment_intents(
  booking_id,customer_user_id,provider_order_id,amount_idr,checkout_url,status
)
select booking_id,'30000000-0000-4000-8000-000000000012',
       'kerdo-refund-review-order',115000,
       'https://app.sandbox.midtrans.com/snap/v1/transactions/refund-review','pending'
from kerdo_refund_test_context;

select ok(
  public.kerdo_apply_midtrans_notification(
    'kerdo-refund-review-order',pg_catalog.repeat('b',64),'paid','midtrans-refund-review-tx'
  ),
  'trusted payment capture marks the intent paid before refund test'
);

select ok(
  public.kerdo_record_midtrans_refund_review(
    'kerdo-refund-review-order',pg_catalog.repeat('c',64),'partial_refund',
    'midtrans-refund-review-tx','115000.00','25000.00'
  ),
  'signed partial refund notification is accepted into reconciliation inbox'
);

select is(
  (select status from public.kerdo_payment_intents
   where provider_order_id='kerdo-refund-review-order'),
  'refund_pending',
  'partial refund moves payment into review hold, not refunded'
);

select is(
  (select payment_status from public.kerdo_bookings
   where booking_id=(select booking_id from kerdo_refund_test_context)),
  'refund_pending',
  'booking is marked refund pending to prevent another checkout'
);

select is(
  (select count(*)::integer from public.kerdo_payment_refund_reviews
   where provider_order_id='kerdo-refund-review-order'),
  1,
  'refund notification is retained once for reconciliation'
);

select is(
  (select provider_refund_amount from public.kerdo_payment_refund_reviews
   where event_fingerprint=pg_catalog.repeat('c',64)),
  '25000.00',
  'provider refund amount is preserved as received for reconciliation'
);

select is(
  public.kerdo_record_midtrans_refund_review(
    'kerdo-refund-review-order',pg_catalog.repeat('c',64),'partial_refund',
    'midtrans-refund-review-tx','115000.00','25000.00'
  ),
  false,
  'duplicate refund notification is idempotent'
);

insert into public.kerdo_payment_intents(
  booking_id,customer_user_id,provider_order_id,amount_idr,checkout_url,status
)
select booking_id,'30000000-0000-4000-8000-000000000012',
       'kerdo-refund-before-paid-order',115000,
       'https://app.sandbox.midtrans.com/snap/v1/transactions/refund-before-paid','pending'
from kerdo_refund_test_context;

select ok(
  public.kerdo_record_midtrans_refund_review(
    'kerdo-refund-before-paid-order',pg_catalog.repeat('d',64),'refund',
    'midtrans-refund-before-paid-tx','115000.00',null
  ),
  'refund notification can arrive before the capture notification'
);
select is(
  (select status from public.kerdo_payment_intents
   where provider_order_id='kerdo-refund-before-paid-order'),
  'refund_pending',
  'out-of-order refund notification places the intent into review hold'
);
select ok(
  public.kerdo_apply_midtrans_notification(
    'kerdo-refund-before-paid-order',pg_catalog.repeat('e',64),'paid','midtrans-refund-before-paid-tx'
  ),
  'late capture notification is acknowledged after refund review'
);
select is(
  (select status from public.kerdo_payment_intents
   where provider_order_id='kerdo-refund-before-paid-order'),
  'refund_pending',
  'late capture notification cannot clear refund review hold'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000012',true);
select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
select throws_ok(
  $$ select public.kerdo_record_midtrans_refund_review(
       'kerdo-refund-review-order',pg_catalog.repeat('d',64),'refund',
       null,'115000.00',null
     ) $$,
  '42501',null,
  'authenticated customer cannot write refund review events'
);

reset role;
select * from finish();
rollback;
