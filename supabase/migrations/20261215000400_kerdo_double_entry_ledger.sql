-- Kerdo double-entry ledger foundation.
begin;

create table public.kerdo_ledger_accounts (
  account_id uuid primary key default pg_catalog.gen_random_uuid(),
  account_code text not null check (account_code in (
    'processor_clearing','provider_earnings_pending','provider_earnings_earned','platform_fee_revenue'
  )),
  account_name text not null,
  account_type text not null check (account_type in ('asset','liability','revenue')),
  owner_user_id uuid references auth.users(id) on delete restrict,
  currency text not null default 'IDR' check (currency = 'IDR'),
  created_at timestamptz not null default pg_catalog.now(),
  constraint kerdo_ledger_account_owner_scope_check check (
    (account_code in ('provider_earnings_pending','provider_earnings_earned') and owner_user_id is not null)
    or (account_code in ('processor_clearing','platform_fee_revenue') and owner_user_id is null)
  ),
  constraint kerdo_ledger_account_type_check check (
    (account_code = 'processor_clearing' and account_type = 'asset')
    or (account_code in ('provider_earnings_pending','provider_earnings_earned') and account_type = 'liability')
    or (account_code = 'platform_fee_revenue' and account_type = 'revenue')
  )
);

create unique index kerdo_ledger_accounts_code_owner_uidx
  on public.kerdo_ledger_accounts (
    account_code,
    (coalesce(owner_user_id, '00000000-0000-0000-0000-000000000000'::uuid))
  );

insert into public.kerdo_ledger_accounts(account_code, account_name, account_type)
values
  ('processor_clearing','Midtrans processor clearing','asset'),
  ('platform_fee_revenue','Kerdo platform fee revenue','revenue')
on conflict do nothing;

create table public.kerdo_journal_entries (
  journal_entry_id uuid primary key default pg_catalog.gen_random_uuid(),
  source_event_key text not null unique check (pg_catalog.char_length(source_event_key) between 3 and 200),
  event_type text not null check (event_type in ('payment_captured','provider_earnings_earned')),
  booking_id uuid not null references public.kerdo_bookings(booking_id) on delete restrict,
  payment_intent_id uuid references public.kerdo_payment_intents(payment_intent_id) on delete restrict,
  payload_fingerprint bytea not null check (pg_catalog.octet_length(payload_fingerprint) = 32),
  currency text not null default 'IDR' check (currency = 'IDR'),
  posted_at timestamptz not null default pg_catalog.now(),
  created_at timestamptz not null default pg_catalog.now()
);
create index kerdo_journal_entries_booking_posted_idx on public.kerdo_journal_entries(booking_id, posted_at desc);
create index kerdo_journal_entries_payment_idx on public.kerdo_journal_entries(payment_intent_id) where payment_intent_id is not null;

create table public.kerdo_journal_lines (
  journal_line_id uuid primary key default pg_catalog.gen_random_uuid(),
  journal_entry_id uuid not null references public.kerdo_journal_entries(journal_entry_id) on delete restrict,
  line_number smallint not null check (line_number > 0),
  account_id uuid not null references public.kerdo_ledger_accounts(account_id) on delete restrict,
  debit_idr bigint not null default 0 check (debit_idr >= 0),
  credit_idr bigint not null default 0 check (credit_idr >= 0),
  created_at timestamptz not null default pg_catalog.now(),
  constraint kerdo_journal_line_one_sided_amount_check check (
    (debit_idr > 0 and credit_idr = 0) or (credit_idr > 0 and debit_idr = 0)
  ),
  constraint kerdo_journal_line_number_unique unique (journal_entry_id, line_number)
);
create index kerdo_journal_lines_account_created_idx on public.kerdo_journal_lines(account_id, created_at desc);
create index kerdo_journal_lines_entry_idx on public.kerdo_journal_lines(journal_entry_id, line_number);

alter table public.kerdo_ledger_accounts enable row level security;
alter table public.kerdo_journal_entries enable row level security;
alter table public.kerdo_journal_lines enable row level security;
revoke all on public.kerdo_ledger_accounts from public, anon, authenticated, service_role;
revoke all on public.kerdo_journal_entries from public, anon, authenticated, service_role;
revoke all on public.kerdo_journal_lines from public, anon, authenticated, service_role;
grant select on public.kerdo_ledger_accounts to authenticated, service_role;
grant select on public.kerdo_journal_entries to authenticated, service_role;
grant select on public.kerdo_journal_lines to authenticated, service_role;

