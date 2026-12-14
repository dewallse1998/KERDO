"""Reference checkout calculator for Kerdo's approved IDR commission rule.

This is a test oracle for client/server parity, not a production payment engine.
Production bookings must recompute the same values in trusted backend/database code.
"""
from __future__ import annotations

from typing import NamedTuple

COMMISSION_BASIS_POINTS = 1_500
BASIS_POINT_DENOMINATOR = 10_000
ROUND_HALF_UP_OFFSET = BASIS_POINT_DENOMINATOR // 2
MAX_IDR = (1 << 63) - 1


class CheckoutPrice(NamedTuple):
    service_price_idr: int
    platform_fee_idr: int
    customer_total_idr: int


def calculate_checkout_price(service_price_idr: int) -> CheckoutPrice:
    """Add 15% to a non-negative integer IDR service price, rounding half-up.

    Formula:
        fee = floor((price * 1500 + 5000) / 10000)
        total = price + fee

    bool is rejected explicitly even though bool is a subclass of int in Python.
    The result must fit in a signed 64-bit integer for parity with BIGINT storage.
    """
    if type(service_price_idr) is not int:
        raise TypeError("service price must be an integer number of rupiah")
    if service_price_idr < 0:
        raise ValueError("service price cannot be negative")
    if service_price_idr > MAX_IDR:
        raise OverflowError("service price exceeds signed BIGINT range")

    fee = (
        service_price_idr * COMMISSION_BASIS_POINTS + ROUND_HALF_UP_OFFSET
    ) // BASIS_POINT_DENOMINATOR
    total = service_price_idr + fee

    if fee > MAX_IDR or total > MAX_IDR:
        raise OverflowError("checkout total exceeds signed BIGINT range")

    return CheckoutPrice(
        service_price_idr=service_price_idr,
        platform_fee_idr=fee,
        customer_total_idr=total,
    )
