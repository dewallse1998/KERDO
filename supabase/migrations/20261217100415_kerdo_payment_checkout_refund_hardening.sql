-- Harden Midtrans checkout creation and quarantine refunds for amount-aware reconciliation.
-- No refund is declared final and no payout is enabled by this migration.
begin;

alter table public.kerdo_payment_intents
  drop constraint if exists kerdo_payment_intents_status_check;
alter table public.kerdo_payment_intents
  add constraint kerdo_payment_intents_status_check
  check (status in ('creating','pending','paid','failed','expired','refund_pending','refunded'));

alter table public.kerdo_bookings
  drop constraint if exists kerdo_bookings_payment_status_check;
alter table public.kerdo_bookings
  add constraint kerdo_bookings_payment_status_check
  check (payment_status in ('unpaid','pending','paid','failed','expired','refund_pending','refunded'));

alter table public.kerdo_payment_intents
  alter column checkout_url drop not null;

drop index if exists public.kerdo_one_pending_payment_intent_per_booking;
create unique index kerdo_one_open_payment_intent_per_booking
  on public.kerdo_payment_intents(booking_id)
  where status in ('creating','pending');

create table public.kerdo_payment_refund_reviews (
  refund_review_id uuid primary key default pg_catalog.gen_random_uuid(),
  payment_intent_id uuid not null
    references public.kerdo_payment_intents(payment_intent_id) on delete restrict,
  provider_order_id text not null,
  event_fingerprint text not null unique
    check (pg_catalog.char_length(event_fingerprint) = 64),
  transaction_status text not null
    check (transaction_status in ('refund','partial_refund')),
  provider_transaction_id text,
  gross_amount text not null,
  provider_refund_amount text,
  review_status text not null default 'needs_reconciliation'
    check (review_status = 'needs_reconciliation'),
  received_at timestamptz not null default pg_catalog.now()
);

create index kerdo_payment_refund_reviews_order_received_idx
  on public.kerdo_payment_refund_reviews(provider_order_id, received_at desc);

alter table public.kerdo_payment_refund_reviews enable row level security;
revoke all on public.kerdo_payment_refund_reviews from public, anon, authenticated, service_role;
grant select on public.kerdo_payment_refund_reviews to service_role;

