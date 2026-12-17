# Kerdo Midtrans integration setup

The app contains a Midtrans Snap integration path. It is **not live until the migration is applied to the hosted Supabase project, both Edge Functions are deployed, server-side secrets are configured, and a sandbox payment is verified**.

Never put the Midtrans Server Key or Supabase service-role key in Flutter, Git, APK build arguments, or chat.

## Deploy to the Supabase project

Install the Supabase CLI and authenticate as the project owner, then run from the repository root:

```sh
supabase login
supabase link --project-ref YOUR_SUPABASE_PROJECT_REF
supabase db push
supabase functions deploy midtrans-create-payment
supabase functions deploy midtrans-webhook --no-verify-jwt
```

The webhook function intentionally has JWT verification disabled because Midtrans calls it directly; the function verifies the Midtrans SHA-512 signature before accepting any event. The create-payment function keeps Supabase JWT verification enabled.

## Configure Edge Function secrets

Supabase automatically provides the project URL and modern API key bundles to hosted Edge Functions:

- `SUPABASE_URL`
- `SUPABASE_PUBLISHABLE_KEYS` (the `default` publishable key)
- `SUPABASE_SECRET_KEYS` (the `default` secret key)

The functions prefer these modern key bundles and retain fallback support for legacy anon/service-role environment variables. Do not copy any Supabase secret key into the app or repository.

For the Midtrans integration, add these custom secrets in **Supabase Dashboard → Edge Functions → Secrets**:

```sh
supabase secrets set \
  MIDTRANS_SERVER_KEY="YOUR_MIDTRANS_SANDBOX_SERVER_KEY" \
  MIDTRANS_SIGNATURE_KEY="YOUR_MIDTRANS_SANDBOX_SIGNATURE_SECRET_KEY" \
  MIDTRANS_IS_PRODUCTION="false" \
  --project-ref YOUR_SUPABASE_PROJECT_REF
```

**Important:** Midtrans separated the API Server Key from the HTTP notification Signature Secret Key on 28 October 2026. Kerdo uses `MIDTRANS_SERVER_KEY` only to create Snap transactions and `MIDTRANS_SIGNATURE_KEY` to verify the webhook `signature_key`. For older Midtrans accounts where both values are still identical, the handler has a compatibility fallback.

Use sandbox credentials first. In Midtrans Dashboard, switch to **Sandbox → Settings → Access Keys**. Generate a Server Key with **Snap Checkout = Write**; leave refund/cancel/expire capabilities disabled for now. Copy its one-time value directly into the Supabase secret `MIDTRANS_SERVER_KEY`. Copy the separate Signature Secret Key into `MIDTRANS_SIGNATURE_KEY`. Never send either value in chat, commit them to Git, or put them in Flutter.

`MIDTRANS_MERCHANT_ID` is optional for sandbox testing but **required when production mode is enabled**. Never commit these values or put them in Flutter.

Configure the Midtrans notification URL as:

```
https://YOUR_PROJECT_REF.supabase.co/functions/v1/midtrans-webhook
```

## Android build configuration

The mobile app needs only the public Supabase project URL and anon/publishable key:

```sh
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

The anon key is client-side configuration protected by Supabase RLS; it is not a substitute for the service-role key. Do not include the service-role key or Midtrans Server Key in the APK.

## Trust and amount rules

The create-payment function authenticates the Supabase user, loads the booking from the database, checks booking ownership and provider acceptance, and obtains the payable amount from `customer_total_idr`. It does not accept an amount from the mobile app. It reserves a unique `creating` payment intent before contacting Midtrans; a partial unique index permits only one `creating` or `pending` attempt per booking. Gateway calls have a timeout. If a network timeout, server error, or malformed success response leaves the remote order outcome ambiguous, the `creating` reservation stays locked and is not automatically released after an age threshold. Reconcile the original Midtrans order status before permitting another checkout attempt, to avoid creating two payable Snap orders.

The webhook verifies the Midtrans SHA-512 signature, production merchant ID, order reference, and exact integer-IDR amount against the stored intent. Signature, merchant, amount, and status-classification helpers have offline Deno tests. Only service-role-only database functions can change payment state. Duplicate webhook fingerprints are ignored. A client redirect never marks a payment as paid.

## Sandbox acceptance before production

- A customer cannot create an intent for another user's booking.
- Client roles cannot insert payment intents or change booking payment state.
- A valid sandbox settlement marks the intent and booking paid.
- Invalid signatures, unknown order references, wrong amounts, and merchant mismatches are rejected.
- Duplicate notifications do not duplicate webhook records or re-apply payment state.
- Failed or expired checkout can be retried, while only one pending attempt exists per booking.
- Pending/failed notifications cannot downgrade a paid transaction.
- Full and partial refund notifications are stored in a restricted reconciliation inbox and move a paid booking to `refund_pending`; they are not labelled `refunded` and do not create a refund journal. New checkout is blocked while the review is pending. Reconcile the exact provider refund amount and create balanced compensating ledger entries before treating a refund as final.

## Still requiring account-owner action

A Midtrans merchant account and sandbox Server Key are required for end-to-end gateway tests. Production credentials, merchant verification, and settlement reconciliation must be configured by the account owner. Do not share the Server Key in chat or commit it to this repository.


## Automated webhook and checkout regression checks

The Supabase CI job runs Deno HTTP-handler tests for invalid signatures, merchant mismatch, unknown orders, amount mismatch, refund routing, successful settlement routing, missing production configuration, and oversized payload rejection. Database tests cover idempotent refund-review recording, refund-pending holds, one open checkout reservation per booking, and atomic failed-reservation recovery. These are local CI tests; they do not call a hosted project or Midtrans.
