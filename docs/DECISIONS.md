# Kerdo decision log

This log records product and technical decisions. Proposed items are not approved decisions.

## Confirmed product constraints

| Topic | Current understanding | Status |
|---|---|---|
| Product | Android-first on-demand services marketplace | Confirmed |
| Provider pricing | Provider sets service base price | Confirmed |
| Platform commission | 15% | Confirmed; calculation interpretation still needs confirmation |
| Wallet | Intended feature | Not production-enabled |
| Payments | Real payment must be backend-verified | Confirmed |
| Backend | Supabase is the intended backend | Confirmed as direction; hosted project not yet configured |

## Owner decisions still required

1. Is the 15% commission added on top of provider base price (customer pays base + fee), or deducted from provider payout (customer pays base, provider receives 85%)?
2. What rounding policy applies to the 15% fee?
3. Which payment provider will be used first, and which methods (for example QRIS/VA/e-wallet) are in the first release?
4. What are the cancellation, refund, dispute, and provider payout rules?
5. What provider verification evidence is required and who approves it?
6. Is provider availability scheduled, manual, or both for MVP?

Do not encode assumptions for these decisions in financial production code without confirmation. Use clearly labeled mocks for development.

## Technical guardrails

- The client is untrusted.
- Supabase RLS and trusted server-side functions enforce access and privileged state transitions.
- Booking and payment events must be idempotent.
- Wallet accounting must be ledger-based and auditable.
