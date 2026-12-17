-- Isolated Kerdo booking idempotency and immutable commission snapshot.
-- Requires 20261214000100_kerdo_identity_provider_roles.sql first.
begin;

create extension if not exists pgcrypto with schema extensions;

create table public.kerdo_service_listings (
    service_id uuid primary key default pg_catalog.gen_random_uuid(),
    provider_user_id uuid not null references public.kerdo_provider_accounts(user_id) on delete restrict,
    title text not null check (pg_catalog.char_length(pg_catalog.btrim(title)) between 3 and 100),
    description text not null check (pg_catalog.char_length(pg_catalog.btrim(description)) between 10 and 2000),
    base_price_idr bigint not null check (base_price_idr > 0),
    is_active boolean not null default true,
    created_at timestamptz not null default pg_catalog.now(),
    updated_at timestamptz not null default pg_catalog.now()
);
create index kerdo_service_listings_active_created_idx on public.kerdo_service_listings (is_active, created_at desc);
create index kerdo_service_listings_provider_created_idx on public.kerdo_service_listings (provider_user_id, created_at desc);

alter table public.kerdo_service_listings enable row level security;
revoke all on public.kerdo_service_listings from public, anon, authenticated;
grant select on public.kerdo_service_listings to anon, authenticated;
grant insert (provider_user_id, title, description, base_price_idr) on public.kerdo_service_listings to authenticated;
grant update (title, description, base_price_idr, is_active) on public.kerdo_service_listings to authenticated;

create policy "kerdo_service_listings_public_active_or_owner"
on public.kerdo_service_listings for select to anon, authenticated
using (is_active or provider_user_id = (select auth.uid()));

create policy "kerdo_service_listings_insert_verified_provider"
on public.kerdo_service_listings for insert to authenticated
with check (
    provider_user_id = (select auth.uid())
    and (select kerdo_private.current_user_has_role('provider'))
    and exists (select 1 from public.kerdo_provider_accounts as verified
                where verified.user_id = (select auth.uid()))
);

create policy "kerdo_service_listings_update_verified_owner"
on public.kerdo_service_listings for update to authenticated
using (
    provider_user_id = (select auth.uid())
    and (select kerdo_private.current_user_has_role('provider'))
    and exists (select 1 from public.kerdo_provider_accounts as verified
                where verified.user_id = (select auth.uid()))
)
with check (
    provider_user_id = (select auth.uid())
    and (select kerdo_private.current_user_has_role('provider'))
    and exists (select 1 from public.kerdo_provider_accounts as verified
                where verified.user_id = (select auth.uid()))
);

create table public.kerdo_bookings (
    booking_id uuid primary key default pg_catalog.gen_random_uuid(),
    customer_user_id uuid not null references auth.users(id) on delete restrict,
    provider_user_id uuid not null references public.kerdo_provider_accounts(user_id) on delete restrict,
    service_id uuid not null references public.kerdo_service_listings(service_id) on delete restrict,
    scheduled_at timestamptz not null,
    service_address text not null check (pg_catalog.char_length(pg_catalog.btrim(service_address)) between 5 and 500),
    customer_notes text check (customer_notes is null or pg_catalog.char_length(customer_notes) <= 1000),
    status text not null default 'requested' check (status = 'requested'),
    service_price_idr bigint not null check (service_price_idr > 0),
    commission_basis_points smallint not null check (commission_basis_points = 1500),
    platform_fee_idr bigint not null check (platform_fee_idr >= 0),
    customer_total_idr bigint not null check (customer_total_idr > 0),
    currency text not null default 'IDR' check (currency = 'IDR'),
    created_at timestamptz not null default pg_catalog.now(),
    constraint kerdo_booking_schedule_after_creation check (scheduled_at > created_at),
    constraint kerdo_booking_fee_matches_commission check (
        platform_fee_idr::numeric =
        pg_catalog.floor((service_price_idr::numeric * commission_basis_points::numeric + 5000) / 10000)
    ),
    constraint kerdo_booking_total_reconciles check (
        customer_total_idr::numeric = service_price_idr::numeric + platform_fee_idr::numeric
    )
);
create index kerdo_bookings_customer_created_idx on public.kerdo_bookings (customer_user_id, created_at desc);
create index kerdo_bookings_provider_created_idx on public.kerdo_bookings (provider_user_id, created_at desc);
create index kerdo_bookings_service_schedule_idx on public.kerdo_bookings (service_id, scheduled_at);

alter table public.kerdo_bookings enable row level security;
revoke all on public.kerdo_bookings from public, anon, authenticated;
grant select on public.kerdo_bookings to authenticated;
create policy "kerdo_bookings_participants_read"
on public.kerdo_bookings for select to authenticated
using (customer_user_id = (select auth.uid()) or provider_user_id = (select auth.uid()));

create table kerdo_private.booking_requests (
    customer_user_id uuid not null references auth.users(id) on delete cascade,
    idempotency_key uuid not null,
    request_fingerprint bytea not null check (pg_catalog.octet_length(request_fingerprint) = 32),
    booking_id uuid unique references public.kerdo_bookings(booking_id) on delete restrict,
    created_at timestamptz not null default pg_catalog.now(),
    primary key (customer_user_id, idempotency_key)
);
alter table kerdo_private.booking_requests enable row level security;
revoke all on kerdo_private.booking_requests from public, anon, authenticated;

