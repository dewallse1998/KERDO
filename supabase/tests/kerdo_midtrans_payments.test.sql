begin;
select plan(17);

select has_table('public', 'kerdo_payment_intents', 'payment intent table exists');
select has_table('public', 'kerdo_payment_webhook_events', 'webhook inbox table exists');
select has_column('public', 'kerdo_bookings', 'payment_status', 'booking has independent payment state');

insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
 ('20000000-0000-4000-8000-000000000011','authenticated','authenticated','provider-pay@example.invalid','',pg_catalog.now(),'{"provider":"email"}','{}',pg_catalog.now(),pg_catalog.now()),
 ('20000000-0000-4000-8000-000000000012','authenticated','authenticated','customer-pay@example.invalid','',pg_catalog.now(),'{"provider":"email"}','{}',pg_catalog.now(),pg_catalog.now());

insert into kerdo_private.user_roles(user_id,role,granted_by)
values ('20000000-0000-4000-8000-000000000011','provider','20000000-0000-4000-8000-000000000011');
insert into public.kerdo_provider_accounts(user_id,approved_by)
values ('20000000-0000-4000-8000-000000000011','20000000-0000-4000-8000-000000000011');
insert into public.kerdo_service_listings(provider_user_id,title,description,base_price_idr)
values ('20000000-0000-4000-8000-000000000011','Deep cleaning','Residential deep cleaning service',100000);

create temporary table kerdo_payment_test_context(booking_id uuid);
grant select, insert on kerdo_payment_test_context to authenticated, service_role;
create temporary table kerdo_retry_test_context(booking_id uuid);
grant select, insert on kerdo_retry_test_context to authenticated, service_role;

set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000012',true);
select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
insert into kerdo_payment_test_context(booking_id)
select public.kerdo_create_booking(
  '20000000-0000-4000-8000-000000000099',
  (select service_id from public.kerdo_service_listings limit 1),
  pg_catalog.now() + interval '2 days',
  'Jl. Test Payment No. 1, Denpasar',
  null
);
insert into kerdo_retry_test_context(booking_id)
select public.kerdo_create_booking(
  '20000000-0000-4000-8000-000000000098',
  (select service_id from public.kerdo_service_listings limit 1),
  pg_catalog.now() + interval '3 days',
  'Jl. Test Payment No. 2, Denpasar',
  'payment-retry-test'
);

select is((select count(*)::integer from kerdo_payment_test_context),1,'booking RPC creates test booking');
select is((select platform_fee_idr from public.kerdo_bookings where booking_id=(select booking_id from kerdo_payment_test_context)),15000::bigint,'15 percent fee is calculated server side');
select is((select customer_total_idr from public.kerdo_bookings where booking_id=(select booking_id from kerdo_payment_test_context)),115000::bigint,'customer total includes fee');

reset role;
set local role service_role;
select pg_catalog.set_config('request.jwt.claim.role','service_role',true);
insert into public.kerdo_payment_intents(booking_id,customer_user_id,provider_order_id,amount_idr,checkout_url)
select booking_id,'20000000-0000-4000-8000-000000000012','kerdo-test-order-001',115000,'https://app.sandbox.midtrans.com/snap/v1/transactions/test' from kerdo_payment_test_context;
insert into public.kerdo_payment_intents(booking_id,customer_user_id,provider_order_id,amount_idr,checkout_url,status)
select booking_id,'20000000-0000-4000-8000-000000000012','kerdo-retry-order-001',115000,
  'https://app.sandbox.midtrans.com/snap/v1/transactions/expired','expired'
from kerdo_retry_test_context;

insert into public.kerdo_payment_intents(booking_id,customer_user_id,provider_order_id,amount_idr,checkout_url,status)
select booking_id,'20000000-0000-4000-8000-000000000012','kerdo-retry-order-002',115000,
  'https://app.sandbox.midtrans.com/snap/v1/transactions/retry','pending'
from kerdo_retry_test_context;

select is((select count(*)::integer from public.kerdo_payment_intents
  where booking_id = (select booking_id from kerdo_retry_test_context)), 2,
  'a failed or expired checkout can be followed by a fresh payment attempt');
select throws_ok(
  $q$ insert into public.kerdo_payment_intents(booking_id,customer_user_id,provider_order_id,amount_idr,checkout_url)
     select booking_id,'20000000-0000-4000-8000-000000000012','kerdo-retry-order-003',115000,'https://app.sandbox.midtrans.com/snap/v1/transactions/duplicate'
     from kerdo_retry_test_context $q$,
  '23505',null,'only one pending payment attempt is allowed per booking');

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000012',true);
select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
select is((select count(*)::integer from public.kerdo_payment_intents),3,'customer can read all own payment attempts');
select throws_ok(
  $$ update public.kerdo_bookings set payment_status='paid' where booking_id=(select booking_id from kerdo_payment_test_context) $$,
  '42501',null,'customer cannot mark their own booking paid');
select throws_ok(
  $$ insert into public.kerdo_payment_intents(booking_id,customer_user_id,provider_order_id,amount_idr,checkout_url)
     select booking_id,'20000000-0000-4000-8000-000000000012','forged-order',115000,'https://example.invalid' from kerdo_payment_test_context $$,
  '42501',null,'customer cannot create a trusted payment intent');
select throws_ok(
  $$ select public.kerdo_apply_midtrans_notification('kerdo-test-order-001','test-fingerprint','paid',null) $$,
  '42501',null,'customer cannot apply gateway notifications');

reset role;
set local role service_role;
select pg_catalog.set_config('request.jwt.claim.role','service_role',true);
select ok(public.kerdo_apply_midtrans_notification('kerdo-test-order-001','test-fingerprint','paid','midtrans-tx-001'),'service role can apply verified gateway notification');
select is(public.kerdo_apply_midtrans_notification('kerdo-test-order-001','test-fingerprint','failed','midtrans-tx-001'),false,'duplicate webhook fingerprint is ignored');
select is((select status from public.kerdo_payment_intents where provider_order_id='kerdo-test-order-001'),'paid','payment intent becomes paid only after trusted notification');
select is((select payment_status from public.kerdo_bookings where booking_id=(select booking_id from kerdo_payment_test_context)),'paid','booking payment status follows trusted notification');
select is((select count(*)::integer from public.kerdo_payment_webhook_events),1,'webhook event is recorded once');

reset role;
select * from finish();
rollback;
