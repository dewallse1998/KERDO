begin;

create index if not exists kerdo_user_roles_granted_by_idx
  on kerdo_private.user_roles(granted_by);

create index if not exists kerdo_booking_events_actor_user_id_idx
  on public.kerdo_booking_events(actor_user_id);

create index if not exists kerdo_ledger_accounts_owner_user_id_idx
  on public.kerdo_ledger_accounts(owner_user_id);

create index if not exists kerdo_messages_sender_user_id_idx
  on public.kerdo_messages(sender_user_id);

create index if not exists kerdo_payment_refund_reviews_payment_intent_id_idx
  on public.kerdo_payment_refund_reviews(payment_intent_id);

create index if not exists kerdo_provider_accounts_approved_by_idx
  on public.kerdo_provider_accounts(approved_by);

create index if not exists kerdo_provider_applications_reviewed_by_idx
  on public.kerdo_provider_applications(reviewed_by);

commit;
