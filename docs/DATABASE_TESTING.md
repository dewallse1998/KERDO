# Database migration and RLS testing

## Safe environments

- Run migrations first against a disposable local Supabase stack or dedicated development project.
- Never run reset, destructive migration, or seed commands against production.
- Use synthetic identities and non-production data.
- Do not paste service-role keys, database passwords, or access tokens into issues, chat, commits, or logs.

## Local workflow

When Supabase CLI and Docker are available:

```bash
supabase --version
supabase start
supabase db reset
supabase test db
```

If the project uses pgTAP files outside the default test directory, invoke the configured test command documented by the repository. Capture the complete output and exit code.

## Minimum role matrix

| Actor | Expected access |
|---|---|
| Anonymous | Only deliberately public catalog data |
| Customer A | Own profile/bookings/payments; public provider/catalog data |
| Customer B | Must not read or change Customer A private rows |
| Provider A | Own provider profile/services and assigned bookings only |
| Provider B | Must not read or change Provider A private records |
| Unverified provider | No privileged provider operations |
| Admin | Only explicitly authorized administrative operations |

## Required adversarial tests

1. Anonymous read/write attempts for every exposed table.
2. Cross-customer and cross-provider row access.
3. User changes their own role or verification columns.
4. Duplicate booking with the same idempotency key.
5. Concurrent booking requests racing on the same key/availability.
6. Booking with a modified service price or provider ID.
7. Wallet balance direct insert/update attempts.
8. Duplicate webhook event and duplicate transaction reference.
9. Invalid webhook signature and replayed event.
10. Wrong merchant, currency, amount, booking reference, or environment.

## Evidence format

For each test record:
- command and environment (local/dev, never production);
- migration commit and database version;
- test name and expected result;
- actual result and exit code;
- sanitized logs/artifacts;
- known gaps.

Static SQL inspection is not runtime test evidence. A test file existing is not evidence that it passed.
