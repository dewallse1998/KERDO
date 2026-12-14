-- Kerdo identity and provider-verification foundation.
-- Namespaced public tables avoid assuming the unavailable Windows source schema.

begin;

create schema if not exists kerdo_private;
revoke all on schema kerdo_private from public, anon, authenticated;
grant usage on schema kerdo_private to authenticated;

create table kerdo_private.user_roles (
    user_id uuid not null references auth.users(id) on delete cascade,
    role text not null check (role in ('admin', 'provider')),
    granted_at timestamptz not null default pg_catalog.now(),
    granted_by uuid references auth.users(id) on delete set null,
    primary key (user_id, role)
);

alter table kerdo_private.user_roles enable row level security;
revoke all on kerdo_private.user_roles from public, anon, authenticated;

create or replace function kerdo_private.current_user_has_role(p_role text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
    select exists (
        select 1
        from kerdo_private.user_roles as roles
        where roles.user_id = (select auth.uid())
          and roles.role = p_role
    );
$function$;

revoke all on function kerdo_private.current_user_has_role(text)
    from public, anon, authenticated;
grant execute on function kerdo_private.current_user_has_role(text)
    to authenticated;

create table public.kerdo_profiles (
    user_id uuid primary key references auth.users(id) on delete cascade,
    display_name text
        check (display_name is null or pg_catalog.char_length(display_name) <= 80),
    created_at timestamptz not null default pg_catalog.now()
);

alter table public.kerdo_profiles enable row level security;
revoke all on public.kerdo_profiles from public, anon, authenticated;
grant select, update (display_name)
    on public.kerdo_profiles to authenticated;

create policy "kerdo_profiles_select_own_or_admin"
    on public.kerdo_profiles
    for select
    to authenticated
    using (
        user_id = (select auth.uid())
        or (select kerdo_private.current_user_has_role('admin'))
    );

create policy "kerdo_profiles_update_own"
    on public.kerdo_profiles
    for update
    to authenticated
    using (user_id = (select auth.uid()))
    with check (user_id = (select auth.uid()));

create or replace function public.kerdo_handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
    insert into public.kerdo_profiles (user_id)
    values (new.id)
    on conflict (user_id) do nothing;
    return new;
end;
$function$;

revoke all on function public.kerdo_handle_new_auth_user()
    from public, anon, authenticated;

create trigger kerdo_on_auth_user_created
    after insert on auth.users
    for each row
    execute function public.kerdo_handle_new_auth_user();

create table public.kerdo_provider_applications (
    application_id uuid primary key default pg_catalog.gen_random_uuid(),
    user_id uuid not null references auth.users(id) on delete cascade,
    business_name text not null
        check (pg_catalog.char_length(pg_catalog.btrim(business_name)) between 2 and 120),
    service_description text not null
        check (pg_catalog.char_length(pg_catalog.btrim(service_description)) between 10 and 2000),
    status text not null default 'pending'
        check (status in ('pending', 'approved', 'rejected')),
    submitted_at timestamptz not null default pg_catalog.now(),
    reviewed_at timestamptz,
    reviewed_by uuid references auth.users(id) on delete set null,
    decision_note text
        check (decision_note is null or pg_catalog.char_length(decision_note) <= 500),
    constraint kerdo_provider_application_review_state_check
        check (
            (status = 'pending' and reviewed_at is null and reviewed_by is null)
            or
            (status in ('approved', 'rejected') and reviewed_at is not null and reviewed_by is not null)
        )
);

create unique index kerdo_one_pending_provider_application_per_user
    on public.kerdo_provider_applications (user_id)
    where status = 'pending';

create index kerdo_provider_applications_user_submitted_idx
    on public.kerdo_provider_applications (user_id, submitted_at desc);

alter table public.kerdo_provider_applications enable row level security;
revoke all on public.kerdo_provider_applications from public, anon, authenticated;
grant select on public.kerdo_provider_applications to authenticated;
grant insert (user_id, business_name, service_description)
    on public.kerdo_provider_applications to authenticated;

create policy "kerdo_provider_applications_select_own_or_admin"
    on public.kerdo_provider_applications
    for select
    to authenticated
    using (
        user_id = (select auth.uid())
        or (select kerdo_private.current_user_has_role('admin'))
    );

create policy "kerdo_provider_applications_insert_pending_self"
    on public.kerdo_provider_applications
    for insert
    to authenticated
    with check (
        user_id = (select auth.uid())
        and status = 'pending'
        and reviewed_at is null
        and reviewed_by is null
    );

create table public.kerdo_provider_accounts (
    user_id uuid primary key references auth.users(id) on delete cascade,
    approved_at timestamptz not null default pg_catalog.now(),
    approved_by uuid not null references auth.users(id) on delete restrict
);

alter table public.kerdo_provider_accounts enable row level security;
revoke all on public.kerdo_provider_accounts from public, anon, authenticated;
grant select on public.kerdo_provider_accounts to authenticated;

create policy "kerdo_provider_accounts_select_own_or_admin"
    on public.kerdo_provider_accounts
    for select
    to authenticated
    using (
        user_id = (select auth.uid())
        or (select kerdo_private.current_user_has_role('admin'))
    );

create or replace function public.kerdo_review_provider_application(
    p_application_id uuid,
    p_approved boolean,
    p_decision_note text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
    v_admin_id uuid := (select auth.uid());
    v_user_id uuid;
    v_status text;
begin
    if v_admin_id is null or not exists (
        select 1
        from kerdo_private.user_roles as roles
        where roles.user_id = v_admin_id
          and roles.role = 'admin'
    ) then
        raise exception 'administrator authority required' using errcode = '42501';
    end if;

    if p_approved is null then
        raise exception 'approval decision is required' using errcode = '22023';
    end if;

    if p_decision_note is not null and pg_catalog.char_length(p_decision_note) > 500 then
        raise exception 'decision note is too long' using errcode = '22023';
    end if;

    select application.user_id, application.status
      into v_user_id, v_status
      from public.kerdo_provider_applications as application
     where application.application_id = p_application_id
     for update;

    if not found then
        raise exception 'provider application not found' using errcode = 'P0002';
    end if;

    if v_status <> 'pending' then
        raise exception 'provider application has already been reviewed' using errcode = '55000';
    end if;

    update public.kerdo_provider_applications
       set status = case when p_approved then 'approved' else 'rejected' end,
           reviewed_at = pg_catalog.now(),
           reviewed_by = v_admin_id,
           decision_note = p_decision_note
     where application_id = p_application_id;

    if p_approved then
        insert into kerdo_private.user_roles (user_id, role, granted_by)
        values (v_user_id, 'provider', v_admin_id)
        on conflict (user_id, role) do nothing;

        insert into public.kerdo_provider_accounts (user_id, approved_by)
        values (v_user_id, v_admin_id)
        on conflict (user_id)
        do update set
            approved_at = pg_catalog.now(),
            approved_by = excluded.approved_by;
    end if;
end;
$function$;

revoke all on function public.kerdo_review_provider_application(uuid, boolean, text)
    from public, anon, authenticated;
grant execute on function public.kerdo_review_provider_application(uuid, boolean, text)
    to authenticated;

commit;
