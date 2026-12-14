# Kerdo wallet and settlement ledger

Status: future design only. The earlier v0.2.4+8 schema has no wallet or ledger tables. Do not present wallet UI or balances as real until this design is implemented and tested.

## Design principles

- Never store a mutable customer/provider balance as the financial source of truth.
- Record every money movement as an immutable journal entry with balanced debit and credit lines.
- Store IDR in integer rupiah (BIGINT); never use floating-point amounts.
- Every journal entry must have a unique source event/reference so retries cannot post twice.
- Post all lines for one event atomically in a single database transaction.
- Do not update/delete posted journal entries. Correct errors with compensating/reversal entries.
- Client apps cannot write ledger rows or set balances.
- Read balances from ledger aggregates or a reconciled cached projection that is updated only by trusted server functions.

## Conceptual accounts

Exact account mapping and legal treatment must be reviewed before implementation. A conceptual chart may include:
- payment processor clearing/receivable;
- provider payable (pending);
- provider payable (available);
- platform fee revenue;
- payment processor fee expense;
- customer refund payable;
- payout clearing;
- dispute/chargeback reserve.

## Example booking capture

For a customer payment of Rp86.250 on a Rp75.000 service with a Rp11.250 add-on platform fee, a conceptual capture journal could be:

| Account | Debit | Credit |
|---|---:|---:|
| Payment processor clearing | Rp86.250 | — |
| Provider payable (pending) | — | Rp75.000 |
| Platform fee revenue | — | Rp11.250 |
| **Total** | **Rp86.250** | **Rp86.250** |

This illustrates allocation only. It does not mean provider payout is immediately available or that all processor fees/taxes are settled.

## Minimum data model requirements

A future implementation should explicitly model:
- accounts and account owner/type;
- journal entry with unique event source, currency, status, and timestamps;
- journal lines with account, debit, credit, and amount;
- source event linking to booking/payment/refund/payout;
- reconciliation reference to the payment provider or payout processor.

Enforce positive amounts, exactly one side (debit or credit) per line, journal balance per currency, and source-event uniqueness with database constraints or a trusted posting function. Do not depend on a client to submit balanced totals.

## Lifecycle and availability

Keep separate concepts for:
- captured funds;
- pending provider entitlement;
- available provider payable;
- payout requested;
- payout submitted/settled;
- reversed/refunded/disputed amount.

A service completion and customer confirmation may be prerequisites for release of provider payable, but the exact rule is an owner/business decision and should be encoded only after approval.

## Required controls and tests

- Duplicate payment event cannot post a second journal.
- Every posted journal balances by currency.
- Client cannot insert/update/delete ledger rows.
- Provider A cannot read Provider B financial entries.
- Refund and chargeback use compensating entries.
- Payout attempts are idempotent and reconciled to provider references.
- Reconciliation compares internal ledger, processor settlement, and bank payout totals.
- Concurrency tests cover duplicated capture/refund/payout requests.

## Operational/legal gate

A wallet can imply custody, stored value, payment-system, and payout obligations. Before enabling real balances, transfers, or withdrawals, choose the payment provider and have the operating model reviewed for Indonesian regulatory, tax, contractual, and provider requirements. Do not launch a stored-value feature solely because the database schema exists.
