# Booking idempotency and commission database foundation

Status: merged into `KERDO` as PR #14. On a clean local Supabase stack, both migrations applied, SQL lint reported no schema errors, and pgTAP passed 47/47 assertions. A separate CI test with 12 simultaneous authenticated PostgreSQL sessions confirmed that duplicate submissions with one customer/idempotency key create exactly one booking. See [database CI run 49284704869](https://github.com/dewallse1998/KERDO/actions/runs/49284704869). The schema is still isolated and not connected to the Windows Flutter app or hosted database.

## Data model

- `kerdo_service_listings`: service prices owned by verified providers. Active listings are public; providers can manage only their own listings.
- `kerdo_bookings`: authoritative booking record with an immutable service-price, 1,500-basis-point commission, platform-fee, and customer-total snapshot.
- `kerdo_private.booking_requests`: private customer-scoped idempotency reservation with a unique (customer, key) constraint, SHA-256 request fingerprint, and the original booking ID.

## Booking function

`public.kerdo_create_booking(...)` is the only client-authorized creation path. It derives the customer from `auth.uid()`, normalizes request intent, fingerprints the service/schedule/address/notes, serializes retries on the unique request row, rejects key reuse with changed intent, locks the listing while reading its price, verifies provider state, calculates the fee, writes the booking, and binds the booking ID to the idempotency key in one transaction.

```text
fee = floor((provider_price_idr * 1500 + 5000) / 10000)
customer_total = provider_price_idr + fee
```

Amounts use integer rupiah and nearest-rupiah half-up rounding. Check constraints independently verify the fee and total arithmetic. A retry returns the original booking snapshot even after the listing price changes.

## Scope and limitations

- This migration covers booking creation and price snapshot only. Availability capacity, cancellation, refund, provider acceptance, completion, and dispute transitions remain separate work.
- A real PostgreSQL concurrency test now starts 12 independent authenticated sessions behind a barrier, submits the same customer/key/payload, and verifies that every call returns the same booking ID and only one booking/request row exists. This proves the tested same-key race for this function in the local test environment; it does not prove availability-slot capacity or unrelated booking lifecycle transitions.
- No live payment intent, wallet posting, or payout behavior is included.
- All objects use `kerdo_` names to avoid collisions with the unavailable authoritative Windows schema.

## Validation

The accompanying pgTAP tests run against a disposable local Supabase stack through the repository's database CI workflow. CI also runs the multi-connection PostgreSQL concurrency test. The latest verified run passed the SQL lint, 47 pgTAP assertions across both migration files, and the 12-session race check. None of these tests modify a hosted or production database.
