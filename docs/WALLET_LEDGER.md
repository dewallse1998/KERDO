# Kerdo wallet and settlement ledger

Status: **double-entry ledger foundation implemented in migration `20261215000400_kerdo_double_entry_ledger.sql`**. This is an internal accounting foundation, not a customer wallet, stored-value account, or withdrawal feature.

## Implemented flow

A verified Midtrans settlement posts an immutable journal once per payment intent:

| Account | Debit | Credit |
|---|---:|---:|
| Midtrans processor clearing | Customer total | — |
| Provider earnings pending | — | Provider service price |
| Kerdo platform fee revenue | — | 15% add-on fee |

For a Rp75,000 provider price, the customer pays Rp86,250: Rp75,000 is allocated to the provider and Rp11,250 to Kerdo's platform fee. Amounts are integer IDR (BIGINT).

When the booking reaches `completed`, a second balanced journal moves the provider amount from **pending** to **earned payable**. When payment settles after a booking is already completed, the capture journal credits earned payable directly.

The read-only view `public.kerdo_provider_ledger_totals` exposes each provider's own pending and earned totals. Row-level security prevents one provider from reading another provider's records. Customers cannot read provider accounting data.

## Security and integrity

- Journal headers and lines are append-only; corrections require future compensating entries.
- Unique source-event keys and payload fingerprints make posting idempotent and reject reuse of an event key with a different payload.
- The posting helper is private and cannot be executed by the mobile app or service-role API.
- Only trusted database triggers called by payment notification and booking lifecycle processing can post journals.
- Posting validates one-sided positive lines and equal debit/credit totals before atomically inserting the journal.
- Clients and the service-role API receive no direct insert, update, or delete privileges on ledger tables.

## Not implemented / not withdrawable

`earned_idr` is bookkeeping payable, **not bank cash and not money available for withdrawal**. Do not label it "available to withdraw" in the app.

Still gated:
- Midtrans settlement-report-to-bank matching and processor fee accounting.
- Refund and partial-refund compensating journals; refund notifications require separate operational reconciliation.
- Chargebacks, disputes, reserves, taxes, manual adjustments and payout clearing.
- Provider payout requests, bank-account verification, approval, transfer execution, failed-payout reversal and bank-statement reconciliation.
- Customer stored value, top-ups, transfers or wallet withdrawals.

Before launch, reconcile capture journals against Midtrans settlement reports and actual bank credits. Review provider entitlement release rules, payout provider, cancellation/refund terms, and Indonesian regulatory, tax, contractual and payment-provider requirements before enabling balances or withdrawals.
