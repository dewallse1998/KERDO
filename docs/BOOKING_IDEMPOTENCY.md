# Booking idempotency design

Status: design specification. This document is not a migration and must be reconciled with the latest schema before implementation.

## Problem

A mobile request can succeed in the database while the response is lost due to a timeout, connection drop, app suspension, or retry. Retrying the same checkout must not create a second booking.

A disabled button in Flutter is not idempotency. The database boundary must enforce uniqueness.

## Request contract

- Client generates one unpredictable UUID idempotency key for one deliberate booking submission.
- The client reuses that exact key for retries of the same submission.
- The client generates a new key only when the user deliberately starts a new booking attempt.
- The key is scoped to the authenticated customer, not globally trusted as an identity.
- The client never supplies authoritative price, fee, provider verification, or payment state.

## Suggested schema

Prefer a dedicated private request table so existing bookings can be upgraded without forcing legacy rows to have a key immediately:

    create table public.booking_requests (
      customer_user_id uuid not null references auth.users(id) on delete cascade,
      idempotency_key uuid not null,
      request_fingerprint text not null,
      booking_id uuid unique references public.bookings(id) on delete restrict,
      created_at timestamptz not null default now(),
      primary key (customer_user_id, idempotency_key)
    );

This is a design sketch, not a ready-to-run migration. Confirm actual FK ownership and schema naming against the authoritative project before use.

The table must not be directly readable or writable by anon or authenticated. RLS should be enabled with no client policies, table privileges revoked, and access performed only inside a narrowly scoped trusted RPC.

## Transaction algorithm

Inside one database transaction:

1. Derive the customer from auth.uid(); never accept customer identity as an input.
2. Validate the key and normalize user inputs consistently.
3. Compute a deterministic request fingerprint from client-controlled intent only: service ID, UTC schedule instant, normalized address, and normalized notes.
4. Insert (customer_user_id, key, fingerprint) with ON CONFLICT DO NOTHING.
5. Select the matching row FOR UPDATE. The unique constraint serializes concurrent submissions for the same customer/key.
6. If the stored fingerprint differs, reject the request as an idempotency conflict.
7. If booking_id is already set, return that original booking ID. Do not re-price or create another booking.
8. Otherwise, re-read the active service, verified provider, category state, and authoritative price from the database; validate availability and schedule; calculate fee and total server-side.
9. Create the booking and booking event.
10. Store the resulting booking ID on the request row and return it.

The request row and booking must be written in the same transaction. If booking creation fails, the request reservation must roll back as well. Avoid a permanently committed processing row without an expiry/recovery design.

## Fingerprint rules

- Include all normalized fields that define the requested booking.
- Do not include a client-supplied price or fee; these are never trusted.
- Do not include a server-read service price in the request fingerprint. A retry after a lost response must return the original booking snapshot even if the provider changes the listing price later.
- Reusing the key with different schedule/address/notes/service must fail.
- Use canonical UTC formatting and a documented normalization rule to avoid accidental hash differences.

## Required tests

- First submission creates one booking.
- Same key + same payload returns the original booking ID.
- Same key + changed payload is rejected.
- Two concurrent same-key submissions create exactly one booking.
- A timeout followed by a retry returns the original booking.
- Same key under a different customer is a separate scope.
- Changing service price after the first booking does not rewrite the original snapshot.
- A failing insert rolls back the request reservation and booking atomically.
- RLS and grants prevent direct access to the request table.

## Acceptance

Idempotency is complete only after these tests pass against a disposable PostgreSQL/Supabase database, including the concurrency case. Unit tests around a mock store are not database proof.
