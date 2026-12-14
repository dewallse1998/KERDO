# Kerdo project status

Last updated: 2026-12-14

## Repository status

The repository currently contains coordination/documentation, CI workflows, and test/reference scripts only. The authoritative Flutter application source from the Windows workspace has not yet been imported. Do not import the historical v0.2.4+8 archive as a replacement for the current local source.

## Verified in this repository

- [x] Public workspace intent documented; repository remains public by owner decision.
- [x] Repository access confirmed for dewallse1998/KERDO.
- [x] Engineering guardrails, architecture, security, and handoff documentation committed.
- [x] Flutter CI workflow added with an explicit source-presence guard.
- [x] Dependabot PRs #10, #11, and #12 merged after their rebased CI checks passed (checkout v7, setup-python v7, and upload-artifact v7).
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
- Local migration/pgTAP runtime execution was blocked because Supabase CLI, Docker/Podman, PostgreSQL, and WSL were unavailable.
- Payment and wallet flows remained disabled; a real provider/webhook had not been selected/configured.
- A prior audit reported potential duplicate-booking risk without an idempotency boundary and an untrusted provider-role promotion path.

These are historical owner-supplied reports, not evidence of the current contents of this repository. Re-run checks after importing the latest source. Do not state these tests or security properties as currently verified.

## Repository and automation verification

- The repository is **public by owner instruction** and is intentionally dedicated as the assistant/Codex collaboration workspace for Kerdo. Public visibility is not a blocker. Do not commit secrets, signing keys, production data, or private credentials.
- Nine open GitHub issues track source import, CI baseline, Supabase/RLS, booking/commission, payment/webhook, safe Windows Codex synchronization, legacy snapshot audit, real Supabase data repositories, and wallet ledger.
- GitHub Actions workflow Flutter CI runs repository hygiene and conditionally runs Flutter validation only when root pubspec.yaml exists.
- Dependabot updates for actions/checkout, actions/setup-python, and actions/upload-artifact were reviewed and merged as PRs #10-#12 after their rebased CI checks passed.
- Before adding the domain reference module, the CI repository-hygiene job passed 24 tests (10 security-scanner, 9 commission-model, and 5 Flutter structural-preflight tests) and scanned the working tree plus reachable Git history without configured high-confidence findings. The PR validation runs for the rebased dependency updates also passed.
- Added 20 new domain reference tests locally. They cover provider onboarding/approval authority, customer-scoped booking retry semantics and changed-payload conflicts, concurrent same-key calls in the in-memory oracle, and balanced/idempotent ledger posting. The CI run for this exact new commit is pending; update this section after inspecting its completed workflow result.
- The reference helpers in scripts/domain_invariants.py are storage-agnostic test oracles only. They are not connected to Flutter, Supabase, PostgreSQL, payment webhooks, or production wallets.
- Flutter structural preflight, Flutter SDK setup, dependency install, format, analyze, Dart tests, APK build, and artifact upload remain skipped because root pubspec.yaml is absent. A successful repository-hygiene run is not a Flutter application CI pass.
- The authoritative Windows Flutter source has not been synced to this repository.
- A static audit of the earlier v0.2.4+8 archive is recorded in docs/LEGACY_SNAPSHOT_AUDIT.md. Its findings must be revalidated against the latest Windows source before app-level code changes.
- The commission calculator, booking idempotency design, Supabase Auth/data integration plan, webhook contract, wallet ledger design, and domain reference tests are implementation aids, not production backend features.
- The repository security scanner checks configured high-confidence private-key and common GitHub/GitLab/AWS/Slack/npm/PyPI/Google/Stripe/Supabase token patterns, scans current files and reachable Git-history blobs, skips large/binary/generated files, and never prints detected values. It is not a guarantee against every possible secret and does not replace GitHub secret scanning or credential rotation.

## Current blockers

1. Import the latest authoritative Flutter project source from the developer's Windows workspace.
2. Reconcile source version, migrations, tests, and documentation before making app-level changes.
3. Configure a dedicated Supabase development project and verify project reference/credentials without exposing secrets.
4. Choose a payment provider and obtain sandbox credentials to implement and test provider-specific webhook verification.
5. Execute database tests against a disposable Supabase/PostgreSQL environment.
6. Connect an Android device/emulator for install and startup validation.
7. Create and securely store a release signing key outside Git; do not commit it.

## Next actions

1. Synchronize the latest Windows Flutter source safely; preserve uncommitted work and scan before pushing.
2. Reconcile the imported app structure, source version, Supabase schema/migrations, and previous audit findings.
3. Implement Supabase Auth-to-data repositories and server-owned provider verification/RLS against the actual schema.
4. Add database-level booking idempotency and server-side commission snapshots; prove concurrency behavior against PostgreSQL.
5. Select a payment provider, implement sandbox intents and signed/idempotent webhooks, then connect a transactional ledger.
6. Run Flutter and database CI against non-production environments; validate Android install/startup before release work.
