# Kerdo Midtrans integration setup

The app now has a Midtrans Snap integration path. It is **not live until the SQL migration is applied, both Edge Functions are deployed, and server-side secrets are configured**. Never place the Midtrans Server Key or Supabase service-role key in Flutter, Git, or public build variables.

## Required Supabase Edge Function secrets

Set these in the Supabase project secret store:

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`
- `MIDTRANS_SERVER_KEY` (use the sandbox key first)
- `MIDTRANS_IS_PRODUCTION=false`
- `MIDTRANS_MERCHANT_ID` (optional extra merchant check)

Deploy:

- `midtrans-create-payment` with JWT verification enabled.
- `midtrans-webhook` with JWT verification disabled; the function validates Midtrans SHA-512 signatures itself.

Configure the Midtrans notification URL to the deployed `midtrans-webhook` endpoint. Use a sandbox merchant account and test credentials before enabling production mode.

## Trust and amount rules

The create-payment function authenticates the Supabase user, loads the booking from the database, checks booking ownership, and obtains the payable amount from `customer_total_idr`. It does not accept an amount from the mobile app. The server key is used only inside the Edge Function.

The webhook verifies the Midtrans signature, optional merchant ID, order reference, and exact amount against the stored intent. Only the service-role-only database function can change the payment intent and booking payment state. Duplicate webhook fingerprints are ignored. A client redirect or app callback never marks a payment paid.

## Sandbox acceptance before production

- A customer cannot create an intent for another user's booking.
- Client roles cannot insert payment intents or change booking payment state.
- A valid sandbox settlement marks the intent and booking paid.
- Invalid signatures, unknown order references, wrong amounts, and merchant mismatches are rejected.
- Duplicate notifications do not duplicate webhook records or re-apply payment state.
- Pending/failed notifications cannot downgrade a paid transaction.
- Refunds are recorded as a separate state and must be reconciled with the provider.

## Still requiring account-owner action

A Midtrans merchant account and its sandbox Server Key are required to run end-to-end gateway tests. Production credentials, merchant verification, and settlement reconciliation must be configured by the account owner. Do not share the Server Key in chat or commit it to this repository.
