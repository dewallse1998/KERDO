begin;
select plan(34);

select has_table('public','kerdo_ledger_accounts','ledger chart of accounts exists');
select has_table('public','kerdo_journal_entries','immutable journal headers exist');
select has_table('public','kerdo_journal_lines','journal debit and credit lines exist');
select has_view('public','kerdo_provider_ledger_totals','provider earnings read model exists');
select has_function('kerdo_private','post_ledger_journal',array['text','text','uuid','uuid','jsonb'],'trusted journal writer exists');

insert into auth.users (id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
values
 ('81000000-0000-4000-8000-000000000001','authenticated','authenticated','ledger-provider-a@example.invalid','',pg_catalog.now(),'{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now()),
 ('81000000-0000-4000-8000-000000000002','authenticated','authenticated','ledger-provider-b@example.invalid','',pg_catalog.now(),'{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now()),
 ('81000000-0000-4000-8000-000000000003','authenticated','authenticated','ledger-customer@example.invalid','',pg_catalog.now(),'{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now());

insert into kerdo_private.user_roles(user_id,role,granted_by) values
 ('81000000-0000-4000-8000-000000000001','provider','81000000-0000-4000-8000-000000000001'),
 ('81000000-0000-4000-8000-000000000002','provider','81000000-0000-4000-8000-000000000001');
insert into public.kerdo_provider_accounts(user_id,approved_by) values
 ('81000000-0000-4000-8000-000000000001','81000000-0000-4000-8000-000000000001'),
 ('81000000-0000-4000-8000-000000000002','81000000-0000-4000-8000-000000000001');

set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','81000000-0000-4000-8000-000000000001',true);
select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
with inserted as (
  insert into public.kerdo_service_listings(provider_user_id,title,description,base_price_idr)
  values ('81000000-0000-4000-8000-000000000001','Ledger Test Service','Synthetic listing for double entry ledger tests',75000)
  returning service_id
)
select pg_catalog.set_config('test.ledger_service_id',service_id::text,true) from inserted;

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','81000000-0000-4000-8000-000000000003',true);
select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
select pg_catalog.set_config(
  'test.ledger_booking_id',
  public.kerdo_create_booking('82000000-0000-4000-8000-000000000001',
    pg_catalog.current_setting('test.ledger_service_id')::uuid,
    pg_catalog.now() + interval '2 days',
    'Ledger Test Address, Denpasar','Synthetic ledger test booking')::text,
  true
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','81000000-0000-4000-8000-000000000001',true);
select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
select lives_ok(
  $$ select public.kerdo_transition_booking(pg_catalog.current_setting('test.ledger_booking_id')::uuid,'accepted','Accepted for ledger test') $$,
  'assigned provider can accept the test booking'
);

reset role;
set local role service_role;
select pg_catalog.set_config('request.jwt.claim.role','service_role',true);
with inserted as (
  insert into public.kerdo_payment_intents(booking_id,customer_user_id,provider_order_id,amount_idr,checkout_url,status)
  values (
    pg_catalog.current_setting('test.ledger_booking_id')::uuid,
    '81000000-0000-4000-8000-000000000003',
    'kerdo-ledger-order-001',86250,
    'https://app.sandbox.midtrans.com/snap/v1/transactions/ledger-test','pending'
  )
  returning payment_intent_id
)
select pg_catalog.set_config('test.ledger_payment_intent_id',payment_intent_id::text,true) from inserted;

select is(public.kerdo_apply_midtrans_notification(
  'kerdo-ledger-order-001','ledger-event-fingerprint-001','paid','midtrans-ledger-tx-001'
),true,'trusted payment settlement posts a ledger journal');
select is(public.kerdo_apply_midtrans_notification(
  'kerdo-ledger-order-001','ledger-event-fingerprint-001','failed','midtrans-ledger-tx-001'
),false,'duplicate webhook fingerprint cannot repost or downgrade payment');
select is((select count(*)::integer from public.kerdo_journal_entries),1,'one paid event creates one journal header');
select is((
  select count(*)::integer from public.kerdo_journal_lines line
  join public.kerdo_journal_entries entry on entry.journal_entry_id=line.journal_entry_id
  where entry.source_event_key='midtrans-capture:'||pg_catalog.current_setting('test.ledger_payment_intent_id')
),3,'capture creates processor, provider and fee lines');
select is((
  select sum(line.debit_idr)::bigint from public.kerdo_journal_lines line
  join public.kerdo_journal_entries entry on entry.journal_entry_id=line.journal_entry_id
),86250::bigint,'capture debit equals customer payment');
select is((
  select sum(line.credit_idr)::bigint from public.kerdo_journal_lines line
  join public.kerdo_journal_entries entry on entry.journal_entry_id=line.journal_entry_id
),86250::bigint,'capture credit equals customer payment');
select is((
  select sum(line.credit_idr-line.debit_idr)::bigint from public.kerdo_journal_lines line
  join public.kerdo_ledger_accounts account on account.account_id=line.account_id
  where account.account_code='provider_earnings_pending'
    and account.owner_user_id='81000000-0000-4000-8000-000000000001'
),75000::bigint,'provider pending earnings equal the provider price');
select is((
  select sum(line.credit_idr-line.debit_idr)::bigint from public.kerdo_journal_lines line
  join public.kerdo_ledger_accounts account on account.account_id=line.account_id
  where account.account_code='platform_fee_revenue'
),11250::bigint,'platform fee is separately recorded at 15 percent');
select throws_ok(
  $$ insert into public.kerdo_journal_entries(source_event_key,event_type,booking_id,payload_fingerprint)
     values ('forged-service-entry','payment_captured',
       pg_catalog.current_setting('test.ledger_booking_id')::uuid,
       pg_catalog.decode(pg_catalog.repeat('00',32),'hex')) $$,
  '42501',null,'service role cannot bypass the trusted journal writer'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','81000000-0000-4000-8000-000000000001',true);
select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
select lives_ok(
  $$ select public.kerdo_transition_booking(pg_catalog.current_setting('test.ledger_booking_id')::uuid,'in_progress','Started for ledger test') $$,
  'assigned provider can start the paid booking'
);
select lives_ok(
  $$ select public.kerdo_transition_booking(pg_catalog.current_setting('test.ledger_booking_id')::uuid,'completed','Completed for ledger test') $$,
  'completed booking moves provider earnings from pending to earned'
);

reset role;
set local role service_role;
select pg_catalog.set_config('request.jwt.claim.role','service_role',true);
select is((select count(*)::integer from public.kerdo_journal_entries),2,'completion adds one separate earnings journal');
select is((
  select count(*)::integer from public.kerdo_journal_lines line
  join public.kerdo_journal_entries entry on entry.journal_entry_id=line.journal_entry_id
  where entry.source_event_key='booking-earned:'||pg_catalog.current_setting('test.ledger_booking_id')
),2,'earnings release has a debit and credit line');
select is((
  select coalesce(sum(line.credit_idr-line.debit_idr),0)::bigint from public.kerdo_journal_lines line
  join public.kerdo_ledger_accounts account on account.account_id=line.account_id
  where account.account_code='provider_earnings_pending'
    and account.owner_user_id='81000000-0000-4000-8000-000000000001'
),0::bigint,'pending earnings return to zero after completion');
select is((
  select coalesce(sum(line.credit_idr-line.debit_idr),0)::bigint from public.kerdo_journal_lines line
  join public.kerdo_ledger_accounts account on account.account_id=line.account_id
  where account.account_code='provider_earnings_earned'
    and account.owner_user_id='81000000-0000-4000-8000-000000000001'
),75000::bigint,'provider earned payable is credited exactly once');
select is((
  select count(*)::integer from (
    select entry.journal_entry_id from public.kerdo_journal_entries entry
    join public.kerdo_journal_lines line on line.journal_entry_id=entry.journal_entry_id
    group by entry.journal_entry_id
    having sum(line.debit_idr)<>sum(line.credit_idr)
  ) unbalanced
),0,'every journal is balanced');

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','81000000-0000-4000-8000-000000000001',true);
select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
select is((select count(*)::integer from public.kerdo_journal_entries),2,'provider can read their own financial journals');
select is((select count(*)::integer from public.kerdo_journal_lines),5,'provider can read their own journal lines');
select is((select pending_idr from public.kerdo_provider_ledger_totals where provider_user_id='81000000-0000-4000-8000-000000000001'),
  0::bigint,'provider summary reports no pending earnings after completion');
select is((select earned_idr from public.kerdo_provider_ledger_totals where provider_user_id='81000000-0000-4000-8000-000000000001'),
  75000::bigint,'provider summary reports earned payable');
select throws_ok(
  $$ insert into public.kerdo_journal_lines(journal_entry_id,line_number,account_id,debit_idr,credit_idr)
     values (pg_catalog.gen_random_uuid(),99,pg_catalog.gen_random_uuid(),1,0) $$,
  '42501',null,'provider cannot insert journal lines'
);
select throws_ok(
  $$ update public.kerdo_journal_entries set event_type='payment_captured'
     where booking_id=pg_catalog.current_setting('test.ledger_booking_id')::uuid $$,
  '42501',null,'provider cannot edit posted journal headers'
);
select throws_ok($$ delete from public.kerdo_journal_lines $$,
  '42501',null,'provider cannot delete posted journal lines');
select throws_ok(
  $$ select kerdo_private.post_ledger_journal('forged-provider-entry','payment_captured',
       pg_catalog.current_setting('test.ledger_booking_id')::uuid,
       pg_catalog.current_setting('test.ledger_payment_intent_id')::uuid,'[]'::jsonb) $$,
  '42501',null,'provider cannot execute the private journal writer'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','81000000-0000-4000-8000-000000000002',true);
select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
select is((select count(*)::integer from public.kerdo_journal_entries),0,'provider B cannot read provider A journals');
select is(coalesce((select earned_idr from public.kerdo_provider_ledger_totals
  where provider_user_id='81000000-0000-4000-8000-000000000001'),0::bigint),
  0::bigint,'provider B cannot read provider A earnings summary');

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','81000000-0000-4000-8000-000000000003',true);
select pg_catalog.set_config('request.jwt.claim.role','authenticated',true);
select is((select count(*)::integer from public.kerdo_journal_entries),0,'customer cannot read provider financial journals');
select is(coalesce((select earned_idr from public.kerdo_provider_ledger_totals
  where provider_user_id='81000000-0000-4000-8000-000000000001'),0::bigint),
  0::bigint,'customer cannot read provider earnings summary');

reset role;
select * from finish();
rollback;
