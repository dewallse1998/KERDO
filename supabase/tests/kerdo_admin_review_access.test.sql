begin;

select plan(9);

select has_function('public', 'kerdo_is_admin', array[]::text[],
    'mobile admin capability check is installed');

insert into auth.users (
    id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
 ('61000000-0000-4000-8000-000000000001','authenticated','authenticated','admin-ui-user@example.invalid','',pg_catalog.now(),'{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now()),
 ('61000000-0000-4000-8000-000000000002','authenticated','authenticated','provider-ui-user@example.invalid','',pg_catalog.now(),'{"provider":"email"}'::jsonb,'{}'::jsonb,pg_catalog.now(),pg_catalog.now());

insert into kerdo_private.user_roles(user_id, role, granted_by)
values ('61000000-0000-4000-8000-000000000001','admin','61000000-0000-4000-8000-000000000001');

insert into public.kerdo_provider_applications(user_id, business_name, service_description)
values
 ('61000000-0000-4000-8000-000000000002','Test Provider','Synthetic provider application for admin review tests'),
 ('61000000-0000-4000-8000-000000000001','Admin Test Provider','Synthetic administrator-owned application for RLS boundary tests');

set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','61000000-0000-4000-8000-000000000002',true);

select ok(not public.kerdo_is_admin(), 'ordinary user is not identified as admin');
select is((select count(*)::integer from public.kerdo_provider_applications), 1,
    'ordinary user can read only their own application');
select throws_ok(
    $$ select public.kerdo_review_provider_application(
        (select application_id from public.kerdo_provider_applications where user_id = '61000000-0000-4000-8000-000000000002'), true, null
    ) $$,
    '42501', null, 'ordinary user cannot approve provider applications'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','61000000-0000-4000-8000-000000000001',true);

select ok(public.kerdo_is_admin(), 'trusted admin role is visible to the admin UI');
select is((select count(*)::integer from public.kerdo_provider_applications), 2,
    'admin can list all provider applications awaiting review');
select lives_ok(
    $$ select public.kerdo_review_provider_application(
        (select application_id from public.kerdo_provider_applications where user_id = '61000000-0000-4000-8000-000000000002'),
        true, 'Verified by admin test'
    ) $$,
    'admin UI review RPC approves application'
);

reset role;
set local role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','61000000-0000-4000-8000-000000000002',true);
select ok(kerdo_private.current_user_has_role('provider'),
    'approved applicant receives provider role through trusted review');
select is((select count(*)::integer from public.kerdo_provider_accounts
    where user_id = '61000000-0000-4000-8000-000000000002'), 1,
    'approval creates verified provider account');

reset role;
select * from finish();
rollback;
