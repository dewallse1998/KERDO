# Kerdo

Kerdo is an Android-first marketplace for on-demand services. Customers discover services, place bookings, track fulfillment, and pay through a secure platform flow. Service providers publish their own service prices; the platform applies a 15% commission according to the approved product rule.

> **Project status:** this branch contains a substantial Flutter application candidate (`pubspec.yaml`, `lib/`, and Android Gradle scaffold) with CI validation. It has **not** been verified as the latest/authoritative copy from the owner's Windows workspace. The default branch `KERDO` still does not contain the app source. Hosted Supabase, live Midtrans sandbox, device QA, and production deployment remain unverified. Do not treat a branch candidate or green CI as proof of those external integrations.

## Product principles

- Android-first customer and provider experience.
- Provider-managed service listings and prices.
- Transparent 15% platform fee added on top of provider base price.
- Booking, provider fulfillment, reviews, and transaction history.
- Supabase-backed identity and data, with server-enforced authorization.
- Payment status is trusted only after server-side provider verification.

## Repository map

- `AGENTS.md` — engineering rules and safe collaboration workflow.
- `docs/PROJECT_STATUS.md` — evidence-based status, verified CI, and blockers.
- `docs/ROADMAP.md` — prioritized delivery plan.
- `docs/ARCHITECTURE.md` — target architecture and trust boundaries.
- `docs/SECURITY_CHECKLIST.md` — security acceptance criteria.
- `docs/SUPABASE_MIGRATION_SECURITY_REVIEW.md` — scoped static review of the two current migrations.
- `docs/SUPABASE_PROVIDER_ROLES.md` — isolated identity/RLS and trusted provider-approval foundation.
- `docs/BOOKING_IDEMPOTENCY.md` — implemented booking retry/concurrency contract and remaining client work.
- `docs/BOOKING_COMMISSION_DATABASE.md` — tested booking and immutable 15% commission migration.
- `docs/BOOKING_LIFECYCLE.md` — provider-authorized booking state transitions and append-only event audit.
- `docs/COMMISSION_MODEL.md` — approved IDR add-on commission rule and rounding examples.
- `docs/PAYMENT_WEBHOOK_CONTRACT.md` — provider-neutral payment and webhook requirements; no provider is connected.
- `docs/PAYMENT_SANDBOX.md` — local-only mock webhook harness boundaries and provider integration requirements.
- `docs/WALLET_LEDGER.md` — immutable ledger and settlement design; not implemented.
- `docs/SUPABASE_AUTH_DATA_INTEGRATION.md` — Auth-to-data repository integration plan; revalidate against imported source.
- `docs/DOMAIN_REFERENCE_MODELS.md` — boundaries of executable domain test oracles.
- `docs/LEGACY_SNAPSHOT_AUDIT.md` — historical v0.2.4+8 findings; not authoritative for the Windows workspace.
- `docs/DATABASE_TESTING.md` — disposable Supabase migration and RLS test workflow.
- `docs/DECISIONS.md` — product decisions still requiring owner input.
- `docs/CODEX_HANDOFF.md` — safe Windows Codex synchronization instructions.
- `scripts/security_scan.py` — standard-library secret scanner for the public repository.
- `scripts/verify_flutter_project.py` — structural preflight for Flutter, Android, tests, and Supabase migrations.
- `scripts/commission_model.py` — commission calculator used as a reference test oracle, not the production checkout path.
- `scripts/domain_invariants.py` — storage-agnostic reference tests, not production integrations.
- `scripts/test_booking_idempotency_concurrency.py` — 12-session PostgreSQL race test used by Supabase CI.
- `scripts/payment_sandbox.py` — local-only in-memory mock payment/webhook verifier (test harness only).
- `docs/PAYMENT_SANDBOX.md` — mock sandbox limits and the requirements for a selected provider's real integration.
- `scripts/tests/` — repository maintenance and domain regression tests.
- `.github/workflows/flutter-ci.yml` — repository hygiene plus conditional Flutter validation.
- `.github/workflows/supabase-db-tests.yml` — local Supabase migration, pgTAP, and concurrency CI.
- `.github/dependabot.yml` — weekly GitHub Actions and Flutter dependency update checks.

## Verified repository foundations

The following were validated on a disposable local Supabase database, not a hosted or production database:

- Provider-role/RLS migration and trusted provider approval: 21 pgTAP assertions.
- Booking idempotency and commission migration: 47 pgTAP assertions across both migrations, clean SQL lint, and 12 concurrent authenticated PostgreSQL sessions returning one booking ID.
- CI workflow after merge: [Flutter/repository CI](https://github.com/dewallse1998/KERDO/actions/runs/49294830576) and [Supabase database CI](https://github.com/dewallse1998/KERDO/actions/runs/49294830740).

The default branch `KERDO` still has no root `pubspec.yaml`, so its Flutter-specific steps skip. PR #23's candidate branch contains the Flutter project and is separately validated by Flutter CI; its latest run must be green through the Android debug APK step before it is treated as build-verified. A repository-hygiene pass or database CI pass is not an Android build or Flutter test pass.

## Public workspace and security

This repository is intentionally **public** for Kerdo development collaboration. All committed source and documentation are publicly visible. Never commit credentials, Supabase service-role keys, database passwords, payment/webhook secrets, private signing keys, production data, or local environment files. Keep private credentials in server-side environment secrets. See `.gitignore`, `AGENTS.md`, and `SECURITY.md`.

Booking lifecycle PR #17 adds provider-only state transitions and append-only event history. [Database CI](https://github.com/dewallse1998/KERDO/actions/runs/49297488333) passed the migration sequence, SQL lint, pgTAP, and 12-session concurrency verification. This is not connected to Flutter or a hosted database.

The namespaced `kerdo_` database foundation must be reconciled with the authoritative Windows app and a dedicated hosted development schema before app integration or deployment. Real payment and wallet features remain disabled until their provider, operating rules, and server-side verification are implemented.
