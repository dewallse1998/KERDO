# Kerdo project status

Last updated: 2026-12-14

## Repository status

The repository currently contains coordination/documentation, CI workflows, and test/reference scripts only. The authoritative Flutter application source from the Windows workspace has not yet been imported. Do not import the historical v0.2.4+8 archive as a replacement for the current local source.

## Latest repository verification (2026-12-14)

- The repository default branch is named `KERDO` (not `main`). Latest verified head: `b696ea9cb0dd921f353e477ca558c4839a7eb06b`.
- A recursive tree audit of that head found 55 entries and confirmed that the authoritative app is still absent: no root `pubspec.yaml`, `lib/main.dart`, `android/app/src/main/AndroidManifest.xml`, Dart test tree, or imported Flutter project.
- [Flutter CI run 49299169648](https://github.com/dewallse1998/KERDO/actions/runs/49299169648) completed successfully for repository hygiene and secret scanning. Its app job detected the missing `pubspec.yaml`; structural preflight, Flutter setup, dependency resolution, formatting, analysis, Dart tests, debug APK build, and artifact upload were skipped. This is not a Flutter app validation pass.
- [Supabase database CI run 49299169651](https://github.com/dewallse1998/KERDO/actions/runs/49299169651) completed successfully: local Supabase startup, SQL lint, database tests, and the 12-session booking-idempotency concurrency check all ran and passed.
- The repository currently has 8 open issues and no open pull requests. The outstanding source-import and app-integration work remains gated on the authoritative Windows project becoming available in GitHub or as an uploaded archive.

## Progress report (2026-12-15)

This is a planning estimate, not a measured code-completion metric. It weights the delivery stages of the intended Android product and gives credit only for work evidenced in this repository.

| Delivery area | Weight | Estimated completion | Evidence / remaining work |
|---|---:|---:|---|
| Repository, architecture, CI and security guardrails | 15% | 90% | Documentation, scanner, CI workflows and handoff controls exist; continue maintenance and review. |
| Supabase database foundations | 20% | 85% | Provider-role/RLS foundation, booking idempotency, 15% commission snapshot and provider lifecycle tested in disposable CI; still needs reconciliation with the real app and hosted development schema. |
| Authoritative Flutter app and customer/provider UI | 25% | 0% | No authoritative Flutter source is present in this repository. |
| Flutter-to-Supabase Auth/catalog/profile/booking integration | 15% | 0% | App repositories and actual RLS integration cannot be implemented safely without the source and schema reconciliation. |
| Payments, wallet and payout | 15% | 10% | Local in-memory mock webhook harness only; no selected provider, real sandbox adapter, production webhook, ledger or payout. |
| Android QA and release readiness | 10% | 0% | No current app CI build, device/emulator test, release signing or install/startup evidence. |
| **Overall weighted estimate** | **100%** | **32%** | Backend and repository foundations only; not a usable or release-ready Android app. |

The 32% estimate is calculated from the stage weights multiplied by the estimated completion in each stage (15%×90% + 20%×85% + 15%×10%). It should not be interpreted as 32% of screens, features, or production readiness. The user-facing Android application and its Flutter validation remain unverified and effectively at 0% in this repository.

### Latest PR and CI evidence (2026-12-15)

- PR #19 merged into `KERDO` as `46c13415f6521844babe769a59a3bfc315b00fe9`: [PR #19](https://github.com/dewallse1998/KERDO/pull/19).
- [Flutter CI run 49301619780](https://github.com/dewallse1998/KERDO/actions/runs/49301619780) passed repository security hygiene. The Flutter job was marked successful because its source guard worked, but project preflight, Flutter setup, pub get, format, analyze, Dart tests, APK build and artifact upload were skipped.
- [Supabase database CI run 49301619700](https://github.com/dewallse1998/KERDO/actions/runs/49301619700) passed the migrations and pgTAP job.
- The repository remains at 8 open issues. Source import, Flutter CI baseline, RLS reconciliation, Flutter booking integration, selected-provider payment/webhook, Auth/data repositories and wallet/payout remain open.
- Latest verified default-branch head at the time of this report: `46c13415f6521844babe769a59a3bfc315b00fe9`.

## Verified in this repository

- [x] Public workspace intent documented; repository remains public by owner decision.
- [x] Repository access confirmed for dewallse1998/KERDO.
- [x] Engineering guardrails, architecture, security, and handoff documentation committed.
- [x] Flutter CI workflow added with an explicit source-presence guard.
- [x] Dependabot PRs #10, #11, and #12 merged after their rebased CI checks passed (checkout v7, setup-python v7, and upload-artifact v7).
- [x] Domain reference models and 20 associated tests added for provider verification, booking idempotency, and ledger posting invariants.
- [ ] Flutter application source imported and audited.
- [x] Local mock payment sandbox/webhook harness added; 19 payment-specific tests passed as part of 63 Python repository tests in [Flutter/repository CI run 49298583487](https://github.com/dewallse1998/KERDO/actions/runs/49298583487). It is in-memory only and is not connected to a gateway, Supabase payment tables, Flutter, or real money.
- [x] Provider-authorized booking lifecycle migration and 33 pgTAP assertions passed in disposable Supabase CI; concurrency test passed with 12 sessions returning one booking ID.
- [x] Booking idempotency and commission migration independently validated in disposable Supabase CI: SQL lint clean, 47/47 pgTAP assertions, and a 12-session PostgreSQL concurrency test.
- [x] Isolated Supabase identity/provider-role migration added and validated on a clean local stack.
- [x] Scoped static review of the provider-role and booking migrations recorded in `docs/SUPABASE_MIGRATION_SECURITY_REVIEW.md` (not a hosted-schema or Flutter integration audit).
- [ ] Supabase identity/provider-role migration reconciled against the authoritative Windows and hosted schemas.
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
- Eight active GitHub issues now track the remaining Windows source import/synchronization, app CI baseline, hosted-schema/RLS reconciliation, Flutter booking integration and lifecycle, payment sandbox/webhooks, Supabase app repositories, and the deferred wallet ledger. The completed historical v0.2.4+8 audit was archived in closed issue #7; its findings remain in `docs/LEGACY_SNAPSHOT_AUDIT.md`.
- GitHub Actions Flutter CI runs repository hygiene and conditionally runs Flutter validation only when root `pubspec.yaml` exists. The skip-summary shell quoting was fixed in PR #15.
- Dependabot updates for actions/checkout, actions/setup-python, and actions/upload-artifact were reviewed and merged as PRs #10-#12 after their rebased CI checks passed.
- Verified domain-model commit: [GitHub Actions run 49276061335](https://github.com/dewallse1998/KERDO/actions/runs/49276061335) completed successfully. The repository-hygiene job ran **44 Python unit tests** (10 security-scanner, 9 commission-model, 5 Flutter structural-preflight, and 20 domain-invariant tests); all passed. The scanner checked the working tree and reachable Git history with no configured high-confidence findings, and maintenance scripts compiled successfully.
- The same workflow run completed its Flutter job, but the project-structure preflight, Flutter SDK setup, dependency install, format, analyze, Dart tests, APK build, and artifact upload steps were all **skipped** because root pubspec.yaml is absent. This is not a Flutter application CI pass or APK build.
- The new reference helpers in scripts/domain_invariants.py are storage-agnostic test oracles only. They are not connected to Flutter, Supabase, PostgreSQL, payment webhooks, or production wallets.
- The authoritative Windows Flutter source has not been synced to this repository. Issue #6 contains the precise read-only PowerShell checks needed to inspect the existing Windows workspace before a safe import.
- A static audit of the earlier v0.2.4+8 archive is recorded in docs/LEGACY_SNAPSHOT_AUDIT.md. Its findings must be revalidated against the latest Windows source before app-level code changes.
- The commission calculator and domain reference helpers are implementation aids. The provider-role and booking migrations are isolated, tested database foundations, but are not connected to the Flutter app or deployed to a hosted database. The payment webhook contract and wallet ledger design remain specifications.
- The repository security scanner checks configured high-confidence private-key and common GitHub/GitLab/AWS/Slack/npm/PyPI/Google/Stripe/Supabase token patterns, scans current files and reachable Git-history blobs, skips large/binary/generated files, and never prints detected values. It is not a guarantee against every possible secret and does not replace GitHub secret scanning or credential rotation.
- PR #15 merged as commit `c262099c985362705816dd0a0c964164b8f5b846`: it added the scoped Supabase migration security review, aligned this status document with the tested booking foundation, and fixed a shell-quoting issue in the Flutter CI summary.
- Post-merge verification on that exact commit: [Flutter/repository CI run 49294830576](https://github.com/dewallse1998/KERDO/actions/runs/49294830576) passed repository hygiene; Flutter analyze/test/build remained skipped because root `pubspec.yaml` is absent. [Supabase database CI run 49294830740](https://github.com/dewallse1998/KERDO/actions/runs/49294830740) passed the migration, SQL lint, pgTAP, and PostgreSQL concurrency jobs.

## Supabase provider-role foundation (merged)

- PR #13 was merged into `KERDO` as commit `4168f2321c9ff98a3f97882e37bb30a42f99f6b3`.
- The isolated migration introduces `kerdo_profiles`, private `kerdo_private.user_roles`, `kerdo_provider_applications`, and `kerdo_provider_accounts`. Client role self-promotion is blocked; only the trusted administrator RPC can approve provider status.
- Verified on a clean local Supabase stack in [database CI run 49281816032](https://github.com/dewallse1998/KERDO/actions/runs/49281816032): migration applied, `supabase db lint --level error --fail-on error` reported no schema errors, and pgTAP passed 21/21 assertions.
- [Flutter CI run 49281816048](https://github.com/dewallse1998/KERDO/actions/runs/49281816048) passed repository hygiene and secret scanning; Flutter application checks were skipped because the authoritative Flutter source is still absent.
- This merge adds schema files to the repository only. No hosted or production Supabase database was changed. Reconcile the prefixed schema with the authoritative Windows source and hosted development schema before deployment or app integration.

## Booking idempotency and commission foundation (merged)

- PR #14 merged into `KERDO` as commit `ea16c8762502de1a431be767cb484f5ff50d5271`.
- Adds `kerdo_service_listings`, `kerdo_bookings`, private `kerdo_private.booking_requests`, and `kerdo_create_booking(...)`. Booking creation is server-owned; customer-scoped idempotency keys reject changed request payloads, and each booking keeps an immutable provider-price/15% commission/customer-total snapshot.
- Verified on a clean local Supabase stack in [database CI run 49284704869](https://github.com/dewallse1998/KERDO/actions/runs/49284704869): both migrations applied, SQL lint reported no schema errors, and pgTAP passed 47/47 assertions.
- The same run executed a real PostgreSQL concurrency check: 12 independent authenticated sessions using the same key returned one booking ID and one Rp75.000 + Rp11.250 = Rp86.250 snapshot.
- [Flutter CI run 49284704757](https://github.com/dewallse1998/KERDO/actions/runs/49284704757) passed repository hygiene/security checks; Flutter app-specific steps were skipped because the authoritative source and root `pubspec.yaml` are still absent.
- Migration files are in GitHub only. No hosted or production database was changed. Reconcile the `kerdo_` schema with the latest Windows app and hosted development schema before integrating or deploying.

## Booking lifecycle foundation (CI verified)

- Migration `20261214000300_kerdo_booking_lifecycle.sql` adds a server-owned transition RPC and append-only event history for provider acceptance/rejection, fulfillment start, and completion.
- The provider must be the assigned verified provider. Customer and unrelated-provider transitions are denied; repeated requests to the current state are safe no-ops.
- Verified in [Supabase database CI run 49297488333](https://github.com/dewallse1998/KERDO/actions/runs/49297488333): migrations applied, SQL lint clean, all database tests successful (including the 33-assertion lifecycle suite), and the 12-session booking idempotency race passed with one booking ID.
- The concurrency fixture cleanup removes only synthetic audit rows through its privileged test connection; clients still have no event mutation privileges.
- Cancellation, refund, dispute, customer completion confirmation, payment state, and payout are intentionally excluded pending explicit product/provider rules.
- This remains a repository-only foundation: no hosted database or Flutter app was changed. See `docs/BOOKING_LIFECYCLE.md`.

## Current blockers

1. Import the latest authoritative Flutter project source from the developer's Windows workspace.
2. Reconcile source version, migrations, tests, and documentation before making app-level changes.
3. Configure a dedicated Supabase development project and verify project reference/credentials without exposing secrets.
4. Choose a payment provider and obtain sandbox credentials to implement and test provider-specific webhook verification.
5. Implement remaining booking availability/lifecycle rules and Flutter-to-SQL parity after the authoritative source and business rules are available.
6. Connect an Android device/emulator for install and startup validation.
7. Create and securely store a release signing key outside Git; do not commit it.

## Next actions

1. Synchronize the latest Windows Flutter source safely; preserve uncommitted work and scan before pushing.
2. Reconcile the imported app structure, source version, Supabase schema/migrations, and previous audit findings.
3. Implement Supabase Auth-to-data repositories and server-owned provider verification/RLS against the actual schema.
4. Reconcile the tested booking/commission foundation with the imported app and hosted development schema; then implement availability/capacity reservation and the booking lifecycle.
5. Select a payment provider, implement sandbox intents and signed/idempotent webhooks, then connect a transactional ledger.
6. Run Flutter and database CI against non-production environments; validate Android install/startup before release work.
