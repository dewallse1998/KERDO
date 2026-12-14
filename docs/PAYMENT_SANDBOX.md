# Local mock payment sandbox

**Status: local-only mock harness implemented; all 19 payment-specific unit tests passed in GitHub Actions.**

Files:
- `scripts/payment_sandbox.py`
- `scripts/tests/test_payment_sandbox.py`

The payment-specific tests passed as part of **63 total Python repository tests** in [GitHub Actions run 49298583487](https://github.com/dewallse1998/KERDO/actions/runs/49298583487).

## What it does

The standard-library-only in-memory simulator lets repository CI exercise the security rules expected at a trusted webhook boundary, before a payment provider has been selected.

- Creates a synthetic payment intent using a booking ID and integer IDR total.
- Signs exact raw webhook bytes using a clearly sandbox-specific HMAC-SHA256 format.
- Validates signature, timestamp freshness, strict payload shape, booking reference, exact amount, IDR currency, and transaction reference.
- Rejects event-ID reuse with a changed payload.
- Deduplicates exact event replays.
- Prevents one transaction reference from paying two intents.
- Prevents a terminal paid/failed state from being reversed by a later event.

## Explicit safety boundary

This is **not** a payment gateway, not a Supabase Edge Function, not a hosted service, and not connected to the Flutter app or a database. It keeps all intents/events in process memory and accepts only synthetic test input. It cannot create an external charge, access user funds, or update a real booking/payment row.

The HMAC header format is a Kerdo mock protocol for local tests only. Do not reuse it as a provider integration. A selected payment provider's official raw-body signature scheme, event identifiers, freshness rules, merchant identifiers, transaction reconciliation, and sandbox credentials must be implemented and tested separately.

## Remaining before real sandbox integration

1. Select a payment provider and obtain its official sandbox documentation and credentials.
2. Implement a server-only payment-intent endpoint that reads the booking's authoritative total from Postgres.
3. Implement provider-specific webhook verification using the provider's official algorithm and exact raw body.
4. Store an idempotent webhook inbox and payment intent state in Postgres, with client writes denied.
5. Reconcile provider, merchant/environment, booking, amount, currency, and transaction reference before any paid transition.
6. Run provider sandbox tests for duplicate/replayed, invalid-signature, stale, out-of-order, wrong-amount, wrong-currency, and wrong-merchant events.
7. Keep real transfers, payouts, and wallet balances disabled until financial/compliance rules are approved.

The module is a security test oracle and development harness, not production payment functionality.
