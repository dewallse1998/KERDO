# Kerdo engineering instructions

## Mission and roles

Build Kerdo into a secure, usable Android-first service marketplace. The product owner is not expected to make routine engineering decisions. Make reversible, evidence-based technical decisions autonomously; escalate only for missing account credentials, paid services, destructive actions, signing-key custody, or ambiguous business rules.

## Repository truth

- The owner intentionally designated this repository as a **public workspace for Kerdo development**. Keep it public unless the owner explicitly changes that decision. Never commit credentials, service-role keys, payment/webhook secrets, signing private keys, real user data, or private operational information. Public visibility is intentional; secret hygiene remains mandatory.

- Inspect the current branch, git status, source tree, recent commits, and existing documentation before editing.
- This repository may initially contain only project coordination files. Do not assume the actual Flutter app has been imported.
- Do not replace or recreate application code based on guesses. When app source is missing, prepare infrastructure and clearly record that app-level tests were not run.
- Treat Codex task notes and screenshots as reports, not runtime proof. Verify files and commands directly.

## Product rules

- Android-first marketplace for services (not ride hailing).
- Providers set the base service price.
- Platform commission is 15%. Customer total, provider payable, platform fee, rounding, cancellation, refunds, and taxes must be explicitly represented; do not silently invent tax or refund policy.
- A booking is not paid until a trusted backend verifies the payment provider's webhook/signature and reconciles the exact order, amount, currency, merchant, and reference.

## Architecture and security

- Flutter client must use public/publishable Supabase configuration only.
- Never ship Supabase `service_role`, database passwords, payment API secrets, webhook secrets, or private Android signing keys in the app or repository.
- Enforce authorization in Postgres RLS and trusted server-side functions, not by hiding UI controls.
- A user must not promote their own profile to provider/admin using client-controlled metadata.
- Booking creation must be idempotent and guarded against duplicate requests at the database boundary.
- Wallet balances must be ledger-derived or transactionally maintained with immutable ledger entries; client code must never directly set balances.
- Verify payment webhooks server-side, enforce signature verification and replay/idempotency controls, and reconcile merchant, transaction reference, currency, amount, and booking.
- Use least privilege, input validation, transaction boundaries, auditability, and safe error responses.
- Do not run destructive or production migrations without explicit approval and a verified backup.

## Workflow

1. Audit before changes.
2. Make one focused change set at a time.
3. Add or update tests for every meaningful behavior.
4. Run format, analyze, unit tests, SQL tests, and build checks when the required source/tooling exists.
5. Report exact command results. Never say a test passed if it was skipped or couldn't run.
6. Keep documentation synchronized with actual implementation.
7. Prefer pull requests for material source changes; do not force-push or rewrite history.

## Local verification commands

For a Flutter app (only when `pubspec.yaml` exists):
- `python scripts/verify_flutter_project.py .`
- `flutter pub get`
- `dart format --output=none --set-exit-if-changed .`
- `flutter analyze`
- `flutter test`
- `flutter build apk --debug`

For Supabase (only in a disposable local/test project):
- `supabase db reset`
- Run pgTAP / SQL security tests.
- Inspect RLS policies and role escalation paths.

## Completion criteria

A feature is complete only when implementation, authorization, error handling, automated tests, and documentation are verified. UI-only prototypes, in-memory demo flows, static SQL review, debug APK compilation, and mocks must be labeled accurately and must not be presented as production functionality.
