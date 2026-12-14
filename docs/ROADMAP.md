# Kerdo roadmap

The roadmap is ordered by dependency and risk. Status is based on repository evidence, not plans or UI mockups.

## Milestone 0 — Repository and authoritative source

- [x] Establish the public collaboration repository, engineering guardrails, handoff instructions, and secret scanning.
- [x] Add Flutter source-presence guard and repository hygiene CI.
- [x] Add and test the Flutter/Android/Supabase structural preflight.
- [x] Merge current GitHub Actions dependency updates (#10–#12).
- [ ] Inspect and back up the existing Windows workspace, including Git status, branch, remotes, history, and untracked files.
- [ ] Import the authoritative Windows Flutter source without overwriting local work or importing secrets.
- [ ] Confirm package name, app version, minimum/target SDK, dependencies, Android project layout, and migration history.
- [ ] Run Flutter dependency resolution, format, analyze, Dart tests, debug APK build, and record the real results.

## Milestone 1 — Identity and provider trust

- [x] Add namespaced Supabase profile, private role, provider application, and verified-provider tables.
- [x] Prevent client role self-promotion and restrict provider approval to a trusted administrator RPC.
- [x] Validate the migration on disposable local Supabase: SQL lint clean and 21/21 pgTAP assertions.
- [x] Review the current provider-role migration's grants, RLS, SECURITY DEFINER search paths, and tests in `docs/SUPABASE_MIGRATION_SECURITY_REVIEW.md`.
- [ ] Reconcile the isolated `kerdo_` schema with the authoritative Windows app and hosted development schema.
- [ ] Connect real Flutter Supabase Auth, session lifecycle, profile, and provider onboarding.
- [ ] Test role boundaries through real authenticated app users and end-to-end flows.

## Milestone 2 — Service catalog

- [x] Add the namespaced service-listing foundation with verified-provider ownership and public-active/owner visibility rules.
- [ ] Connect real catalog/category/service reads and provider listing management to Flutter repositories.
- [ ] Add category browsing, search, filters, detail, and availability presentation.
- [ ] Define and implement image storage, upload policy, and validation.

## Milestone 3 — Booking and commission

- [x] Approve the 15% add-on commission rule: customer total = provider service price + platform fee.
- [x] Add integer-IDR fee calculation with nearest-rupiah half-up rounding and database overflow protection.
- [x] Add customer-scoped idempotency keys, request fingerprints, immutable price/fee/total snapshots, and the server-owned `kerdo_create_booking(...)` RPC.
- [x] Validate the two migrations on disposable local Supabase: SQL lint clean and 47/47 pgTAP assertions.
- [x] Verify the same-key race with 12 independent authenticated PostgreSQL sessions; exactly one booking ID was returned.
- [ ] Connect the actual Flutter booking flow to `kerdo_create_booking` and prove Dart/SQL display-calculation parity.
- [ ] Add capacity/availability-slot locking and transactional reservation.
- [x] Verify provider-only booking lifecycle migration in disposable Supabase CI (requested → accepted/rejected → in_progress → completed), with append-only event history and 33 pgTAP assertions. Cancellation, refund, dispute, and payment transitions remain owner/provider-policy gated.
- [ ] Verify the complete booking journey and adversarial client inputs through the real app.

## Milestone 4 — Payment and wallet

- [ ] Select the initial payment provider and sandbox methods.
- [x] Add a local-only in-memory mock payment/webhook test harness; its 19 focused tests passed as part of 63 Python repository tests in GitHub Actions. It cannot represent production payment.
- [ ] Implement a selected provider's official sandbox adapter and server-only intent/webhook integration.
- [ ] Create payment intents from server-owned booking totals; do not trust client amount or paid state.
- [ ] Implement provider-specific raw-body signature verification, merchant/environment/reference/amount/currency reconciliation, replay protection, and webhook inbox after provider selection.
- [ ] Test duplicate, invalid, stale, wrong-amount, wrong-currency, and out-of-order events in sandbox.
- [ ] Implement immutable double-entry ledger postings and reconciliation only after payment and payout rules are approved.
- [ ] Keep real transfers and withdrawals disabled until provider, compliance, and operational approval are complete.

## Milestone 5 — Quality and release

- [ ] Complete customer and provider end-to-end flows.
- [ ] Add accessibility, offline/error states, performance, and crash checks.
- [ ] Validate Android install/startup on a device or emulator.
- [ ] Create and secure release signing outside source control.
- [ ] Complete privacy policy, terms, support, monitoring, backups, and incident response.
- [ ] Complete production readiness review and staged rollout.

## Definition of done

A milestone requires implementation, tests actually executed in an appropriate environment, reviewed security boundaries, and synchronized documentation. A mock, reference model, local-only feature, or CI job with app steps skipped is not production-ready.
