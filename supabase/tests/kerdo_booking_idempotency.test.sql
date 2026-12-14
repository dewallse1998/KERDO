begin;

select plan(26);

select has_table('public', 'kerdo_service_listings', 'service listing table is installed');
select has_table('public', 'kerdo_bookings', 'booking table is installed');
select has_table('kerdo_private', 'booking_requests', 'private booking request table is installed');

insert into auth.users (
    id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
 ('20000000-0000-4000-8000-000000000001','authenticated','authenticated','customer-a@example.invalid','',pg_catalog.now(),'{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now()),
 ('20000000-0000-4000-8000-000000000002','authenticated','authenticated','customer-b@example.invalid','',pg_catalog.now(),'{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now()),
 ('20000000-0000-4000-8000-000000000003','authenticated','authenticated','provider-a@example.invalid','',pg_catalog.now(),'{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now()),
 ('20000000-0000-4000-8000-000000000004','authenticated','authenticated','provider-b@example.invalid','',pg_catalog.now(),'{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now()),
 ('20000000-0000-4000-8000-000000000005','authenticated','authenticated','unverified-provider@example.invalid','',pg_catalog.now(),'{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now());

insert into kerdo_private.user_roles (user_id, role, granted_by)
values
 ('20000000-0000-4000-8000-000000000003','provider','20000000-0000-4000-8000-000000000003'),
 ('20000000-0000-4000-8000-000000000004','provider','20000000-0000-4000-8000-000000000003');
insert into public.kerdo_provider_accounts (user_id, approved_by)
values
 ('20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000003'),
 ('20000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000003');

set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);

with inserted as (
 insert into public.kerdo_service_listings(provider_user_id,title,description,base_price_idr)
 values ('20000000-0000-4000-8000-000000000003','Home Cleaning','Standard home cleaning service',75000)
 returning service_id
)
select pg_catalog.set_config('test.service_main',service_id::text,true) from inserted;

with inserted as (
 insert into public.kerdo_service_listings(provider_user_id,title,description,base_price_idr)
 values ('20000000-0000-4000-8000-000000000003','Quick Repair','Small household repair visit',333)
 returning service_id
)
select pg_catalog.set_config('test.service_half',service_id::text,true) from inserted;

with inserted as (
 insert into public.kerdo_service_listings(provider_user_id,title,description,base_price_idr)
 values ('20000000-0000-4000-8000-000000000003','Inactive Listing','A listing that will be deactivated',5000)
 returning service_id
)
select pg_catalog.set_config('test.service_inactive',service_id::text,true) from inserted;

select lives_ok(
 $$ update public.kerdo_service_listings set is_active=false
    where service_id=pg_catalog.current_setting('test.service_inactive')::uuid $$,
 'verified provider can deactivate their own listing'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000004',true);

with inserted as (
 insert into public.kerdo_service_listings(provider_user_id,title,description,base_price_idr)
 values ('20000000-0000-4000-8000-000000000004','Garden Care','Regular garden care and maintenance',90000)
 returning service_id
)
select pg_catalog.set_config('test.service_provider_b',service_id::text,true) from inserted;

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
select pg_catalog.set_config('test.booking_schedule',(pg_catalog.now()+interval '2 days')::text,true);

select is((select count(*)::integer from public.kerdo_service_listings),3,
 'customers see only active public listings');

select pg_catalog.set_config(
 'test.booking_a',
 public.kerdo_create_booking(
  '30000000-0000-4000-8000-000000000001',
  pg_catalog.current_setting('test.service_main')::uuid,
  pg_catalog.current_setting('test.booking_schedule')::timestamptz,
  'Jl. Merdeka No. 1, Denpasar','Call on arrival'
 )::text,true
);
select ok(pg_catalog.current_setting('test.booking_a')<>'','booking RPC returns a booking ID');
select is((select service_price_idr from public.kerdo_bookings where booking_id=pg_catalog.current_setting('test.booking_a')::uuid),75000::bigint,
 'booking snapshots the provider service price');
select is((select platform_fee_idr from public.kerdo_bookings where booking_id=pg_catalog.current_setting('test.booking_a')::uuid),11250::bigint,
 '15 percent commission is added on top of Rp75,000');
select is((select customer_total_idr from public.kerdo_bookings where booking_id=pg_catalog.current_setting('test.booking_a')::uuid),86250::bigint,
 'customer total reconciles to Rp86,250');

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
select lives_ok(
 $$ update public.kerdo_service_listings set base_price_idr=90000
    where service_id=pg_catalog.current_setting('test.service_main')::uuid $$,
 'provider can update their own listing price'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
select is(
 public.kerdo_create_booking(
  '30000000-0000-4000-8000-000000000001',
  pg_catalog.current_setting('test.service_main')::uuid,
  pg_catalog.current_setting('test.booking_schedule')::timestamptz,
  'Jl. Merdeka No. 1, Denpasar','Call on arrival'
 )::text,
 pg_catalog.current_setting('test.booking_a'),
 'retry with the same key and payload returns the original booking'
);
select is((select service_price_idr from public.kerdo_bookings where booking_id=pg_catalog.current_setting('test.booking_a')::uuid),75000::bigint,
 'retry keeps the original price snapshot after listing price changes');
select throws_ok(
 $$ select public.kerdo_create_booking(
  '30000000-0000-4000-8000-000000000001',
  pg_catalog.current_setting('test.service_main')::uuid,
  (pg_catalog.current_setting('test.booking_schedule')::timestamptz+interval '1 hour'),
  'Jl. Merdeka No. 1, Denpasar','Call on arrival'
 ) $$,
 '22023',null,'reusing a key with a changed payload is rejected'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',true);
select pg_catalog.set_config(
 'test.booking_b',
 public.kerdo_create_booking(
  '30000000-0000-4000-8000-000000000001',
  pg_catalog.current_setting('test.service_main')::uuid,
  pg_catalog.current_setting('test.booking_schedule')::timestamptz,
  'Jl. Merdeka No. 1, Denpasar','Call on arrival'
 )::text,true
);
select is(pg_catalog.current_setting('test.booking_b')=pg_catalog.current_setting('test.booking_a'),false,
 'idempotency keys are scoped to the authenticated customer');
select is((select count(*)::integer from public.kerdo_bookings),1,
 'customer sees only their own booking');
select is((select count(*)::integer from public.kerdo_bookings where booking_id=pg_catalog.current_setting('test.booking_a')::uuid),0,
 'customer B cannot read customer A booking');

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
select is((select count(*)::integer from public.kerdo_bookings where booking_id=pg_catalog.current_setting('test.booking_a')::uuid),1,
 'assigned provider can read the booking');

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000004',true);
select is((select count(*)::integer from public.kerdo_bookings where booking_id=pg_catalog.current_setting('test.booking_a')::uuid),0,
 'unassigned provider cannot read another provider booking');

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
select throws_ok(
 $$ insert into public.kerdo_bookings(customer_user_id)
    values ('20000000-0000-4000-8000-000000000001') $$,
 '42501',null,'customer cannot insert a booking outside the trusted RPC');
select throws_ok(
 $$ select count(*) from kerdo_private.booking_requests $$,
 '42501',null,'customer cannot directly read private idempotency records');

select pg_catalog.set_config(
 'test.booking_half',
 public.kerdo_create_booking(
  '30000000-0000-4000-8000-000000000002',
  pg_catalog.current_setting('test.service_half')::uuid,
  pg_catalog.current_setting('test.booking_schedule')::timestamptz,
  'Jl. Merdeka No. 1, Denpasar',null
 )::text,true
);
select is((select platform_fee_idr from public.kerdo_bookings where booking_id=pg_catalog.current_setting('test.booking_half')::uuid),50::bigint,
 'commission uses nearest-rupiah half-up rounding for Rp333');
select is((select customer_total_idr from public.kerdo_bookings where booking_id=pg_catalog.current_setting('test.booking_half')::uuid),383::bigint,
 'rounded commission produces the correct customer total');

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
select throws_ok(
 $$ select public.kerdo_create_booking(
  '30000000-0000-4000-8000-000000000003',
  pg_catalog.current_setting('test.service_main')::uuid,
  pg_catalog.current_setting('test.booking_schedule')::timestamptz,
  'Jl. Merdeka No. 1, Denpasar',null
 ) $$,
 '22023',null,'provider cannot book their own service');

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
select throws_ok(
 $$ select public.kerdo_create_booking(
  '30000000-0000-4000-8000-000000000004',
  pg_catalog.current_setting('test.service_inactive')::uuid,
  pg_catalog.current_setting('test.booking_schedule')::timestamptz,
  'Jl. Merdeka No. 1, Denpasar',null
 ) $$,
 'P0002',null,'inactive service listing cannot be booked');

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000005',true);
select throws_ok(
 $$ insert into public.kerdo_service_listings(provider_user_id,title,description,base_price_idr)
    values ('20000000-0000-4000-8000-000000000005','Unverified Listing',
            'This user has not passed provider verification',10000) $$,
 '42501',null,'unverified user cannot publish a provider listing');
select throws_ok(
 $$ select public.kerdo_create_booking(
  '30000000-0000-4000-8000-000000000005',
  pg_catalog.current_setting('test.service_main')::uuid,
  (pg_catalog.now()-interval '1 hour'),
  'Jl. Merdeka No. 1, Denpasar',null
 ) $$,
 '22023',null,'past schedule is rejected for a new booking');

reset role;
select * from finish();
rollback;
