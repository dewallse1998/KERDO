# Kerdo decision log

This log records product and technical decisions. Proposed items are not approved decisions.

## Confirmed product constraints

| Topic | Current understanding | Status |
|---|---|---|
| Product | Android-first on-demand services marketplace | Confirmed |
| Provider pricing | Provider sets service base price | Confirmed |
| Platform commission | 15% added on top of provider service price | Approved (KD-004; e.g. Rp75.000 + Rp11.250 = Rp86.250) |
| Wallet | Intended feature | Not production-enabled |
| Payments | Real payment must be backend-verified | Confirmed |
| Backend | Supabase is the intended backend | Confirmed as direction; hosted project not yet configured |

## Owner decisions still required

1. Which payment provider will be used first, and which payment methods (for example QRIS/VA/e-wallet) are in the first release?
2. What are the cancellation, refund, dispute, tax, payment-processor-fee, and provider-payout rules?
3. What provider verification evidence is required and who approves it?
4. Is provider availability scheduled, manual, or both for MVP?
5. Confirm the integer-rupiah rounding examples and treatment of edge cases with the owner if business policy changes.

Do not encode assumptions for these decisions in financial production code without confirmation. Use clearly labeled mocks for development.

## Technical guardrails

- The client is untrusted.
- Supabase RLS and trusted server-side functions enforce access and privileged state transitions.
- Booking and payment events must be idempotent.
- Wallet accounting must be ledger-based and auditable.


## Confirmed commission implementation contract

- 15% is added on top of the provider's service price (not deducted from the listed price).
- The prior v0.2.4+8 snapshot used 1,500 basis points and nearest-rupiah half-up rounding.
- Rp75.000 service price -> Rp11.250 platform fee -> Rp86.250 customer estimate.
- The server must recompute and snapshot all real booking amounts.
- Details and test vectors are in docs/COMMISSION_MODEL.md.