create policy "kerdo_ledger_accounts_owner_or_admin_read"
  on public.kerdo_ledger_accounts for select to authenticated
  using (owner_user_id = (select auth.uid()) or (select kerdo_private.current_user_has_role('admin')));

create policy "kerdo_journal_entries_provider_or_admin_read"
  on public.kerdo_journal_entries for select to authenticated
  using (
    (select kerdo_private.current_user_has_role('admin'))
    or exists (
      select 1 from public.kerdo_bookings as booking
      where booking.booking_id = kerdo_journal_entries.booking_id
        and booking.provider_user_id = (select auth.uid())
    )
  );

create policy "kerdo_journal_lines_provider_or_admin_read"
  on public.kerdo_journal_lines for select to authenticated
  using (
    (select kerdo_private.current_user_has_role('admin'))
    or exists (
      select 1
      from public.kerdo_journal_entries as entry
      join public.kerdo_bookings as booking on booking.booking_id = entry.booking_id
      where entry.journal_entry_id = kerdo_journal_lines.journal_entry_id
        and booking.provider_user_id = (select auth.uid())
    )
  );

create or replace function public.kerdo_reject_ledger_mutation()
returns trigger language plpgsql security definer set search_path = ''
as $function$
begin
  raise exception 'posted ledger records are immutable; use a compensating journal'
    using errcode = '55000';
end;
$function$;
revoke all on function public.kerdo_reject_ledger_mutation() from public, anon, authenticated, service_role;

create trigger kerdo_journal_entries_immutable
  before update or delete on public.kerdo_journal_entries
  for each row execute function public.kerdo_reject_ledger_mutation();
create trigger kerdo_journal_lines_immutable
  before update or delete on public.kerdo_journal_lines
  for each row execute function public.kerdo_reject_ledger_mutation();

-- Private writer: validates line shape, balanced totals, immutable source identity and idempotency.
create or replace function kerdo_private.post_ledger_journal(
  p_source_event_key text, p_event_type text, p_booking_id uuid, p_payment_intent_id uuid, p_lines jsonb
)
returns uuid language plpgsql security definer set search_path = ''
as $function$
declare
  v_line jsonb;
  v_account_code text;
  v_owner_user_id uuid;
  v_debit bigint;
  v_credit bigint;
  v_account_type text;
  v_account_name text;
  v_account_id uuid;
  v_entry_id uuid;
  v_existing_fingerprint bytea;
  v_fingerprint bytea;
  v_payload jsonb;
  v_line_number smallint := 0;
  v_total_debit numeric := 0;
  v_total_credit numeric := 0;
