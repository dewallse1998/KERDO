import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from commission_model import MAX_IDR, calculate_checkout_price


class CommissionModelTests(unittest.TestCase):
    def test_approved_product_examples(self):
        cases = {
            1: (0, 1),
            4: (1, 5),
            10: (2, 12),
            30: (5, 35),
            333: (50, 383),
            1_000: (150, 1_150),
            75_000: (11_250, 86_250),
        }
        for service_price, expected in cases.items():
            with self.subTest(service_price=service_price):
                result = calculate_checkout_price(service_price)
                self.assertEqual(expected, (result.platform_fee_idr, result.customer_total_idr))

    def test_commission_is_added_on_top_not_deducted(self):
        result = calculate_checkout_price(75_000)
        self.assertEqual(75_000, result.service_price_idr)
        self.assertEqual(11_250, result.platform_fee_idr)
        self.assertEqual(86_250, result.customer_total_idr)

    def test_exact_half_rupiah_rounds_up(self):
        self.assertEqual(5, calculate_checkout_price(30).platform_fee_idr)
        self.assertEqual(2, calculate_checkout_price(10).platform_fee_idr)

    def test_zero_price_is_valid(self):
        self.assertEqual((0, 0, 0), calculate_checkout_price(0))

    def test_rejects_negative_price(self):
        with self.assertRaises(ValueError):
            calculate_checkout_price(-1)

    def test_rejects_float_price(self):
        with self.assertRaises(TypeError):
            calculate_checkout_price(10.0)

    def test_rejects_boolean_price(self):
        with self.assertRaises(TypeError):
            calculate_checkout_price(True)

    def test_rejects_price_above_signed_bigint(self):
        with self.assertRaises(OverflowError):
            calculate_checkout_price(MAX_IDR + 1)

    def test_rejects_customer_total_overflow(self):
        with self.assertRaises(OverflowError):
            calculate_checkout_price(MAX_IDR)


if __name__ == "__main__":
    unittest.main()
