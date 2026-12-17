-- Trusted payment records for the Midtrans Snap integration.
-- Provider credentials are held only by Supabase Edge Function secrets.
begin;

alter table public.kerdo_bookings
  add column if not exists payment_status text not null default 'unpaid';
grant update (payment_status) on public.kerdo_bookings to service_role;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'kerdo_bookings_payment_status_check'
      and conrelid = 'public.kerdo_bookings'::regclass
  ) then
    alter table public.kerdo_bookings
      add constraint kerdo_bookings_payment_status_check
      check (payment_status in ('unpaid', 'pending', 'paid', 'failed', 'expired', 'refunded'));
  end if;
end
$$;

create table public.kerdo_payment_intents (
  payment_intent_id uuid primary key default pg_catalog.gen_random_uuid(),
  booking_id uuid not null
    references public.kerdo_bookings(booking_id) on delete restrict,
  customer_user_id uuid not null references auth.users(id) on delete restrict,
  provider text not null default 'midtrans' check (provider = 'midtrans'),
  provider_order_id text not null unique,
  amount_idr bigint not null check (amount_idr > 0),
  currency text not null default 'IDR' check (currency = 'IDR'),
  checkout_url text not null,
  status text not null default 'pending'
    check (status in ('pending', 'paid', 'failed', 'expired', 'refunded')),
  provider_transaction_id text,
  expires_at timestamptz,
  paid_at timestamptz,
  created_at timestamptz not null default pg_catalog.now(),
  updated_at timestamptz not null default pg_catalog.now()
);

create unique index kerdo_one_pending_payment_intent_per_booking
  on public.kerdo_payment_intents(booking_id)
  where status = 'pending';

create index kerdo_payment_intents_customer_created_idx
  on public.kerdo_payment_intents(customer_user_id, created_at desc);

alter table public.kerdo_payment_intents enable row level security;
revoke all on public.kerdo_payment_intents from public, anon, authenticated;
grant all on public.kerdo_payment_intents to service_role;
grant select on public.kerdo_payment_intents to authenticated;

create policy "kerdo_payment_intents_customer_read"
  on public.kerdo_payment_intents for select to authenticated
  using (customer_user_id = (select auth.uid()));

create table public.kerdo_payment_webhook_events (
  event_id uuid primary key default pg_catalog.gen_random_uuid(),
  event_fingerprint text not null unique,
  provider_order_id text not null,
  provider_transaction_id text,
  resulting_status text not null
    check (resulting_status in ('pending', 'paid', 'failed', 'expired', 'refunded')),
  received_at timestamptz not null default pg_catalog.now()
);

alter table public.kerdo_payment_webhook_events enable row level security;
revoke all on public.kerdo_payment_webhook_events from public, anon, authenticated;
grant all on public.kerdo_payment_webhook_events to service_role;

create or replace function public.kerdo_apply_midtrans_notification(
  p_order_id text,
  p_event_fingerprint text,
  p_next_status text,
  p_provider_transaction_id text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_intent public.kerdo_payment_intents%rowtype;
  v_status text;
begin
  if (select auth.role()) <> 'service_role' then
    raise exception 'service role required' using errcode = '42501';
  end if;
  if p_order_id is null or p_event_fingerprint is null
     or p_next_status not in ('pending', 'paid', 'failed', 'expired', 'refunded') then
    raise exception 'invalid payment notification' using errcode = '22023';
  end if;

  select * into v_intent
    from public.kerdo_payment_intents
   where provider_order_id = p_order_id
   for update;
  if not found then
    raise exception 'payment intent not found' using errcode = 'P0002';
  end if;

  insert into public.kerdo_payment_webhook_events(
    event_fingerprint, provider_order_id, provider_transaction_id, resulting_status
  ) values (
    p_event_fingerprint, p_order_id, p_provider_transaction_id, p_next_status
  ) on conflict (event_fingerprint) do nothing;

  if not found then
    return false;
  end if;

  v_status := v_intent.status;
  if v_status = 'paid' and p_next_status not in ('paid', 'refunded') then
    return true;
  elsif v_status = 'refunded' then
    return true;
  elsif p_next_status = 'paid' or p_next_status = 'refunded'
     or (v_status = 'pending' and p_next_status in ('failed', 'expired')) then
    v_status := p_next_status;
  end if;

  update public.kerdo_payment_intents
     set status = v_status,
         provider_transaction_id = coalesce(p_provider_transaction_id, provider_transaction_id),
         paid_at = case when v_status = 'paid' then coalesce(paid_at, pg_catalog.now()) else paid_at end,
         updated_at = pg_catalog.now()
   where payment_intent_id = v_intent.payment_intent_id;

  update public.kerdo_bookings
     set payment_status = v_status
   where booking_id = v_intent.booking_id;

  return true;
end;
$function$;

revoke all on function public.kerdo_apply_midtrans_notification(text, text, text, text)
  from public, anon, authenticated;
grant execute on function public.kerdo_apply_midtrans_notification(text, text, text, text)
  to service_role;

commit;
