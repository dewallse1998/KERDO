# Supabase Auth and application data integration

Status: planning specification from the earlier v0.2.4+8 snapshot. Revalidate against the latest source before implementation.

## Current snapshot boundary

The earlier v0.2.4+8 archive included:
- Supabase initialization through compile-time URL and publishable key;
- email/password sign-up and sign-in;
- session observation and sign-out;
- a local KerdoStore used after the auth gate.

That archive still used demo catalog records and in-memory bookings/reviews. It contained no Supabase table reads or RPC calls from Flutter. This is not evidence about the latest Windows workspace.

## Recommended incremental integration

Introduce repositories behind interfaces so screens do not call Supabase directly:

- AuthRepository: session, sign-up, sign-in, sign-out, password reset, email verification/resend.
- ProfileRepository: read/update the authenticated user's own profile.
- CatalogRepository: active categories, verified provider listings, service detail/search.
- ProviderRepository: provider onboarding request, own profile, verification state.
- BookingRepository: create booking via idempotent RPC, list customer/provider bookings, booking event history, allowed status transitions.
- ReviewRepository: submit through validated RPC and read public-safe review columns.
- PaymentRepository: create/read payment intent through trusted backend; no client-side paid-state mutation.

## Session and profile rules

- Supabase Auth is the source of identity.
- Resolve the application profile by authenticated user ID, not by an email query.
- A missing profile should produce an explicit recoverable state; do not invent a local identity.
- Do not infer provider verification from role text alone. Require server-side verified provider state.
- Add password reset and email resend/recovery flows with safe user-facing messages.
- Provide sign-out and session-expired handling across all repository-backed screens.

## Data and error behavior

- Keep loading, empty, offline, permission-denied, and server-error states distinct.
- Never silently fall back from a failed live backend to a demo store when a user is logged in.
- Cache only non-sensitive display data where appropriate and clearly mark stale data.
- Do not log access tokens, full auth exceptions with tokens, or sensitive profile/payment fields.
- Use pagination for growing lists and typed mapping/validation for server responses.

## Completion tests

- Sign-up, email confirmation, login, session restore, password reset, sign-out.
- Customer can see only their own bookings.
- Provider can see only assigned/owned bookings.
- Cross-user and unverified-provider requests are rejected by RLS/RPC.
- Catalog reflects active services from a verified provider.
- Booking create uses database idempotency.
- Reviews require a completed booking and are tied to its customer/provider.
- No live screen depends on the local in-memory demo store after migration.
