# Kerdo security acceptance checklist

Use this list during implementation and release review. A checked item requires a test or other concrete evidence.

## Authentication and authorization
- [ ] Supabase Auth session lifecycle tested.
- [ ] Profile identity derived from authenticated subject, not client-supplied user ID.
- [ ] Customer cannot read or modify another customer's private data.
- [ ] Provider cannot modify another provider's services/bookings.
- [ ] Client cannot self-assign provider/admin/verified status.
- [ ] Provider approval is performed only by trusted backend/admin flow.
- [ ] Admin operations require explicit server-side authorization.

## RLS and database
- [ ] RLS enabled on every exposed table.
- [ ] Policies cover SELECT, INSERT, UPDATE, DELETE separately where applicable.
- [ ] Tests cover anonymous, customer, provider, and admin roles.
- [ ] No policy trusts editable user metadata for authorization.
- [ ] SECURITY DEFINER functions pin a safe search_path and validate caller/arguments.
- [ ] Database grants are least-privilege.
- [ ] Sensitive columns are not exposed through broad table reads.

## Booking integrity
- [ ] Unique idempotency key scoped to authenticated actor and operation.
- [ ] Concurrent duplicate requests produce one booking.
- [ ] Service price and provider ownership reloaded server-side.
- [ ] Booking stores immutable price/commission snapshot.
- [ ] Availability and booking insert are transactionally consistent.
- [ ] State transitions are validated server-side.
- [ ] Cancellation/refund rules are explicit and tested.

## Commission and money
- [ ] 15% commission rule has an explicit commercial interpretation.
- [ ] Integer minor units used; no floating point for money.
- [ ] Rounding policy is documented and tested.
- [ ] Customer total, platform fee, provider payable reconcile exactly.
- [ ] Client cannot write balances or declare payment success.

## Payment/webhooks
- [ ] Provider credentials stored only as server secrets.
- [ ] Signature validation uses raw request body as provider requires.
- [ ] Event ID and transaction reference are deduplicated.
- [ ] Timestamp/replay window validated where supported.
- [ ] Merchant, environment, currency, amount, and order reference reconciled.
- [ ] Webhook processing is transactional and idempotent.
- [ ] Out-of-order, duplicated, malformed, and invalid-signature events tested.
- [ ] Payment state cannot be advanced from the mobile client.

## Wallet ledger
- [ ] Ledger entries are append-only.
- [ ] Every balance-changing entry has a unique source event.
- [ ] Ledger posting is atomic.
- [ ] Compensating entries used for corrections.
- [ ] Reconciliation report compares internal ledger with provider settlement.
- [ ] Withdrawal/payout authorization and limits tested.

## Secrets and release
- [ ] No service-role key, database password, payment secret, or webhook secret in repo/history.
- [ ] No signing private key or keystore committed.
- [ ] Debug and release configurations separated.
- [ ] Production environment not used by tests.
- [ ] Dependency and workflow permissions minimized.
- [ ] Backup and incident-response procedures documented.
