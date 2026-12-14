"""Unit tests for the local-only mock payment sandbox."""

from __future__ import annotations

import json
import unittest

from scripts.payment_sandbox import (
    MockPaymentSandbox,
    PaymentSandboxError,
    sign_mock_webhook,
)


class PaymentSandboxTests(unittest.TestCase):
    def setUp(self) -> None:
        self.secret = b"local-only-kerdo-mock-secret-32-bytes-min"
        self.sandbox = MockPaymentSandbox(self.secret)
        self.intent = self.sandbox.create_intent("booking-001", 86_250)
        self.now = 1_800_000_000

    def signed_event(
        self,
        *,
        event_id: str = "event-001",
        outcome: str = "payment.succeeded",
        timestamp: int | None = None,
        transaction_reference: str | None = "mock-txn-001",
        booking_id: str | None = None,
        amount_idr: int | None = None,
        currency: str = "IDR",
    ) -> tuple[bytes, str]:
        return self.sandbox.build_signed_event(
            self.intent.reference,
            event_id=event_id,
            outcome=outcome,
            timestamp=self.now if timestamp is None else timestamp,
            transaction_reference=transaction_reference,
            booking_id=booking_id,
            amount_idr=amount_idr,
            currency=currency,
        )

    def test_create_intent_is_pending_and_uses_integer_idr(self) -> None:
        self.assertEqual(self.intent.status, "pending")
        self.assertEqual(self.intent.amount_idr, 86_250)
        self.assertEqual(self.intent.currency, "IDR")
        self.assertTrue(self.intent.reference.startswith("ksbx_"))

    def test_invalid_amounts_are_rejected(self) -> None:
        for amount in (0, -1, True, 1.5, 9_223_372_036_854_775_808):
            with self.subTest(amount=amount):
                with self.assertRaises(PaymentSandboxError):
                    self.sandbox.create_intent("booking-invalid", amount)  # type: ignore[arg-type]

    def test_valid_signed_success_marks_intent_paid(self) -> None:
        raw, header = self.signed_event()
        result = self.sandbox.receive_webhook(raw, header, now=self.now)
        self.assertEqual(result.status, "paid")
        self.assertFalse(result.duplicate)
        self.assertEqual(
            self.sandbox.intents[self.intent.reference].transaction_reference,
            "mock-txn-001",
        )

    def test_valid_signed_failure_marks_intent_failed(self) -> None:
        raw, header = self.signed_event(
            outcome="payment.failed",
            transaction_reference=None,
        )
        result = self.sandbox.receive_webhook(raw, header, now=self.now)
        self.assertEqual(result.status, "failed")

    def test_invalid_signature_is_rejected(self) -> None:
        raw, header = self.signed_event()
        bad_header = header[:-1] + ("0" if header[-1] != "0" else "1")
        with self.assertRaisesRegex(PaymentSandboxError, "invalid webhook signature"):
            self.sandbox.receive_webhook(raw, bad_header, now=self.now)

    def test_tampered_raw_body_is_rejected(self) -> None:
        raw, header = self.signed_event()
        tampered = raw.replace(b"86250", b"86251")
        with self.assertRaisesRegex(PaymentSandboxError, "invalid webhook signature"):
            self.sandbox.receive_webhook(tampered, header, now=self.now)

    def test_stale_signature_is_rejected(self) -> None:
        stale_time = self.now - 301
        raw, header = self.signed_event(timestamp=stale_time)
        with self.assertRaisesRegex(PaymentSandboxError, "freshness window"):
            self.sandbox.receive_webhook(raw, header, now=self.now)

    def test_wrong_booking_reference_is_rejected(self) -> None:
        raw, header = self.signed_event(booking_id="some-other-booking")
        with self.assertRaisesRegex(PaymentSandboxError, "booking reference"):
            self.sandbox.receive_webhook(raw, header, now=self.now)
        self.assertEqual(self.sandbox.intents[self.intent.reference].status, "pending")

    def test_wrong_amount_is_rejected(self) -> None:
        raw, header = self.signed_event(amount_idr=86_251)
        with self.assertRaisesRegex(PaymentSandboxError, "amount does not match"):
            self.sandbox.receive_webhook(raw, header, now=self.now)

    def test_wrong_currency_is_rejected(self) -> None:
        raw, header = self.signed_event(currency="USD")
        with self.assertRaisesRegex(PaymentSandboxError, "supports IDR only"):
            self.sandbox.receive_webhook(raw, header, now=self.now)

    def test_exact_duplicate_event_is_idempotent(self) -> None:
        raw, header = self.signed_event()
        first = self.sandbox.receive_webhook(raw, header, now=self.now)
        second = self.sandbox.receive_webhook(raw, header, now=self.now)
        self.assertFalse(first.duplicate)
        self.assertTrue(second.duplicate)
        self.assertEqual(first.status, "paid")
        self.assertEqual(second.status, "paid")

    def test_event_id_cannot_be_reused_for_changed_payload(self) -> None:
        raw, header = self.signed_event()
        self.sandbox.receive_webhook(raw, header, now=self.now)
        changed, changed_header = self.signed_event(
            amount_idr=86_250,
            transaction_reference="different-transaction",
        )
        # Same event ID, same booking/amount, but a changed transaction reference.
        with self.assertRaisesRegex(PaymentSandboxError, "reused with a different payload"):
            self.sandbox.receive_webhook(changed, changed_header, now=self.now)

    def test_transaction_reference_cannot_pay_two_intents(self) -> None:
        other = self.sandbox.create_intent("booking-002", 50_000)
        first_raw, first_header = self.signed_event()
        self.sandbox.receive_webhook(first_raw, first_header, now=self.now)
        other_raw, other_header = self.sandbox.build_signed_event(
            other.reference,
            event_id="event-002",
            outcome="payment.succeeded",
            timestamp=self.now,
            transaction_reference="mock-txn-001",
        )
        with self.assertRaisesRegex(PaymentSandboxError, "already linked to another intent"):
            self.sandbox.receive_webhook(other_raw, other_header, now=self.now)

    def test_paid_intent_cannot_be_downgraded_to_failed(self) -> None:
        raw, header = self.signed_event()
        self.sandbox.receive_webhook(raw, header, now=self.now)
        failed, failed_header = self.signed_event(
            event_id="event-failed-after-paid",
            outcome="payment.failed",
            transaction_reference=None,
        )
        with self.assertRaisesRegex(PaymentSandboxError, "cannot be downgraded"):
            self.sandbox.receive_webhook(failed, failed_header, now=self.now)
        self.assertEqual(self.sandbox.intents[self.intent.reference].status, "paid")

    def test_failed_intent_cannot_be_reversed_to_paid(self) -> None:
        failed, failed_header = self.signed_event(
            outcome="payment.failed",
            transaction_reference=None,
        )
        self.sandbox.receive_webhook(failed, failed_header, now=self.now)
        succeeded, succeeded_header = self.signed_event(
            event_id="event-success-after-failed",
            outcome="payment.succeeded",
            transaction_reference="mock-txn-after-failure",
        )
        with self.assertRaisesRegex(PaymentSandboxError, "cannot be downgraded"):
            self.sandbox.receive_webhook(succeeded, succeeded_header, now=self.now)

    def test_success_requires_transaction_reference(self) -> None:
        raw, header = self.signed_event(transaction_reference=None)
        with self.assertRaisesRegex(PaymentSandboxError, "requires a transaction reference"):
            self.sandbox.receive_webhook(raw, header, now=self.now)

    def test_created_at_must_match_signed_timestamp(self) -> None:
        raw, header = self.signed_event()
        payload = json.loads(raw.decode("utf-8"))
        payload["created_at"] = self.now - 1
        altered = json.dumps(payload, separators=(",", ":"), sort_keys=True).encode()
        altered_header = sign_mock_webhook(altered, self.secret, self.now)
        with self.assertRaisesRegex(PaymentSandboxError, "does not match the signed timestamp"):
            self.sandbox.receive_webhook(altered, altered_header, now=self.now)

    def test_malformed_signature_header_is_rejected(self) -> None:
        raw, _ = self.signed_event()
        with self.assertRaisesRegex(PaymentSandboxError, "malformed"):
            self.sandbox.receive_webhook(raw, "sha256=abc", now=self.now)

    def test_event_body_must_be_valid_json(self) -> None:
        raw = b"{not-json}"
        header = sign_mock_webhook(raw, self.secret, self.now)
        with self.assertRaisesRegex(PaymentSandboxError, "valid UTF-8 JSON"):
            self.sandbox.receive_webhook(raw, header, now=self.now)


if __name__ == "__main__":
    unittest.main()
