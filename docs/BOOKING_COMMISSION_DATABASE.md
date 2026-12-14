# Booking idempotency and commission database foundation

Status: isolated, namespaced migration. This is not connected to the current Windows Flutter source and must be reconciled with its service and booking models before app integration.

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
- The Python concurrency oracle is not a substitute for concurrent PostgreSQL sessions. A database-level race test must still exercise two real connections before claiming concurrency acceptance.
- No live payment intent, wallet posting, or payout behavior is included.
- All objects use `kerdo_` names to avoid collisions with the unavailable authoritative Windows schema.

## Validation

The accompanying pgTAP tests run against a disposable local Supabase stack through the repository's database CI workflow. They do not modify any hosted or production database.
