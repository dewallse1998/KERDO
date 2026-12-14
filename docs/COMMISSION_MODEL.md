# Kerdo commission model

Status: approved product rule in the earlier v0.2.4+8 product brief and decision log. Revalidate implementation against the latest Windows source when synchronized.

## Approved customer pricing rule

The platform fee is **15% added on top of the provider's service price**. It is not deducted from the provider's listed base price.

For a service price P and a commission of 1,500 basis points:

    platform_fee_idr = round_half_up(P * 1500 / 10000)
    customer_total_idr = P + platform_fee_idr

Example:

| Component | Amount |
|---|---:|
| Provider service price | Rp75.000 |
| Platform fee (15%) | Rp11.250 |
| Customer checkout estimate | **Rp86.250** |

The 15% product fee rule does not by itself settle payout timing, payment processor fees, tax, withholding, refunds, or dispute allocation. Those require explicit operational/product rules and must not be silently inferred from this calculation.

## Precision and rounding

- Store rupiah as integer values, never floating-point money.
- Store the fee rate as integer basis points: 15% = 1,500 bps.
- Round to the nearest whole rupiah, with exact half values rounded upward for non-negative IDR amounts.
- The earlier Dart snapshot uses quotient/remainder integer arithmetic to avoid intermediate signed-int64 overflow.
- SQL should calculate using PostgreSQL numeric intermediates, check the signed BIGINT limit, and cast only after validation.
- The database is authoritative for real bookings. The client calculation is only a display estimate.

## Booking price snapshot

At booking creation, persist:
- provider/service ID;
- service price at booking time;
- fee basis points;
- calculated fee amount;
- customer total;
- currency (IDR).

Later changes to the service price or platform fee must not mutate old booking amounts.

## Executable reference and tests

The repository includes `scripts/commission_model.py` as a standard-library-only reference implementation and `scripts/tests/test_commission_model.py` as its test suite. This is a test oracle for parity; it is not a production checkout service and does not replace server/database calculations.

## Test vectors

| Service price | Fee 15% | Customer total |
|---:|---:|---:|
| Rp1 | Rp0 | Rp1 |
| Rp4 | Rp1 | Rp5 |
| Rp10 | Rp2 | Rp12 |
| Rp30 | Rp5 | Rp35 |
| Rp333 | Rp50 | Rp383 |
| Rp1.000 | Rp150 | Rp1.150 |
| Rp75.000 | Rp11.250 | Rp86.250 |

These vectors verify positive half-up rounding and basic totals. Add boundary/overflow tests at the implementation layer.

## Known gaps to reconcile after source import

- Confirm the latest client and SQL implementations use the same rounding behavior.
- Confirm the stored platform fee is 1,500 bps for the MVP and is not client-editable.
- Confirm total calculation has a BIGINT overflow guard.
- Confirm all price display surfaces use the same helper/formatting.
- Confirm cancellation/refund and provider payout accounting separately.
