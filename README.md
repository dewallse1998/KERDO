# Kerdo

Kerdo is an Android-first marketplace for on-demand services. Customers discover services, place bookings, track fulfillment, and pay through a secure platform flow. Service providers publish their own service prices; the platform applies a 15% commission according to the product rules.

> **Project status:** foundation and coordination repository. This repository is currently being prepared for the application source and verified project documentation. Do not infer that a feature is implemented merely because it appears in the roadmap.

## Product principles

- Android-first customer and provider experience.
- Provider-managed service listings and prices.
- Transparent 15% platform commission.
- Booking, provider fulfillment, reviews, and transaction history.
- Supabase-backed identity and data, with server-enforced authorization.
- Payment status is only trusted after server-side provider verification.

## Repository map

- `AGENTS.md` — working rules for Codex and contributors.
- `docs/PROJECT_STATUS.md` — evidence-based status and blockers.
- `docs/ROADMAP.md` — prioritized delivery plan.
- `docs/ARCHITECTURE.md` — target architecture and boundaries.
- `docs/SECURITY_CHECKLIST.md` — security acceptance criteria.
- `docs/COMMISSION_MODEL.md` — approved 15% add-on commission model and rounding examples.
- `docs/BOOKING_IDEMPOTENCY.md` — database-level retry/concurrency design.
- `docs/PAYMENT_WEBHOOK_CONTRACT.md` — provider-neutral secure payment contract.
- `docs/WALLET_LEDGER.md` — immutable ledger and settlement design.
- `docs/SUPABASE_AUTH_DATA_INTEGRATION.md` — Auth-to-data repository integration plan.
- `docs/LEGACY_SNAPSHOT_AUDIT.md` — findings from the earlier v0.2.4+8 snapshot; revalidate after current source import.
- `docs/DATABASE_TESTING.md` — Supabase migration and RLS test plan.
- `docs/DECISIONS.md` — product decisions requiring owner input.
- `docs/CODEX_HANDOFF.md` — safe local Codex synchronization and handoff.
- `scripts/security_scan.py` — stdlib-only high-confidence secret scanner for the public workspace.
- `scripts/verify_flutter_project.py` — structural preflight for Flutter, Android, tests, and Supabase migrations.
- `scripts/commission_model.py` — reference implementation of approved IDR add-on commission math (test oracle only).
- `scripts/verify_flutter_project.py` — checks required Flutter, Android, test, and Supabase migration layout before CI SDK/build steps.
- `scripts/tests/test_security_scan.py` — regression tests for the scanner.
- `scripts/tests/test_commission_model.py` — commission rounding, add-on, and signed-BIGINT boundary tests.
- `.github/workflows/flutter-ci.yml` — repository hygiene and Flutter validation workflow.
- `.github/dependabot.yml` — weekly GitHub Actions and pub dependency update checks.

## Public workspace and security

This repository is intentionally **public** and dedicated to Kerdo development collaboration. All committed source and documentation are publicly visible. Never commit credentials, Supabase service-role keys, database passwords, payment/webhook secrets, private signing keys, production data, or local environment files. Use server-side environment secrets for private credentials. See `.gitignore` and `AGENTS.md`.

Until the app source is added and inspected in this repository, CI intentionally reports that Flutter source is not present rather than pretending application tests ran.