begin
  if p_source_event_key is null
     or pg_catalog.char_length(p_source_event_key) not between 3 and 200
     or p_event_type is null
     or p_event_type not in ('payment_captured','provider_earnings_earned')
     or p_booking_id is null
     or p_lines is null
     or pg_catalog.jsonb_typeof(p_lines) <> 'array' then
    raise exception 'invalid journal event' using errcode = '22023';
  end if;

  if p_payment_intent_id is not null and not exists (
    select 1 from public.kerdo_payment_intents as intent
    where intent.payment_intent_id = p_payment_intent_id and intent.booking_id = p_booking_id
  ) then
    raise exception 'payment intent does not belong to the journal booking' using errcode = '23503';
  end if;

  for v_line in select element from pg_catalog.jsonb_array_elements(p_lines) as lines(element)
  loop
    v_line_number := v_line_number + 1;
    v_account_code := v_line ->> 'account_code';
    v_owner_user_id := nullif(v_line ->> 'owner_user_id','')::uuid;
    v_debit := coalesce(nullif(v_line ->> 'debit_idr','')::bigint,0);
    v_credit := coalesce(nullif(v_line ->> 'credit_idr','')::bigint,0);

    if v_account_code is null or v_account_code not in (
      'processor_clearing','provider_earnings_pending','provider_earnings_earned','platform_fee_revenue'
    ) then
      raise exception 'unsupported ledger account code' using errcode = '22023';
    end if;
    if v_debit < 0 or v_credit < 0 or ((v_debit > 0) = (v_credit > 0)) then
      raise exception 'each journal line must have exactly one positive side' using errcode = '23514';
    end if;

    if v_account_code in ('provider_earnings_pending','provider_earnings_earned') then
      if v_owner_user_id is null or not exists (
        select 1 from public.kerdo_provider_accounts as provider where provider.user_id = v_owner_user_id
      ) then
        raise exception 'provider ledger account requires an approved provider' using errcode = '23503';
      end if;
    elsif v_owner_user_id is not null then
      raise exception 'system ledger accounts cannot have an owner' using errcode = '23514';
    end if;

    v_total_debit := v_total_debit + v_debit;
    v_total_credit := v_total_credit + v_credit;
  end loop;

  if v_line_number < 2 or v_total_debit <= 0 or v_total_debit <> v_total_credit then
    raise exception 'journal must contain at least two balanced positive lines' using errcode = '23514';
  end if;

  v_payload := pg_catalog.jsonb_build_object(
    'event_type',p_event_type,'booking_id',p_booking_id,
    'payment_intent_id',p_payment_intent_id,'lines',p_lines
  );
  v_fingerprint := extensions.digest(pg_catalog.convert_to(v_payload::text,'UTF8'),'sha256');

  insert into public.kerdo_journal_entries(
    source_event_key,event_type,booking_id,payment_intent_id,payload_fingerprint
  )
  values (p_source_event_key,p_event_type,p_booking_id,p_payment_intent_id,v_fingerprint)
  on conflict (source_event_key) do nothing
  returning journal_entry_id into v_entry_id;

  if v_entry_id is null then
    select entry.journal_entry_id,entry.payload_fingerprint
      into v_entry_id,v_existing_fingerprint
      from public.kerdo_journal_entries as entry
     where entry.source_event_key = p_source_event_key;
    if v_existing_fingerprint is distinct from v_fingerprint then
      raise exception 'journal source key was reused with a different payload' using errcode = '22023';
    end if;
    return v_entry_id;
  end if;

  v_line_number := 0;
  for v_line in select element from pg_catalog.jsonb_array_elements(p_lines) as lines(element)
  loop
    v_line_number := v_line_number + 1;
    v_account_code := v_line ->> 'account_code';
    v_owner_user_id := nullif(v_line ->> 'owner_user_id','')::uuid;
    v_debit := coalesce(nullif(v_line ->> 'debit_idr','')::bigint,0);
    v_credit := coalesce(nullif(v_line ->> 'credit_idr','')::bigint,0);
    v_account_type := case v_account_code
      when 'processor_clearing' then 'asset'
      when 'platform_fee_revenue' then 'revenue'
      else 'liability'
    end;
    v_account_name := case v_account_code
      when 'processor_clearing' then 'Midtrans processor clearing'
      when 'platform_fee_revenue' then 'Kerdo platform fee revenue'
      when 'provider_earnings_pending' then 'Provider earnings pending'
      else 'Provider earnings earned'
    end;

    insert into public.kerdo_ledger_accounts(account_code,account_name,account_type,owner_user_id)
    values (v_account_code,v_account_name,v_account_type,v_owner_user_id)
    on conflict do nothing;

    select account.account_id into v_account_id
      from public.kerdo_ledger_accounts as account
     where account.account_code = v_account_code
       and account.owner_user_id is not distinct from v_owner_user_id;
    if v_account_id is null then
      raise exception 'ledger account could not be resolved' using errcode = 'P0001';
    end if;

    insert into public.kerdo_journal_lines(
      journal_entry_id,line_number,account_id,debit_idr,credit_idr
    ) values (v_entry_id,v_line_number,v_account_id,v_debit,v_credit);
  end loop;

  return v_entry_id;
end;
$function$;

revoke all on function kerdo_private.post_ledger_journal(text,text,uuid,uuid,jsonb)
  from public, anon, authenticated, service_role;

create or replace function public.kerdo_post_paid_payment_to_ledger()
returns trigger language plpgsql security definer set search_path = ''
as $function$
declare
  v_booking public.kerdo_bookings%rowtype;
  v_earnings_account text;
  v_lines jsonb;
