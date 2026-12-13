# Legacy snapshot audit — v0.2.4+8

**Audit date:** 2026-12-13  
**Snapshot examined:** `kerdo_android_mvp_v0.2.4_supabase_auth.zip`, whose own status file is dated 2026-12-03.  
**Authority:** This is an earlier archive available in the assistant workspace. It is **not** the current Windows/Codex workspace and must not be treated as the latest source or copied over the laptop project.

## What was inspected

- Flutter app source under `lib/`.
- `pubspec.yaml`.
- Supabase migrations `0001`–`0004`.
- SQL smoke test file.
- Project status documentation.

A local high-confidence secret scan of this snapshot found no configured patterns. That is not proof that it contains no secrets; it is one defense-in-depth check.

## Findings to revalidate after authoritative source import

### P0 — booking idempotency not present in this snapshot

The SQL RPC `public.create_booking` accepts only service ID, schedule, address, and notes. Migration `0003_guard_booking_total_overflow.sql` replaces the function body but preserves that same signature. The bookings table has no request/idempotency key column or unique constraint scoped to the customer.

**Required remediation:** add a client-generated request key scoped by authenticated user and operation, enforce uniqueness in Postgres, and make retry behavior deterministic. A same-key/same-payload retry should return the original booking; same-key/different-payload must be rejected. Test concurrent requests against a real disposable database.

### P1 — wallet ledger not implemented in this snapshot

The four migrations create nine core tables: `profiles`, `provider_profiles`, `service_categories`, `services`, `platform_settings`, `bookings`, `booking_events`, `payments`, and `reviews`. There is no wallet or wallet-ledger table. Migration `0002` revokes legacy demo top-up RPC access and tightens writes; it does not implement wallet accounting.

**Required remediation:** define wallet ownership, immutable ledger entries, unique source-event references, atomic posting, reconciliation, and payout/withdrawal policy before exposing wallet balances or transfers.

### P1 — Supabase Auth is connected at the entry gate, not to app data

The snapshot conditionally initializes Supabase and has email/password sign-up/sign-in with session routing. However:
- `KerdoApp` creates a local `KerdoStore()`.
- `KerdoStore` is explicitly in-memory/demo-only.
- Static search of `lib/` found no Supabase table queries (`.from(...)`) or RPC calls (`.rpc(...)`).

Therefore the catalogue, booking, reviews, and booking status remain demo/local in this snapshot even after authentication.

**Required remediation:** introduce authenticated repositories for catalog, provider profile, booking, booking events, payments, and reviews; replace local store paths incrementally and add offline/error states.

### P1 — payment RPC is only a trusted database boundary

Migration `0004` disables the old confirmation RPC and adds `confirm_booking_payment_verified`, restricted to `service_role`, checking the gateway-reported amount against the locked booking total. That is a useful boundary, but the snapshot contains no vendor-specific payment backend/webhook adapter or webhook inbox.

**Required remediation:** after selecting a provider, implement server-side raw-body signature verification, event replay/idempotency protection, merchant/account, environment, currency, amount, booking reference, and transaction-reference reconciliation. Only then may the backend invoke the verified RPC.

### P2 — tests were present but not executed in the snapshot build environment

Three Flutter test files and a 34-assertion pgTAP plan are present. The snapshot's `PROJECT_STATUS_ID.md` explicitly reports Flutter pub get/analyze/test and migrations/pgTAP as not run in the environment where the package was prepared.

**Required remediation:** rerun Flutter commands after importing the latest source and execute the SQL suite on a disposable local or hosted development database. Do not count test-file presence as a passing test.

## Good existing foundations in the snapshot

- Client uses a Supabase publishable key, not the service-role key.
- Profile updates have column-level grants that exclude role fields.
- Provider onboarding inserts default to pending verification; service creation is restricted to verified providers.
- Client booking/payment direct writes are revoked.
- Commission is represented as 1,500 basis points (15%) and added to the service base price in booking total.
- Migration `0004` requires exact verified amount and restricts confirmation to `service_role`.

These are snapshot observations, not claims that the latest workspace or a live database has the same behavior.

## Rules for the next Codex session

1. First reconcile this note against the latest Windows workspace and repository source.
2. If the latest code already fixes a finding, inspect the implementation and tests, then mark it resolved with evidence.
3. Do not blindly apply a migration from this note; write a new additive migration after inspecting the actual migration history.
4. Run tests in a disposable environment and attach command output/exit codes.
5. Keep the public repository secret-free.
