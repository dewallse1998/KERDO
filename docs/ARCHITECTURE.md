# Kerdo target architecture

This is a target design, not a claim that all components currently exist.

## Components

- **Flutter Android client:** presentation, local input validation, Supabase public client configuration, and authenticated API calls.
- **Supabase Auth:** identity and session management.
- **Postgres:** authoritative users/profiles, provider verification state, service catalog, bookings, payment records, wallet ledger, reviews, and audit data.
- **RLS:** row-level access enforcement for user-owned and provider-owned records.
- **Trusted backend / Edge Functions:** privileged transitions, booking idempotency, payment intent creation, webhook verification, wallet postings, reconciliation, and admin operations.
- **Payment provider:** sandbox first; production credentials remain server-side.

## Trust boundaries

1. Mobile client is untrusted. Never accept client claims of role, payment success, wallet balance, or authoritative price.
2. Postgres RLS is mandatory for exposed tables.
3. Elevated keys run only in trusted server environments.
4. Webhook requests must be authenticated, replay-safe, and idempotent.
5. Financial events must be recorded as immutable ledger entries and reconciled to provider events.

## Core invariants

- Provider identity and verification are distinct from ordinary user registration.
- Only trusted processes can approve provider verification or grant privileged roles.
- A booking has a stable idempotency key and immutable price snapshot.
- Commission calculation uses integer minor currency units (for IDR, integer rupiah) and a documented rounding rule.
- Payment state transitions are server-owned and derived from verified provider events.
- Wallet entries are append-only; corrections use compensating entries rather than edits/deletes.
- Every state-changing financial operation is auditable.

## Suggested domain boundaries

- Identity and profiles.
- Provider onboarding and verification.
- Catalog and availability.
- Booking and pricing.
- Payment and webhook inbox.
- Wallet ledger and reconciliation.
- Reviews and support.
- Administration and audit.

## Open product decisions

Do not invent these silently; document a recommended default and request owner input when implementation depends on them:
- Whether 15% commission is added to the provider's base price or deducted from it.
- Rounding and currency formatting policy.
- Cancellation, refund, dispute, and payout rules.
- Provider verification evidence and approval process.
- Payment provider and supported payment methods.
