# Security policy

## Scope

Kerdo handles user identity, service bookings, payment state, commission accounting, and potentially wallet records. Treat authorization and financial integrity issues as high priority.

## Reporting

Do not publish credentials, personal data, transaction details, or exploit instructions in public issues. Report suspected vulnerabilities privately to the repository owner through an authenticated private channel. Include the affected component, impact, reproduction steps with synthetic data, and any suggested mitigation.

## Non-negotiable controls

- No Supabase service-role key, database password, payment secret, webhook secret, or Android signing private key in source control.
- Client-side checks are not authorization. Enforce access in RLS and trusted backend functions.
- Do not allow client-controlled role promotion or payment confirmation.
- Use idempotency for booking and webhook processing.
- Do not test against production user or financial data.