begin
  select * into v_booking from public.kerdo_bookings as booking
   where booking.booking_id = new.booking_id for share;
  if not found
     or new.customer_user_id <> v_booking.customer_user_id
     or new.amount_idr <> v_booking.customer_total_idr then
    raise exception 'paid payment intent does not reconcile to its booking' using errcode = '23514';
  end if;

  v_earnings_account := case
    when v_booking.status = 'completed' then 'provider_earnings_earned'
    else 'provider_earnings_pending'
  end;
  v_lines := pg_catalog.jsonb_build_array(
    pg_catalog.jsonb_build_object('account_code','processor_clearing','debit_idr',new.amount_idr,'credit_idr',0),
    pg_catalog.jsonb_build_object('account_code',v_earnings_account,'owner_user_id',v_booking.provider_user_id,
      'debit_idr',0,'credit_idr',v_booking.service_price_idr)
  );
  if v_booking.platform_fee_idr > 0 then
    v_lines := v_lines || pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object('account_code','platform_fee_revenue','debit_idr',0,'credit_idr',v_booking.platform_fee_idr)
    );
  end if;

  perform kerdo_private.post_ledger_journal(
    'midtrans-capture:' || new.payment_intent_id::text,
    'payment_captured',new.booking_id,new.payment_intent_id,v_lines
  );
  return new;
end;
$function$;
revoke all on function public.kerdo_post_paid_payment_to_ledger() from public, anon, authenticated, service_role;

create trigger kerdo_payment_intents_post_capture
  after update of status on public.kerdo_payment_intents
  for each row
  when (old.status is distinct from new.status and new.status = 'paid')
  execute function public.kerdo_post_paid_payment_to_ledger();

create or replace function public.kerdo_post_completed_earnings_to_ledger()
returns trigger language plpgsql security definer set search_path = ''
as $function$
declare
  v_payment_intent_id uuid;
  v_lines jsonb;
begin
  select intent.payment_intent_id into v_payment_intent_id
    from public.kerdo_payment_intents as intent
   where intent.booking_id = new.booking_id and intent.status = 'paid'
   order by intent.paid_at desc nulls last,intent.created_at desc
   limit 1;
  if v_payment_intent_id is null then
    return new;
  end if;

  v_lines := pg_catalog.jsonb_build_array(
    pg_catalog.jsonb_build_object('account_code','provider_earnings_pending','owner_user_id',new.provider_user_id,
      'debit_idr',new.service_price_idr,'credit_idr',0),
    pg_catalog.jsonb_build_object('account_code','provider_earnings_earned','owner_user_id',new.provider_user_id,
      'debit_idr',0,'credit_idr',new.service_price_idr)
  );
  perform kerdo_private.post_ledger_journal(
    'booking-earned:' || new.booking_id::text,
    'provider_earnings_earned',new.booking_id,v_payment_intent_id,v_lines
  );
  return new;
end;
$function$;
revoke all on function public.kerdo_post_completed_earnings_to_ledger() from public, anon, authenticated, service_role;

create trigger kerdo_bookings_post_completed_earnings
  after update of status on public.kerdo_bookings
  for each row
  when (old.status is distinct from new.status and new.status = 'completed')
  execute function public.kerdo_post_completed_earnings_to_ledger();

create or replace view public.kerdo_provider_ledger_totals
with (security_invoker = true)
as
select account.owner_user_id as provider_user_id,
  coalesce(sum(case when account.account_code = 'provider_earnings_pending'
    then line.credit_idr - line.debit_idr else 0 end),0)::bigint as pending_idr,
  coalesce(sum(case when account.account_code = 'provider_earnings_earned'
    then line.credit_idr - line.debit_idr else 0 end),0)::bigint as earned_idr
from public.kerdo_ledger_accounts as account
join public.kerdo_journal_lines as line on line.account_id = account.account_id
join public.kerdo_journal_entries as entry on entry.journal_entry_id = line.journal_entry_id
where account.account_code in ('provider_earnings_pending','provider_earnings_earned')
group by account.owner_user_id;

revoke all on public.kerdo_provider_ledger_totals from public, anon, authenticated, service_role;
grant select on public.kerdo_provider_ledger_totals to authenticated, service_role;

comment on table public.kerdo_ledger_accounts is 'Kerdo chart of accounts; provider liability accounts are created only by trusted posting functions.';
comment on table public.kerdo_journal_entries is 'Immutable idempotent double-entry journal headers.';
comment on table public.kerdo_journal_lines is 'Immutable IDR debit/credit lines; every posted journal is balanced by the private posting function.';
comment on view public.kerdo_provider_ledger_totals is 'Read-only provider earnings projection; earned is not withdrawable cash and does not imply payout settlement.';

commit;
