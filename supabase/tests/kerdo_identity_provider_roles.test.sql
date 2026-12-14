begin;

select plan(21);

select has_table('public', 'kerdo_profiles', 'profile table is installed');
select has_table('public', 'kerdo_provider_applications', 'provider application table is installed');
select has_table('public', 'kerdo_provider_accounts', 'verified provider account table is installed');

-- Seed synthetic identities. Customer 1 attempts an untrusted admin metadata claim.
insert into auth.users (
    id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
    (
        '10000000-0000-4000-8000-000000000001',
        'authenticated', 'authenticated', 'customer-one@example.invalid', '',
        pg_catalog.now(), '{"provider":"email"}'::jsonb,
        '{"role":"admin"}'::jsonb, pg_catalog.now(), pg_catalog.now()
    ),
    (
        '10000000-0000-4000-8000-000000000002',
        'authenticated', 'authenticated', 'customer-two@example.invalid', '',
        pg_catalog.now(), '{"provider":"email"}'::jsonb,
        '{}'::jsonb, pg_catalog.now(), pg_catalog.now()
    ),
    (
        '10000000-0000-4000-8000-000000000003',
        'authenticated', 'authenticated', 'kerdo-admin@example.invalid', '',
        pg_catalog.now(), '{"provider":"email"}'::jsonb,
        '{}'::jsonb, pg_catalog.now(), pg_catalog.now()
    );

-- This is trusted test-fixture provisioning, not a client-facing bootstrap flow.
insert into kerdo_private.user_roles (user_id, role, granted_by)
values (
    '10000000-0000-4000-8000-000000000003',
    'admin',
    '10000000-0000-4000-8000-000000000003'
);

select is(
    (select count(*)::integer from public.kerdo_profiles),
    3,
    'Auth trigger creates one profile for each newly inserted user'
);

set local role authenticated;
select pg_catalog.set_config(
    'request.jwt.claim.sub',
    '10000000-0000-4000-8000-000000000001',
    true
);

select is(
    (select count(*)::integer from public.kerdo_profiles),
    1,
    'customer sees only their own profile'
);

select ok(
    not kerdo_private.current_user_has_role('admin'),
    'untrusted user metadata cannot grant administrator access'
);

select lives_ok(
    $$ update public.kerdo_profiles
       set display_name = 'Customer One'
       where user_id = '10000000-0000-4000-8000-000000000001' $$,
    'customer can update their own display name'
);

select is(
    (select display_name from public.kerdo_profiles
     where user_id = '10000000-0000-4000-8000-000000000001'),
    'Customer One',
    'profile update is persisted'
);

select lives_ok(
    $$ insert into public.kerdo_provider_applications
       (user_id, business_name, service_description)
       values (
         '10000000-0000-4000-8000-000000000001',
         'Kerdo Studio',
         'Home cleaning and basic maintenance services'
       ) $$,
    'customer can submit a provider application'
);

select is(
    (select status from public.kerdo_provider_applications
     where user_id = '10000000-0000-4000-8000-000000000001'),
    'pending',
    'new provider application always starts pending'
);

select is(
    (select count(*)::integer from public.kerdo_provider_applications
     where user_id = '10000000-0000-4000-8000-000000000002'),
    0,
    'customer cannot read another user application'
);

select throws_ok(
    $$ update public.kerdo_provider_applications
       set status = 'approved'
       where user_id = '10000000-0000-4000-8000-000000000001' $$,
    '42501', null,
    'applicant cannot directly approve their own application'
);

select throws_ok(
    $$ insert into kerdo_private.user_roles (user_id, role)
       values (
         '10000000-0000-4000-8000-000000000001',
         'provider'
       ) $$,
    '42501', null,
    'authenticated user cannot grant themselves a provider role'
);

select throws_ok(
    $$ select public.kerdo_review_provider_application(
         (select application_id
          from public.kerdo_provider_applications
          where user_id = '10000000-0000-4000-8000-000000000001'),
         true,
         null
       ) $$,
    '42501', null,
    'non-admin cannot approve a provider application'
);

select throws_ok(
    $$ insert into public.kerdo_provider_applications
       (user_id, business_name, service_description)
       values (
         '10000000-0000-4000-8000-000000000001',
         'Second Application',
         'Another application while the first one is pending'
       ) $$,
    '23505', null,
    'one pending provider application per user is enforced'
);

reset role;
set local role authenticated;
select pg_catalog.set_config(
    'request.jwt.claim.sub',
    '10000000-0000-4000-8000-000000000003',
    true
);

select is(
    (select count(*)::integer from public.kerdo_provider_applications),
    1,
    'administrator can review submitted applications'
);

select lives_ok(
    $$ select public.kerdo_review_provider_application(
         (select application_id
          from public.kerdo_provider_applications
          where user_id = '10000000-0000-4000-8000-000000000001'),
         true,
         'Identity and business details reviewed'
       ) $$,
    'trusted administrator can approve a provider application'
);

reset role;
set local role authenticated;
select pg_catalog.set_config(
    'request.jwt.claim.sub',
    '10000000-0000-4000-8000-000000000001',
    true
);

select ok(
    kerdo_private.current_user_has_role('provider'),
    'approved applicant receives the provider role'
);

select is(
    (select count(*)::integer from public.kerdo_provider_accounts),
    1,
    'verified provider can read their own provider account'
);

select is(
    (select status from public.kerdo_provider_applications
     where user_id = '10000000-0000-4000-8000-000000000001'),
    'approved',
    'application status reflects the trusted approval'
);

select is(
    (select count(*)::integer from public.kerdo_provider_accounts
     where user_id = '10000000-0000-4000-8000-000000000002'),
    0,
    'provider cannot read another user provider account'
);

reset role;
select * from finish();
rollback;
