# Kerdo booking lifecycle

**Status: implementation added on branch `feat/booking-lifecycle-state-machine`; acceptance awaits CI and review.**

Migration: `supabase/migrations/20261214000300_kerdo_booking_lifecycle.sql`  
pgTAP: `supabase/tests/kerdo_booking_lifecycle.test.sql`

## Supported state transitions

Only the assigned, currently verified provider can advance a booking:

| Current state | Allowed next state | Meaning |
|---|---|---|
| `requested` | `accepted` | Provider accepts the request |
| `requested` | `rejected` | Provider cannot take the request |
| `accepted` | `in_progress` | Provider starts fulfillment |
| `in_progress` | `completed` | Provider marks fulfillment complete |

All other transitions are rejected. Repeating the current state is an idempotent no-op and does not append another event.

## Trust and audit model

- `public.kerdo_transition_booking(...)` derives the actor from `auth.uid()`; it does not accept an actor ID from the client.
- The database locks the booking row before validating and applying a transition.
- The caller must be both the assigned provider and a currently verified provider with the private provider role.
- Customers and unrelated providers cannot advance a booking.
- `public.kerdo_booking_events` records the initial request and every valid transition.
- Events can be read by the booking customer and assigned provider only. Client insert/update/delete privileges are revoked; the trigger and trusted RPC write events.
- Each transition updates `updated_at` and appends an event in the same transaction.

## Explicitly not decided or implemented

The following remain blocked on product/operational decisions and must not be inferred from this state machine:

- Customer/provider cancellation rights, cut-off times, fees, and refund treatment.
- Disputes, no-show handling, provider response deadlines, and support/admin overrides.
- Whether completion requires customer confirmation, a grace period, or automatic finalization.
- Review eligibility and payout release timing.
- Payment intent, provider webhooks, payment status transitions, wallet entries, or payouts.

The migration does not change payment state or move funds. Keep real payment and wallet operations disabled.

## Acceptance tests

The pgTAP suite covers initial event creation, customer/other-provider denial, assigned-provider authorization, accepted/in-progress/completed progression, provider rejection, invalid backward transitions, safe repeated requests, event visibility isolation, and event immutability. It is not accepted until the migration CI applies all migrations and the complete pgTAP plan passes on a disposable local Supabase database.
