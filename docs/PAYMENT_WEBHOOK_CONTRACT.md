# Kerdo payment and webhook contract

Status: provider-neutral contract only. No live payment provider has been selected or connected in the source currently available in this workspace.

## Trust boundary

- The Android app may request a payment intent and display provider checkout instructions.
- The Android app must never confirm its own payment state.
- Provider credentials and webhook signing secrets exist only in a trusted backend secret store.
- A database RPC restricted to service_role is only the final state-transition boundary; it does not perform the provider's signature verification by itself.

## Payment intent

The trusted backend should create a payment order from a database booking:
- load booking ID and total from the database;
- use the approved customer total including the 15% add-on fee;
- set currency to IDR;
- generate an internal payment intent/reference;
- persist provider name, environment, expected amount, currency, merchant/account, expiry, and state;
- send only the required safe checkout information to the app.

Never accept the amount, merchant, booking owner, or paid flag as authoritative input from the mobile client.

## Webhook receipt and verification

For each provider webhook:

1. Retain the exact raw request bytes needed by the provider's signature scheme.
2. Verify signature using the provider's official algorithm and constant-time comparison where applicable.
3. Validate timestamp/freshness and replay protections where supported.
4. Validate provider account/merchant and sandbox-vs-production environment.
5. Validate event ID, payment/order reference, booking reference, currency, and exact amount.
6. Persist a minimal webhook inbox record with unique (provider, provider_event_id) before acknowledging delivery.
7. Process the event transactionally and idempotently.
8. Reconcile against the provider API when the provider contract requires an authoritative status lookup.
9. Only after verification, invoke the server-only verified payment transition with the exact booking and amount.

Do not trust a redirect URL, client callback, screenshot, or client-side success response as payment proof.

## Suggested webhook inbox fields

- provider;
- provider event ID (unique within provider);
- event type;
- provider creation timestamp;
- received timestamp;
- raw-body digest (not necessarily the full body);
- signature verification result;
- provider transaction/order reference;
- internal payment intent/booking reference;
- amount and currency parsed from the verified payload;
- processing state, attempt count, processed timestamp, safe error code.

Store only the minimum payload needed for audit/replay and respect personal-data minimization. Never store card PAN, CVV, PIN, OTP, bank login, or unredacted payment credentials.

## State machine and out-of-order events

- Define an explicit payment state machine before writing provider code.
- Duplicate event IDs must be safe and return a successful acknowledgement after the original event is durably recorded.
- The same transaction reference cannot pay two bookings.
- A late pending event must not downgrade a verified paid state.
- Failed/expired events cannot mark a booking paid.
- Refund/chargeback events use separately authorized transitions and compensating ledger entries.
- Reconciliation jobs must detect payments present at the provider but absent internally, and vice versa.

## Required sandbox tests

- Valid signature and exact amount.
- Invalid signature.
- Stale/replayed timestamp.
- Duplicate event delivery.
- Same provider reference reused for another booking.
- Wrong merchant or environment.
- Wrong booking reference.
- Wrong currency.
- Amount above/below expected total.
- Out-of-order pending/failed/paid events.
- Retry after database timeout.
- Provider API status differs from webhook payload.

## Acceptance

A payment integration is not complete until sandbox tests pass, webhook replay is demonstrably idempotent, and the mobile client cannot mutate payment status. Keep real money movement disabled before that point.
