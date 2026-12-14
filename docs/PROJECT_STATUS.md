# Kerdo project status

Last updated: 2026-12-14

## Repository status

This repository was empty when first inspected through the GitHub connector. The initial commit establishes project instructions, documentation, and CI. The Flutter application source has not yet been imported into this repository.

## Verified in this repository
- [x] Public workspace intent documented; repository remains public by owner decision.

- [x] Repository access confirmed for `dewallse1998/KERDO`.
- [x] Initial documentation and engineering guardrails committed.
- [x] Flutter CI workflow added with a source-presence guard.
- [ ] Flutter application source imported and audited.
- [ ] CI run completed against actual app source.

## Previously reported local Codex results (not independently verified here)

The project owner previously shared Codex reports stating:
- A universal debug APK was built (176,605,438 bytes).
- An ARM64 debug APK was built (84,794,190 bytes).
- APK debug signature verification passed.
- 18 Flutter tests passed in an earlier task.
- Installation/startup tests were blocked because no emulator/device was connected.
- Supabase hosted development was not configured.
- Local migration/pgTAP runtime execution was blocked by missing Supabase CLI, Docker/Podman, PostgreSQL, and WSL.
- Payment and wallet flows remained disabled; a real provider/webhook had not been selected/configured.
- A prior audit reported potential duplicate-booking risk without an idempotency boundary and an untrusted provider-role promotion path.

These are historical owner-supplied reports, not evidence of the current contents of this repository. Re-run checks after importing the source. Do not state these tests or security properties as currently verified.

## Repository and automation verification

- The repository is **public by owner instruction** and is intentionally dedicated as the assistant/Codex collaboration workspace for Kerdo. Public visibility is not a blocker. Do not commit secrets, signing keys, production data, or private credentials.
- Nine open GitHub issues track source import, CI baseline, Supabase/RLS, booking/commission, payment/webhook, safe Windows Codex synchronization, legacy snapshot audit, real Supabase data repositories, and wallet ledger.
- GitHub Actions workflow `Flutter CI` is enabled on branch `KERDO` and pull requests.
- Latest completed verification: [GitHub Actions run 49271514724](https://github.com/dewallse1998/KERDO/actions/runs/49271514724) completed successfully. The repository hygiene job ran 24 Python unit tests (10 scanner, 9 commission, and 5 Flutter project-preflight tests; all passed), scanned current files and reachable Git history with no configured high-confidence findings, and compiled maintenance scripts successfully.
- Flutter structural preflight, SDK setup, dependency install, format, analyze, app tests, APK build, and artifact upload remain **skipped** because root `pubspec.yaml` is not present. This is a repository hygiene pass only, not a Flutter test pass.
- The latest checked tree still contains documentation, workflow files, and repository maintenance scripts; the authoritative Windows Flutter source has not been synced to this repository.
- A static audit of the earlier v0.2.4+8 archive is recorded in `docs/LEGACY_SNAPSHOT_AUDIT.md`. It flags missing booking idempotency, no wallet ledger schema, Auth not yet connected to app data repositories, and payment webhook backend still absent in that old snapshot. These findings must be revalidated against the latest Windows source before code changes.
- Added implementation specifications for approved commission math, booking idempotency, Supabase Auth/data repositories, webhook verification, and wallet ledger. These are design documents, not implemented app/backend features.
- Added an executable reference commission calculator with 9 unit tests; the tests validate the documented examples, add-on interpretation, half-up rounding, invalid inputs, and signed-BIGINT boundaries. These 9 tests pass in GitHub Actions. This reference model is not yet wired into the Flutter app or production database.
- Added a Flutter project-structure preflight (5 tests) to fail early if pubspec, app entry point, Android manifest, Dart tests, or Supabase migrations are absent. Local self-tests pass; CI execution is pending the latest commit run.
- The repository security scanner checks configured high-confidence private-key and common GitHub/GitLab/AWS/Slack/npm/PyPI/Google/Stripe/Supabase token patterns, scans current files and reachable Git-history blobs, skips large/binary/generated files, and never prints detected values. It is not a guarantee against every possible secret and does not replace GitHub secret scanning or credential rotation.
- Some earlier workflow runs were cancelled during sequential documentation commits; they are not validation results.

## Current blockers

1. Import the latest authoritative Flutter project source from the developer's Windows workspace.
2. Reconcile source version, migrations, tests, and documentation before making app-level changes.
3. Configure a dedicated Supabase development project and verify project reference/credentials without exposing secrets.
4. Choose a payment provider and obtain sandbox credentials to implement and test provider-specific webhook verification.
5. Connect an Android device/emulator for install and startup validation.
6. Create and securely store a release signing key outside Git; do not commit it.

## Next actions

1. Import source and audit its git history/status.
2. Run Flutter CI and fix verified failures.
3. Review schema migrations, RLS, role promotion, booking idempotency, and wallet ledger invariants.
4. Execute database tests against a disposable Supabase environment.
5. Implement sandbox payment and webhook replay protection after provider selection.
6. Validate Android install/startup and produce a release candidate only after signing is securely configured.
