begin;
select plan(17);

select has_table('public','kerdo_conversations','booking conversation table exists');
select has_table('public','kerdo_messages','message table exists');
select has_column('public','kerdo_messages','body','message body is stored');
select ok(exists (select 1 from pg_catalog.pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='kerdo_messages'), 'messages are enabled for Supabase Realtime');

insert into auth.users (
  id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at
)
values
 ('71000000-0000-4000-8000-000000000001','authenticated','authenticated','chat-customer@example.invalid','',pg_catalog.now(),'{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now()),
 ('71000000-0000-4000-8000-000000000002','authenticated','authenticated','chat-provider@example.invalid','',pg_catalog.now(),'{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now()),
 ('71000000-0000-4000-8000-000000000003','authenticated','authenticated','chat-outsider@example.invalid','',pg_catalog.now(),'{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now());

insert into kerdo_private.user_roles(user_id,role,granted_by)
values ('71000000-0000-4000-8000-000000000002','provider','71000000-0000-4000-8000-000000000002');
insert into public.kerdo_provider_accounts(user_id,approved_by)
values ('71000000-0000-4000-8000-000000000002','71000000-0000-4000-8000-000000000002');

set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','71000000-0000-4000-8000-000000000002',true);
with listing as (
  insert into public.kerdo_service_listings(provider_user_id,title,description,base_price_idr)
  values ('71000000-0000-4000-8000-000000000002','Chat test service','Synthetic listing for messaging access tests',50000)
  returning service_id
)
select pg_catalog.set_config('test.chat_service_id',service_id::text,true) from listing;

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','71000000-0000-4000-8000-000000000001',true);
select pg_catalog.set_config(
  'test.chat_booking_id',
  public.kerdo_create_booking(
    '72000000-0000-4000-8000-000000000001',
    pg_catalog.current_setting('test.chat_service_id')::uuid,
    pg_catalog.now() + interval '2 days',
    'Chat test address, Denpasar',
    null
  )::text,
  true
);
reset role;
select pg_catalog.set_config(
  'test.chat_conversation_id',
  (select conversation_id::text from public.kerdo_conversations
   where booking_id=pg_catalog.current_setting('test.chat_booking_id')::uuid),
  true
);
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','71000000-0000-4000-8000-000000000001',true);

select is((select count(*)::integer from public.kerdo_conversations),0,
  'customer cannot open chat before provider accepts booking');

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','71000000-0000-4000-8000-000000000002',true);
select lives_ok(
  $$ select public.kerdo_transition_booking(
       pg_catalog.current_setting('test.chat_booking_id')::uuid,'accepted','Accept for chat test'
     ) $$,
  'assigned provider can accept booking before chat begins'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','71000000-0000-4000-8000-000000000001',true);
select is((select count(*)::integer from public.kerdo_conversations),1,
  'customer can read conversation after provider acceptance');
select lives_ok(
  $$ insert into public.kerdo_messages(conversation_id,sender_user_id,body)
     values (
       pg_catalog.current_setting('test.chat_conversation_id')::uuid,
       '71000000-0000-4000-8000-000000000001',
       'Hello, I would like to confirm the service details.'
     ) $$,
  'customer participant can send a message');
select is((select count(*)::integer from public.kerdo_messages),1,
  'customer can read their sent message');
select throws_ok(
  $$ insert into public.kerdo_messages(conversation_id,sender_user_id,body)
     values (
       pg_catalog.current_setting('test.chat_conversation_id')::uuid,
       '71000000-0000-4000-8000-000000000002',
       'Spoofed sender message'
     ) $$,
  '42501',null,'customer cannot spoof the provider sender identity');
select throws_ok(
  $$ update public.kerdo_messages set body='edited' $$,
  '42501',null,'messages are immutable after sending');

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','71000000-0000-4000-8000-000000000002',true);
select is((select count(*)::integer from public.kerdo_messages),1,
  'assigned provider can read customer message');
select lives_ok(
  $$ insert into public.kerdo_messages(conversation_id,sender_user_id,body)
     values (
       pg_catalog.current_setting('test.chat_conversation_id')::uuid,
       '71000000-0000-4000-8000-000000000002',
       'Thank you. I have confirmed your request.'
     ) $$,
  'assigned provider can reply in the conversation');
select is((select count(*)::integer from public.kerdo_messages),2,
  'provider reply is visible to the participant');

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','71000000-0000-4000-8000-000000000003',true);
select is((select count(*)::integer from public.kerdo_conversations),0,
  'unrelated user cannot discover the conversation');
select is((select count(*)::integer from public.kerdo_messages),0,
  'unrelated user cannot read private messages');
select throws_ok(
  $$ insert into public.kerdo_messages(conversation_id,sender_user_id,body)
     values (
       pg_catalog.current_setting('test.chat_conversation_id')::uuid,
       '71000000-0000-4000-8000-000000000003',
       'Unauthorized message'
     ) $$,
  '42501',null,'unrelated user cannot send a message');

reset role;
select * from finish();
rollback;
