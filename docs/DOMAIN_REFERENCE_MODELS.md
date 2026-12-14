# Domain reference models

Status: executable reference oracles for future implementation. These helpers are not connected to the Flutter app, Supabase, PostgreSQL, payment provider, or production wallet.

## Provider verification

The reference model keeps role and verification state separate. Submitting a provider application leaves the account as a customer with a pending application. Only a trusted admin/server decision can change the account to the verified-provider state. Provider-only operations require both role = provider and verification status = verified.

In a real implementation, the trusted-admin authority must be derived on the server from an authenticated, authorized principal. Never expose a client-callable boolean or parameter that lets a mobile user claim to be an administrator. Enforce the rule with RLS, restricted RPC/Edge Function permissions, and database tests.

## Booking idempotency

The reference fingerprint covers service ID, UTC schedule instant, normalized address, and normalized notes. It intentionally excludes price and fees because the database must load and snapshot authoritative amounts on first creation. The in-memory registry demonstrates customer-scoped UUID keys, exact-retry replay, changed-payload conflicts, rollback on failed creation, and single-process concurrency behavior.

The Python lock is not a database lock. Production booking creation still requires a unique database constraint, a single transaction for request reservation and booking creation, server-side service/provider/price validation, and PostgreSQL concurrency tests.

## Wallet ledger

The reference ledger validates IDR integer amounts, one positive side per journal line, balanced debit/credit totals, immutable entries, and unique source-event idempotency. It contains no account chart, payout workflow, stored-value custody rules, or provider settlement implementation.

Production posting must use database constraints and a trusted transactional posting function. Corrections must be represented by compensating entries, not edits to posted history. Accounting, payout, tax, payment-provider and Indonesian regulatory decisions remain separate owner/legal/operational gates.

## Tests

Run the reference tests with:

    python -m unittest discover -s scripts/tests -v

These tests are fast unit-level oracles. They do not prove RLS correctness, cross-account isolation, SQL transaction atomicity, distributed locking, webhook verification, or live settlement correctness. Those require disposable Supabase/PostgreSQL and provider sandbox tests.
