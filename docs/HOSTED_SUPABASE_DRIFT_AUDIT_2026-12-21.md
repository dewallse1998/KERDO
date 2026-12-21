# Hosted Supabase drift and advisory triage

Audit date: 2026-12-21. Repository default branch: `KERDO`. Hosted project: `stvybwaqrpkvwxufiijk`, Singapore, PostgreSQL 17.12. This is a read-only comparison.

## Executive findings

- Hosted project status is `ACTIVE_HEALTHY`; the health advisor returned no findings.
- The hosted migration history has 11 versions, while the default branch `KERDO` contains only three files in `supabase/migrations/`.
- Draft PRs #23–#26 contain later work and have not been merged into the default branch. Hosted history contains names for payment, admin review, messaging, ledger, paid-before-fulfillment, checkout/refund hardening, and index migrations.
- This is material repository/hosted migration-source drift. Do not run `supabase db push`, reset, repair, or any migration against the hosted project until full source and provenance are reconciled.
- Names/counts do not prove byte-for-byte equivalence between source files and hosted-applied SQL. Never recreate migrations from names alone.

## Default branch migration files

1. `20261214000100_kerdo_identity_provider_roles.sql`
2. `20261214000200_kerdo_booking_idempotency_commission.sql`
3. `20261214000300_kerdo_booking_lifecycle.sql`

## Hosted migration history (11)

- `20261217100249` — `kerdo_restrict_auto_rls_function`
- `20261217100327` — `kerdo_identity_provider_roles`
- `20261217100342` — `kerdo_booking_idempotency_commission`
- `20261217100359` — `kerdo_booking_lifecycle`
- `20261217100402` — `kerdo_midtrans_payments`
- `20261217100404` — `kerdo_admin_review_access`
- `20261217100406` — `kerdo_messaging`
- `20261217100409` — `kerdo_double_entry_ledger`
- `20261217100412` — `kerdo_require_paid_before_fulfillment`
- `20261217100415` — `kerdo_payment_checkout_refund_hardening`
- `20261217100953` — `kerdo_foreign_key_indexes`

Inspect PR #23–#26 and ancestry before reconciliation. The hosted project must not be treated as a source-of-truth substitute for missing migration files.

## Security advisor triage (observed 2026-12-21)

### RLS enabled without policies — 4 INFO findings

- `kerdo_private.booking_requests`
- `kerdo_private.user_roles`
- `public.kerdo_payment_refund_reviews`
- `public.kerdo_payment_webhook_events`

No-policy RLS tables deny ordinary policy-based access. This may be intentional for internal records, but verify schema exposure, grants, ownership and all access paths. Do not add permissive policies merely to silence the advisor.

https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy

### Authenticated can execute SECURITY DEFINER — 4 WARN findings

- `public.kerdo_create_booking(...)`
- `public.kerdo_is_admin()`
- `public.kerdo_review_provider_application(...)`
- `public.kerdo_transition_booking(...)`

These may be intentional authenticated RPCs, but the lint alone cannot prove authorization correctness. Compare exact hosted definitions and grants with source migrations and tests. Verify pinned search paths, caller identity, role and ownership checks, input validation, and least-privilege EXECUTE grants. Revoke authenticated execution only where the RPC is not intended for client use; retain client RPCs only with documented authorization and negative tests. Do not change grants based on the lint label alone.

https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable

## Performance advisor

21 indexes are reported unused. On a new project with little workload history, this is not sufficient evidence to remove indexes. Retain them pending representative traffic and query-plan evidence, particularly indexes on bookings, journal lines, payment intents, messages and provider records.

https://supabase.com/docs/guides/database/database-linter?lint=0005_unused_index

## Runtime observations

- Project: `ACTIVE_HEALTHY`.
- `midtrans-create-payment`: ACTIVE v4, JWT verification enabled.
- `midtrans-webhook`: ACTIVE v5, JWT verification disabled as expected for provider callbacks; application-level Midtrans signature and payload verification must remain mandatory.
- Read-only aggregation for 2026-12-20 05:57 UTC through 2026-12-21 05:57 UTC: 72 pgbouncer events, 18 function log events, 17 function-edge events, and 9 Postgres log events. Counts do not prove successful payment processing or absence of errors. No transaction/refund was initiated.

## GitHub validation observed 2026-12-21

- PR #22: `428890ee34a7ba6201226241f7abcc5f15d0283b`
- PR #23: `81f038bc19721c24d81b8dbe8237b470a51fbe19`
- PR #24: `0c31b553fa3be2625777c3bfde833482899eb4ba`
- PR #25: `ed64f6fa7070a036baeac7343acc750d4ffc348e`
- PR #26: `7f998ff070621b0e41fbe5d319b5e7dfa48160ac`

Flutter CI and Supabase DB tests completed successfully for all five heads. PR #22's APK build was skipped, so its green workflow is not an APK build proof. PRs #23–#26 completed debug APK build/upload. PR #26 artifact `kerdo-debug-apk` has SHA-256 `471c2cf091c817bd71a9afaa49d46abc48fe1ef79199b86d15bf625e78d54af7` and expires 2026-12-24.

## Safe next steps

1. Inspect complete migration files on PR #23–#26 and compare with hosted migration versions, including SQL definitions and checksums where available.
2. Reconcile canonical migration history through a reviewed forward-only process, tested first on a disposable database.
3. Review the four SECURITY DEFINER functions and four no-policy RLS tables against exact SQL/grants and negative pgTAP tests.
4. Import the authoritative Windows Flutter source separately. PR source is not proof of local source provenance.

Owner dependency: latest authoritative Windows Flutter source export remains necessary for app-source reconciliation. No Codex-specific tool is required.


## CI failure diagnosis and remediation (2026-12-21)

PR #27's Supabase database job failed during `supabase db lint --level error --fail-on error`, before pgTAP and the booking concurrency test ran. The exact diagnostic was SQLSTATE `42883` from the Supabase-managed `extensions.apply_pg_net_grants` helper: `extensions.grant_pg_net_api_access(name, regprocedure[])` was not found. The failing statement was in the `extensions` schema, not in a Kerdo application migration.

The workflow now runs strict error-level lint only against the application-owned schemas `public` and `kerdo_private` using the documented `--schema` option. It does not suppress application-schema errors, lower the lint level, or alter any database grants or migration. The Supabase-managed `extensions` schema is excluded because the failure is in its local pg_net grant helper. See the Supabase CLI reference: https://supabase.com/docs/reference/cli/introduction

Commit: `28f20243f8816ceaf522154c4b58cd727862e2ba`. The workflow retry for the prior failed job was also queued; the new commit triggers a fresh PR validation. The fix is not considered verified until the new database CI completes lint, pgTAP, and concurrency successfully.