create or replace function public.kerdo_create_booking(
    p_idempotency_key uuid,
    p_service_id uuid,
    p_scheduled_at timestamptz,
    p_service_address text,
    p_customer_notes text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
    v_customer_id uuid := (select auth.uid());
    v_provider_id uuid;
    v_service_price bigint;
    v_is_active boolean;
    v_address text := pg_catalog.btrim(p_service_address);
    v_notes text := nullif(pg_catalog.btrim(p_customer_notes), '');
    v_fingerprint bytea;
    v_stored_fingerprint bytea;
    v_booking_id uuid;
    v_fee_numeric numeric;
    v_total_numeric numeric;
begin
    if v_customer_id is null then
        raise exception 'authenticated customer required' using errcode = '42501';
    end if;
    if p_idempotency_key is null or p_service_id is null or p_scheduled_at is null then
        raise exception 'idempotency key, service, and schedule are required' using errcode = '22023';
    end if;
    if v_address is null or pg_catalog.char_length(v_address) not between 5 and 500 then
        raise exception 'service address must contain 5 to 500 characters' using errcode = '22023';
    end if;
    if v_notes is not null and pg_catalog.char_length(v_notes) > 1000 then
        raise exception 'customer notes are too long' using errcode = '22023';
    end if;

    v_fingerprint := extensions.digest(
        pg_catalog.convert_to(
            pg_catalog.jsonb_build_object(
                'service_id', p_service_id,
                'scheduled_at_utc', pg_catalog.to_char(
                    p_scheduled_at at time zone 'UTC',
                    'YYYY-MM-DD"T"HH24:MI:SS.US'
                ),
                'service_address', v_address,
                'customer_notes', v_notes
            )::text,
            'UTF8'
        ),
        'sha256'
    );

    -- A unique customer/key row serializes concurrent first submissions.
    insert into kerdo_private.booking_requests (customer_user_id, idempotency_key, request_fingerprint)
    values (v_customer_id, p_idempotency_key, v_fingerprint)
    on conflict (customer_user_id, idempotency_key) do nothing;

    select request.request_fingerprint, request.booking_id
      into v_stored_fingerprint, v_booking_id
      from kerdo_private.booking_requests as request
     where request.customer_user_id = v_customer_id
       and request.idempotency_key = p_idempotency_key
     for update;

    if not found then
        raise exception 'booking request reservation could not be loaded' using errcode = 'P0001';
    end if;
    if v_stored_fingerprint <> v_fingerprint then
        raise exception 'idempotency key was already used for a different booking request'
            using errcode = '22023';
    end if;

    -- A retry returns the first booking even if its schedule has since passed
    -- or the provider changed the service price.
    if v_booking_id is not null then
        return v_booking_id;
    end if;
    if p_scheduled_at <= pg_catalog.now() then
        raise exception 'booking schedule must be in the future' using errcode = '22023';
    end if;

    select listing.provider_user_id, listing.base_price_idr, listing.is_active
      into v_provider_id, v_service_price, v_is_active
      from public.kerdo_service_listings as listing
     where listing.service_id = p_service_id
     for share;

    if not found or not v_is_active then
        raise exception 'service listing is unavailable' using errcode = 'P0002';
    end if;
    if v_provider_id = v_customer_id then
        raise exception 'providers cannot book their own service' using errcode = '22023';
    end if;
    if not exists (
        select 1
          from kerdo_private.user_roles as roles
          join public.kerdo_provider_accounts as verified
            on verified.user_id = roles.user_id
         where roles.user_id = v_provider_id and roles.role = 'provider'
    ) then
        raise exception 'service provider is not verified' using errcode = '42501';
    end if;

    v_fee_numeric := pg_catalog.floor((v_service_price::numeric * 1500 + 5000) / 10000);
    v_total_numeric := v_service_price::numeric + v_fee_numeric;
    if v_total_numeric > 9223372036854775807::numeric then
        raise exception 'booking total exceeds supported IDR range' using errcode = '22003';
    end if;

    insert into public.kerdo_bookings (
        customer_user_id, provider_user_id, service_id, scheduled_at,
        service_address, customer_notes, service_price_idr,
        commission_basis_points, platform_fee_idr, customer_total_idr
    )
    values (
        v_customer_id, v_provider_id, p_service_id, p_scheduled_at,
        v_address, v_notes, v_service_price,
        1500, v_fee_numeric::bigint, v_total_numeric::bigint
    )
    returning booking_id into v_booking_id;

    update kerdo_private.booking_requests
       set booking_id = v_booking_id
     where customer_user_id = v_customer_id
       and idempotency_key = p_idempotency_key;

    return v_booking_id;
end;
$function$;

revoke all on function public.kerdo_create_booking(uuid, uuid, timestamptz, text, text)
    from public, anon, authenticated;
grant execute on function public.kerdo_create_booking(uuid, uuid, timestamptz, text, text)
    to authenticated;

commit;