create or replace function public.kerdo_record_midtrans_refund_review(
  p_order_id text,
  p_event_fingerprint text,
  p_transaction_status text,
  p_provider_transaction_id text,
  p_gross_amount text,
  p_provider_refund_amount text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_intent public.kerdo_payment_intents%rowtype;
  v_review_id uuid;
begin
  if (select auth.role()) <> 'service_role' then
    raise exception 'service role required' using errcode = '42501';
  end if;

  if p_order_id is null or pg_catalog.char_length(p_order_id) not between 1 and 200
     or p_event_fingerprint is null
     or pg_catalog.char_length(p_event_fingerprint) <> 64
     or p_transaction_status is null
     or p_transaction_status not in ('refund','partial_refund')
     or p_gross_amount is null
     or pg_catalog.char_length(p_gross_amount) > 40
     or (p_provider_refund_amount is not null
         and pg_catalog.char_length(p_provider_refund_amount) > 40) then
    raise exception 'invalid refund review event' using errcode = '22023';
  end if;

  select * into v_intent
    from public.kerdo_payment_intents as intent
   where intent.provider_order_id = p_order_id
   for update;
  if not found then
    raise exception 'payment intent not found' using errcode = 'P0002';
  end if;

  insert into public.kerdo_payment_refund_reviews(
    payment_intent_id,provider_order_id,event_fingerprint,transaction_status,
    provider_transaction_id,gross_amount,provider_refund_amount
  )
  values (
    v_intent.payment_intent_id,p_order_id,p_event_fingerprint,p_transaction_status,
    p_provider_transaction_id,p_gross_amount,p_provider_refund_amount
  )
  on conflict (event_fingerprint) do nothing
  returning refund_review_id into v_review_id;

  if v_review_id is null then
    return false;
  end if;

  -- A paid transaction enters a visibly non-payable review state. We deliberately
  -- do not book a full/partial refund journal until its exact amount is reconciled.
  if v_intent.status <> 'refunded' then
    update public.kerdo_payment_intents
       set status = 'refund_pending',
           updated_at = pg_catalog.now()
     where payment_intent_id = v_intent.payment_intent_id;

    update public.kerdo_bookings
       set payment_status = 'refund_pending'
     where booking_id = v_intent.booking_id;
  end if;

  return true;
end;
$function$;

revoke all on function public.kerdo_record_midtrans_refund_review(text,text,text,text,text,text)
  from public, anon, authenticated;
grant execute on function public.kerdo_record_midtrans_refund_review(text,text,text,text,text,text)
  to service_role;

-- Keep refund review terminal against delayed or reordered payment notifications.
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
     or p_next_status not in ('pending','paid','failed','expired') then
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
    event_fingerprint,provider_order_id,provider_transaction_id,resulting_status
  )
  values (
    p_event_fingerprint,p_order_id,p_provider_transaction_id,p_next_status
  )
  on conflict (event_fingerprint) do nothing;

  if not found then
    return false;
  end if;

  v_status := v_intent.status;
  if v_status in ('refund_pending','refunded') then
    -- A refund notice has priority over delayed capture/pending notifications.
    return true;
  elsif v_status = 'creating' and p_next_status = 'pending' then
    -- Keep the reservation owned by the create-payment function until it stores
    -- the redirect URL; a pending notification must not finalize an empty URL.
    return true;
  elsif v_status = 'paid' and p_next_status <> 'paid' then
    return true;
  elsif p_next_status = 'paid'
     or (v_status = 'pending' and p_next_status in ('failed','expired'))
     or (v_status = 'creating' and p_next_status in ('failed','expired')) then
    v_status := p_next_status;
  end if;

  update public.kerdo_payment_intents
     set status = v_status,
         provider_transaction_id = coalesce(p_provider_transaction_id,provider_transaction_id),
         paid_at = case when v_status = 'paid' then coalesce(paid_at,pg_catalog.now()) else paid_at end,
         updated_at = pg_catalog.now()
   where payment_intent_id = v_intent.payment_intent_id;

  update public.kerdo_bookings
     set payment_status = v_status
   where booking_id = v_intent.booking_id;

  return true;
end;
$function$;

revoke all on function public.kerdo_apply_midtrans_notification(text,text,text,text)
  from public,anon,authenticated;
grant execute on function public.kerdo_apply_midtrans_notification(text,text,text,text)
  to service_role;

create or replace function public.kerdo_fail_payment_checkout(
  p_payment_intent_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_intent public.kerdo_payment_intents%rowtype;
begin
  if (select auth.role()) <> 'service_role' then
    raise exception 'service role required' using errcode = '42501';
  end if;
  if p_payment_intent_id is null then
    raise exception 'payment intent is required' using errcode = '22023';
  end if;

  select * into v_intent
    from public.kerdo_payment_intents as intent
   where intent.payment_intent_id = p_payment_intent_id
   for update;
  if not found then
    raise exception 'payment intent not found' using errcode = 'P0002';
  end if;
  if v_intent.status <> 'creating' then
    return false;
  end if;

  update public.kerdo_payment_intents
     set status = 'failed',
         updated_at = pg_catalog.now()
   where payment_intent_id = v_intent.payment_intent_id;

  if not exists (
    select 1 from public.kerdo_payment_intents as intent
     where intent.booking_id = v_intent.booking_id
       and intent.status in ('creating','pending')
  ) then
    update public.kerdo_bookings
       set payment_status = 'failed'
     where booking_id = v_intent.booking_id
       and payment_status = 'pending';
  end if;

  return true;
end;
$function$;

revoke all on function public.kerdo_fail_payment_checkout(uuid)
  from public, anon, authenticated;
grant execute on function public.kerdo_fail_payment_checkout(uuid)
  to service_role;

comment on table public.kerdo_payment_refund_reviews is
  'Immutable inbox for Midtrans full/partial refund notifications awaiting amount-aware accounting reconciliation.';
comment on column public.kerdo_payment_intents.status is
  'refund_pending is a non-payable operational hold, not confirmation that a refund settled or that ledger entries were reversed.';

commit;
