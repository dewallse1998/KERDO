# Kerdo ledger reconciliation runbook

This runbook covers the implemented double-entry foundation only. It does not authorize payouts or prove Midtrans funds have reached Kerdo's bank account.

## Booking capture

For each verified Midtrans settlement, match the order ID and transaction ID to the payment intent and booking. Confirm the amount equals `kerdo_bookings.customer_total_idr`, then confirm a single journal source key exists: `midtrans-capture:<payment_intent_id>`.

The journal debits `processor_clearing` for the customer total and credits provider pending/earned payable for the original provider price plus platform fee revenue for the 15% add-on fee. Every journal must balance. A repeated webhook must not create another entry.

## Provider earnings

Provider earnings are based on the immutable booking `service_price_idr`, not client input or customer total. On the current provider-controlled `completed` transition, the provider amount moves from pending to earned payable. This is internal bookkeeping, not a payout or confirmation that cash has settled. Customer confirmation is not implemented yet.

## Daily exception review before real-money launch

Compare Midtrans export by order ID, transaction ID, amount, status and settlement date. Investigate missing or duplicated capture journals, amount differences, late/duplicate payment attempts, refunds without a compensating journal, processor clearing not matched to bank credit, and earned payable without a completed booking.

Record evidence, operator, timestamp and corrective reference. Never edit or delete posted ledger rows; corrections must be compensating journals with their own idempotent source-event keys.

## Current limitations

Automated bank-statement import, Midtrans settlement-report ingestion, refund/dispute journals, payout workflow, provider bank-account verification and payout reconciliation are not implemented. Provider totals are internal bookkeeping only and must not be exposed as withdrawable funds.
