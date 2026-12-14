# Kerdo roadmap

The roadmap is ordered by dependency and risk. Status must be updated only from executable evidence.

## Milestone 0 — Repository and source baseline
- [ ] Import authoritative Flutter source from the Windows workspace.
- [x] Prepare GitHub collaboration instructions, security scanning, and backend design specifications while waiting for Codex.
- [x] Verify 10 scanner tests and full reachable Git-history scan in GitHub Actions.
- [x] Add and locally self-test a 5-case Flutter/Android/Supabase source-layout preflight; wire it into Flutter CI.
- [ ] Preserve local changes and history; do not overwrite without a clean backup.
- [ ] Confirm package name, app version, minimum/target SDK, dependencies, and migration order.
- [ ] Run baseline format, analyze, tests, and debug build.
- [ ] Record exact results and artifacts.

## Milestone 1 — Identity and provider trust
- [ ] Align implementation with docs/SUPABASE_AUTH_DATA_INTEGRATION.md.
- [ ] Supabase Auth sign-up/sign-in, session refresh, sign-out, password reset.
- [ ] Define customer/provider/admin role model.
- [ ] Provider onboarding and verification workflow.
- [ ] Enforce role transitions through trusted server-side logic.
- [ ] RLS tests for cross-user isolation and privilege escalation.

## Milestone 2 — Service catalog
- [ ] Provider-owned service listings and pricing.
- [ ] Category browsing, search, filters, availability, and detail.
- [ ] Server-authoritative listing visibility and ownership.
- [ ] Image upload/storage policy and validation.

## Milestone 3 — Booking and commission
- [x] Approve commission add-on rule: customer total = service price + 15% fee (server authoritative).
- [x] Add reference integer-IDR commission calculator and 9 unit tests for rounding, add-on behavior, invalid inputs, and BIGINT overflow.
- [ ] Implement database idempotency as described in docs/BOOKING_IDEMPOTENCY.md.
- [ ] Explicit pricing contract: base price, platform fee (15%), customer total, provider payable, rounding.
- [ ] Idempotent booking creation with a client request key and database uniqueness.
- [ ] Atomic validation of service availability and price snapshot.
- [ ] Booking state machine, cancellation/refund rules, and audit trail.
- [ ] Tests for replay, concurrency, price tampering, and unauthorized access.

## Milestone 4 — Payment and wallet
- [ ] Implement provider webhook contract in docs/PAYMENT_WEBHOOK_CONTRACT.md.
- [ ] Implement balanced immutable ledger per docs/WALLET_LEDGER.md.
- [ ] Select payment provider and sandbox.
- [ ] Backend creates payment intent/order; never trust amount from client alone.
- [ ] Verify webhook signature, event freshness/replay, merchant, reference, amount, and currency.
- [ ] Idempotent webhook processing and reconciliation.
- [ ] Immutable wallet ledger, transactional entries, and reconciliation tests.
- [ ] Keep real transfers/payouts disabled until compliance and provider requirements are met.

## Milestone 5 — Quality and release
- [ ] Complete customer and provider end-to-end flows.
- [ ] Accessibility, offline/error states, performance, and crash checks.
- [ ] Device/emulator installation and startup tests.
- [ ] Release build and secure signing outside source control.
- [ ] Privacy policy, terms, support, operational monitoring, backups, and incident response.
- [ ] Production readiness review and staged rollout.

## Definition of done

A milestone requires implementation, tests actually executed in an appropriate environment, reviewed security boundaries, and documentation. A mock or local-only feature is not production-ready.
