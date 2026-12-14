# Supabase identity and provider-role foundation

Status: merged into the KERDO branch after clean local database CI. Migration `20261214000100_kerdo_identity_provider_roles.sql` applied successfully; `supabase db lint --level error --fail-on error` reported no schema errors; pgTAP passed 21/21 assertions in [run 49281816032](https://github.com/dewallse1998/KERDO/actions/runs/49281816032). The objects remain intentionally prefixed because the authoritative Windows source and hosted schema still require reconciliation. This is not a hosted deployment.

## Migration

supabase/migrations/20261214000100_kerdo_identity_provider_roles.sql adds:

- public.kerdo_profiles: Auth trigger creates one profile row. A user can read their own row and update only display_name.
- kerdo_private.user_roles: private grants for admin/provider; client roles cannot read or write the table.
- public.kerdo_provider_applications: a signed-in user can submit/read their own application; only one pending application per user; clients cannot write review/status fields.
- public.kerdo_provider_accounts: read-only verification record, created only by the approval function.
- public.kerdo_review_provider_application(...): admin-guarded RPC that updates application state and grants provider access in the same transaction.

All SECURITY DEFINER functions set search_path = '' and qualify database objects. The migration does not trust raw_user_meta_data for authorization.

## Bootstrap the first administrator

There is no client-callable self-promotion or public admin bootstrap. An operator must verify the Auth user's UUID and run this only from the Supabase SQL editor or another trusted database-owner connection:

```sql
insert into kerdo_private.user_roles (user_id, role, granted_by)
values ('<verified-auth-user-uuid>', 'admin', '<verified-auth-user-uuid>');
```

Never run this from the mobile app or an end-user session.

## Database tests

supabase/tests/kerdo_identity_provider_roles.test.sql seeds synthetic Auth users inside a transaction and checks profile isolation, untrusted metadata, application permissions, self-approval denial, duplicate pending applications, admin approval, and provider-account isolation. Test data rolls back.

.github/workflows/supabase-db-tests.yml starts the local Supabase database and runs pgTAP with the Supabase CLI.

## Integration boundary

The Windows Flutter source and any existing hosted Supabase schema remain unavailable. Before deploying or wiring the app:

1. Import the latest source and inspect actual tables, profile model, auth flow, and migrations.
2. Compare this namespaced schema with the hosted development schema; do not blindly apply to production.
3. Reconcile any duplicate profile/role model and update generated client types/repositories.
4. Run migration and pgTAP against a clean disposable Supabase stack.
5. Test the same authorization paths through the real app client.

This is a reviewable backend foundation, not a claim that Auth is connected to the Kerdo app.
