# Supabase migration security review

Review date: 2026-12-14  
Reviewed branch baseline: `7c3e739c5d82a47d140ec624efb25c33d20215be`  
Scope: the two committed Supabase migrations and their pgTAP/concurrency tests in this repository.

## Reviewed files

- `supabase/migrations/20261214000100_kerdo_identity_provider_roles.sql`
- `supabase/migrations/20261214000200_kerdo_booking_idempotency_commission.sql`
- `supabase/tests/kerdo_identity_provider_roles.test.sql`
- `supabase/tests/kerdo_booking_idempotency.test.sql`
- `scripts/test_booking_idempotency_concurrency.py`
- `.github/workflows/supabase-db-tests.yml`

## Evidence from automated database CI

The database workflow for commit `ea16c8762502de1a431be767cb484f5ff50d5271` completed successfully in [GitHub Actions run 49284704869](https://github.com/dewallse1998/KERDO/actions/runs/49284704869).

- Both migrations were applied to a disposable local Supabase database.
- `supabase db lint --level error --fail-on error` completed successfully.
- pgTAP passed all 47 assertions (21 identity/provider assertions and 26 booking/commission assertions).
- The separate PostgreSQL concurrency check used 12 independent authenticated sessions with the same customer-scoped idempotency key. All calls returned one booking ID; one request row and one booking row were persisted with the expected Rp75.000 + Rp11.250 = Rp86.250 snapshot.

This evidence applies to the repository migrations and disposable CI database. It does not mean the migrations have been applied to a hosted or production Supabase project.

## Static security review

### Identity and provider verification

- `kerdo_private.user_roles` is in a non-public schema, has RLS enabled, and has no direct client table privileges.
- The role-check helper evaluates the current authenticated user's role; it does not accept a target user ID.
- Profile reads are scoped to the owner or an administrator. Client updates are limited to `display_name` and the owner row.
- Provider applications can be submitted only for the authenticated user. The insert grant excludes review/status columns, and the insert policy requires a pending, unreviewed application.
- Provider approval is performed through a narrowly scoped RPC that checks the caller's administrator role, locks the application row, rejects repeat review, and grants the provider role and verified-provider record in the same transaction.
- Provider-account reads are restricted to the owner or administrator.

### Service listings and bookings

- Public catalog reads are limited to active listings; owners can also read their own inactive listings.
- Listing creation and updates require ownership by the current user plus both the provider role and a verified-provider record.
- Authenticated clients have booking read access only for rows where they are the customer or assigned provider. Direct client booking writes are not granted.
- Booking creation is exposed through the server-owned RPC. It derives the customer from `auth.uid()`, reloads the listing owner and current price, rejects inactive/unverified/self-bookings, and calculates the fee and total on the server.
- Private idempotency rows have RLS enabled and direct client privileges revoked. The customer/key primary key serializes retries; the request fingerprint rejects a changed payload, while a successful retry returns the original booking and price snapshot.
- The inspected `SECURITY DEFINER` routines pin `search_path = ''` and qualify referenced objects.

No critical privilege-escalation or cross-customer data-access defect was identified in the inspected migration paths. This is a scoped static review, not a formal penetration test or a review of an unavailable Flutter client/hosted schema.

## Remaining blockers and explicit non-goals

1. The authoritative Windows Flutter source is not in the repository. No Dart/Flutter booking call, UI repository integration, or Dart/SQL rounding parity has been verified.
2. The booking table currently represents the initial `requested` state. Availability/capacity locking, the full state machine, cancellation, refunds, disputes, and provider completion/release rules remain unimplemented.
3. The `kerdo_` schema is an isolated namespaced foundation. It must be reconciled with the latest Windows source and a dedicated hosted development schema before app integration or deployment.
4. The first administrator must be provisioned by a trusted database operator. There is intentionally no client self-promotion path.
5. Payment-provider intents, signed webhooks, wallet ledger postings, and payout reconciliation are not implemented by these migrations. No live payment or wallet feature should be enabled on this evidence alone.

## Follow-up acceptance

Keep the related GitHub issues open until the current Windows source is imported, schema reconciliation is reviewed, app integration is implemented, and end-to-end tests pass against disposable development infrastructure. Do not mark hosted deployment or Flutter acceptance complete based on the CI results above.
