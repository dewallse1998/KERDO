# Booking idempotency

**Status: database foundation implemented and tested; Flutter integration and availability/lifecycle work remain open.**

The implementation is in `supabase/migrations/20261214000200_kerdo_booking_idempotency_commission.sql`. It deliberately uses the isolated `kerdo_` namespace until the authoritative Windows application and existing schema can be reconciled.

## Implemented database contract

- `kerdo_private.booking_requests` stores one unique idempotency key per authenticated customer, a SHA-256 request fingerprint, and the resulting booking ID. RLS is enabled and direct client privileges are revoked.
- `public.kerdo_create_booking(...)` derives the customer from `auth.uid()`; it does not accept customer ID, provider status, price, commission, or payment status from the client.
- The RPC validates request fields, fingerprints normalized service/schedule/address/notes, and locks the customer/key request row. A changed payload with the same key is rejected.
- The service listing is re-read and locked while the provider owner, verified status, active state, and authoritative price are checked.
- The fee is calculated on the server as 1,500 basis points (15%) using integer IDR and nearest-rupiah half-up rounding. The booking persists an immutable service-price, fee-rate, fee-amount, customer-total, and currency snapshot.
- A retry returns the original booking ID and original price snapshot, including after a listing price change.

## Client request contract

When the Flutter source is imported, the booking repository must:

1. Generate one unpredictable UUID idempotency key for each deliberate booking submission.
2. Reuse the same key for retries of that unchanged submission after timeouts, app suspension, or network failure.
3. Generate a new key only when the customer starts a new booking attempt.
4. Call the server-owned RPC; never insert directly into the booking table or submit authoritative money/provider/payment fields.
5. Preserve a safe retry state until the server returns the original or newly created booking ID.

A disabled button alone is not idempotency.

## Verified test evidence

The disposable local Supabase database CI at [run 49284704869](https://github.com/dewallse1998/KERDO/actions/runs/49284704869) applied both migrations, passed SQL lint, and passed 47/47 pgTAP assertions. The separate concurrency test released 12 independent authenticated PostgreSQL sessions simultaneously using the same customer/key/payload; every session returned one booking ID, and only one booking/request row was stored with the Rp75.000 + Rp11.250 = Rp86.250 snapshot.

Tests also cover first submission, same-key replay, changed-payload conflict, customer isolation, listing-price changes, verified-provider checks, direct-write denial, RLS participant reads, and half-up rounding.

## Explicit scope limitations

This database foundation does **not** yet implement:

- Capacity or availability-slot reservation; two distinct keys can still compete for the same time slot.
- Provider acceptance, booking events, in-progress/completed states, cancellation, refunds, disputes, or other lifecycle transitions.
- Flutter RPC integration, Dart/SQL parity, or end-to-end booking UX.
- Reconciliation with the unavailable Windows source or a hosted Supabase schema.
- Payment intents, verified provider webhooks, wallet ledger postings, or payouts.

Do not deploy these isolated migrations to a hosted or production database before source/schema reconciliation and a separately reviewed migration plan.
