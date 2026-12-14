"""Local-only mock payment sandbox and webhook verification test harness.

This module is deliberately in-memory and provider-neutral. It does not call a
payment gateway, Supabase, or a bank, and it cannot move real funds. Use it to
exercise raw-body HMAC verification, freshness, idempotency, and reconciliation
rules before implementing the selected provider's official webhook contract.
"""

from __future__ import annotations

from dataclasses import dataclass
import hashlib
import hmac
import json
import re
import time
from typing import Any
from uuid import uuid4

MAX_IDR = 9_223_372_036_854_775_807
MAX_WEBHOOK_BYTES = 65_536
DEFAULT_TIMESTAMP_TOLERANCE_SECONDS = 300
_ALLOWED_OUTCOMES = {
    "payment.succeeded": "paid",
    "payment.failed": "failed",
}
_SIGNATURE_RE = re.compile(r"^t=(\d+),v1=([0-9a-f]{64})$")


class PaymentSandboxError(ValueError):
    """Raised when a synthetic sandbox event is invalid or unsafe to apply."""


@dataclass(frozen=True)
class SandboxPaymentIntent:
    booking_id: str
    reference: str
    amount_idr: int
    currency: str = "IDR"
    status: str = "pending"
    transaction_reference: str | None = None


@dataclass(frozen=True)
class SandboxWebhookResult:
    event_id: str
    payment_reference: str
    status: str
    duplicate: bool


def sign_mock_webhook(raw_body: bytes, secret: bytes, timestamp: int) -> str:
    """Sign exact raw bytes using the sandbox-only t=<unix>,v1=<HMAC-SHA256> format."""
    if not isinstance(raw_body, bytes):
        raise PaymentSandboxError("webhook body must be raw bytes")
    if not isinstance(secret, bytes) or len(secret) < 32:
        raise PaymentSandboxError("sandbox signing secret must contain at least 32 bytes")
    if type(timestamp) is not int or timestamp < 0:
        raise PaymentSandboxError("timestamp must be a non-negative integer")
    signed_payload = str(timestamp).encode("ascii") + b"." + raw_body
    digest = hmac.new(secret, signed_payload, hashlib.sha256).hexdigest()
    return f"t={timestamp},v1={digest}"


class MockPaymentSandbox:
    """In-memory payment intent and webhook simulator for local tests only."""

    def __init__(
        self,
        secret: bytes,
        *,
        timestamp_tolerance_seconds: int = DEFAULT_TIMESTAMP_TOLERANCE_SECONDS,
    ) -> None:
        if not isinstance(secret, bytes) or len(secret) < 32:
            raise PaymentSandboxError("sandbox signing secret must contain at least 32 bytes")
        if (
            type(timestamp_tolerance_seconds) is not int
            or timestamp_tolerance_seconds < 1
            or timestamp_tolerance_seconds > 3600
        ):
            raise PaymentSandboxError("timestamp tolerance must be between 1 and 3600 seconds")
        self._secret = secret
        self._tolerance = timestamp_tolerance_seconds
        self._intents: dict[str, SandboxPaymentIntent] = {}
        self._events: dict[str, tuple[str, str, str]] = {}
        self._transactions: dict[str, str] = {}

    @property
    def intents(self) -> dict[str, SandboxPaymentIntent]:
        """Return a copy of sandbox intents for assertions and local diagnostics."""
        return dict(self._intents)

    def create_intent(self, booking_id: str, amount_idr: int) -> SandboxPaymentIntent:
        if not isinstance(booking_id, str) or not booking_id.strip():
            raise PaymentSandboxError("booking ID is required")
        if type(amount_idr) is not int or not 0 < amount_idr <= MAX_IDR:
            raise PaymentSandboxError("amount must be a positive signed-BIGINT IDR integer")
        reference = f"ksbx_{uuid4().hex[:24]}"
        intent = SandboxPaymentIntent(
            booking_id=booking_id,
            reference=reference,
            amount_idr=amount_idr,
        )
        self._intents[reference] = intent
        return intent

    def build_signed_event(
        self,
        payment_reference: str,
        *,
        event_id: str,
        outcome: str,
        timestamp: int,
        transaction_reference: str | None = None,
        booking_id: str | None = None,
        amount_idr: int | None = None,
        currency: str = "IDR",
    ) -> tuple[bytes, str]:
        """Create a synthetic signed event; overrides support negative security tests."""
        intent = self._intents.get(payment_reference)
        if intent is None:
            raise PaymentSandboxError("unknown sandbox payment reference")
        if not isinstance(outcome, str) or outcome not in _ALLOWED_OUTCOMES:
            raise PaymentSandboxError("unsupported mock payment outcome")
        body = {
            "event_id": event_id,
            "created_at": timestamp,
            "type": outcome,
            "data": {
                "reference": payment_reference,
                "booking_id": booking_id if booking_id is not None else intent.booking_id,
                "amount_idr": amount_idr if amount_idr is not None else intent.amount_idr,
                "currency": currency,
                "transaction_reference": transaction_reference,
            },
        }
        raw_body = json.dumps(
            body,
            ensure_ascii=False,
            separators=(",", ":"),
            sort_keys=True,
        ).encode("utf-8")
        return raw_body, sign_mock_webhook(raw_body, self._secret, timestamp)

    def receive_webhook(
        self,
        raw_body: bytes,
        signature_header: str,
        *,
        now: int | None = None,
    ) -> SandboxWebhookResult:
        """Verify and apply one synthetic signed event, idempotently."""
        timestamp = self._verify_signature(raw_body, signature_header, now=now)
        payload = self._parse_payload(raw_body, expected_timestamp=timestamp)

        event_id = payload["event_id"]
        digest = hashlib.sha256(raw_body).hexdigest()
        event_seen = self._events.get(event_id)
        if event_seen is not None:
            prior_digest, prior_reference, prior_status = event_seen
            if not hmac.compare_digest(prior_digest, digest):
                raise PaymentSandboxError("event ID was reused with a different payload")
            return SandboxWebhookResult(
                event_id=event_id,
                payment_reference=prior_reference,
                status=prior_status,
                duplicate=True,
            )

        outcome = payload["type"]
        next_status = _ALLOWED_OUTCOMES[outcome]
        data = payload["data"]
        reference = data["reference"]
        intent = self._intents.get(reference)
        if intent is None:
            raise PaymentSandboxError("unknown payment reference")

        if data["booking_id"] != intent.booking_id:
            raise PaymentSandboxError("booking reference does not match the payment intent")
        if data["amount_idr"] != intent.amount_idr:
            raise PaymentSandboxError("amount does not match the booking total")
        if data["currency"] != intent.currency:
            raise PaymentSandboxError("currency does not match the payment intent")

        transaction_reference = data["transaction_reference"]
        if next_status == "paid":
            if not isinstance(transaction_reference, str) or not transaction_reference.strip():
                raise PaymentSandboxError("successful payment requires a transaction reference")
            if len(transaction_reference) > 128:
                raise PaymentSandboxError("transaction reference is too long")
            used_by = self._transactions.get(transaction_reference)
            if used_by is not None and used_by != reference:
                raise PaymentSandboxError("transaction reference is already linked to another intent")
        elif transaction_reference is not None and (
            not isinstance(transaction_reference, str) or len(transaction_reference) > 128
        ):
            raise PaymentSandboxError("invalid failed-payment transaction reference")

        if intent.status != "pending":
            if intent.status != next_status:
                raise PaymentSandboxError("terminal payment state cannot be downgraded or reversed")
            if (
                next_status == "paid"
                and intent.transaction_reference != transaction_reference
            ):
                raise PaymentSandboxError("paid intent cannot change its transaction reference")
            # New event IDs for the same final outcome are accepted as no-ops.
            self._events[event_id] = (digest, reference, intent.status)
            return SandboxWebhookResult(event_id, reference, intent.status, duplicate=False)

        updated = SandboxPaymentIntent(
            booking_id=intent.booking_id,
            reference=intent.reference,
            amount_idr=intent.amount_idr,
            currency=intent.currency,
            status=next_status,
            transaction_reference=transaction_reference if next_status == "paid" else None,
        )
        self._intents[reference] = updated
        if next_status == "paid":
            assert transaction_reference is not None
            self._transactions[transaction_reference] = reference
        self._events[event_id] = (digest, reference, next_status)
        return SandboxWebhookResult(event_id, reference, next_status, duplicate=False)

    def _verify_signature(
        self,
        raw_body: bytes,
        signature_header: str,
        *,
        now: int | None,
    ) -> int:
        if not isinstance(raw_body, bytes) or not raw_body:
            raise PaymentSandboxError("webhook body must be non-empty raw bytes")
        if len(raw_body) > MAX_WEBHOOK_BYTES:
            raise PaymentSandboxError("webhook body exceeds the sandbox size limit")
        if not isinstance(signature_header, str):
            raise PaymentSandboxError("signature header is required")
        match = _SIGNATURE_RE.fullmatch(signature_header)
        if match is None:
            raise PaymentSandboxError("malformed sandbox signature header")
        if len(match.group(1)) > 12:
            raise PaymentSandboxError("signature timestamp is out of range")
        timestamp = int(match.group(1))
        supplied_digest = match.group(2)
        current_time = int(time.time()) if now is None else now
        if type(current_time) is not int or current_time < 0:
            raise PaymentSandboxError("current time must be a non-negative integer")
        if abs(current_time - timestamp) > self._tolerance:
            raise PaymentSandboxError("webhook timestamp is outside the allowed freshness window")
        expected_header = sign_mock_webhook(raw_body, self._secret, timestamp)
        expected_digest = expected_header.rsplit("v1=", 1)[1]
        if not hmac.compare_digest(expected_digest, supplied_digest):
            raise PaymentSandboxError("invalid webhook signature")
        return timestamp

    @staticmethod
    def _parse_payload(raw_body: bytes, *, expected_timestamp: int) -> dict[str, Any]:
        try:
            payload = json.loads(raw_body.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise PaymentSandboxError("webhook body must be valid UTF-8 JSON") from exc
        if not isinstance(payload, dict) or set(payload) != {"event_id", "created_at", "type", "data"}:
            raise PaymentSandboxError("webhook payload has an invalid top-level shape")
        event_id = payload["event_id"]
        if not isinstance(event_id, str) or not event_id.strip() or len(event_id) > 128:
            raise PaymentSandboxError("event ID is invalid")
        if type(payload["created_at"]) is not int or payload["created_at"] != expected_timestamp:
            raise PaymentSandboxError("event creation time does not match the signed timestamp")
        if not isinstance(payload["type"], str) or payload["type"] not in _ALLOWED_OUTCOMES:
            raise PaymentSandboxError("unsupported mock payment event type")
        data = payload["data"]
        expected_keys = {
            "reference",
            "booking_id",
            "amount_idr",
            "currency",
            "transaction_reference",
        }
        if not isinstance(data, dict) or set(data) != expected_keys:
            raise PaymentSandboxError("webhook data has an invalid shape")
        for key in ("reference", "booking_id"):
            if not isinstance(data[key], str) or not data[key].strip() or len(data[key]) > 128:
                raise PaymentSandboxError(f"{key} is invalid")
        if type(data["amount_idr"]) is not int or not 0 < data["amount_idr"] <= MAX_IDR:
            raise PaymentSandboxError("amount must be a positive signed-BIGINT IDR integer")
        if data["currency"] != "IDR":
            raise PaymentSandboxError("sandbox supports IDR only")
        transaction_reference = data["transaction_reference"]
        if transaction_reference is not None and not isinstance(transaction_reference, str):
            raise PaymentSandboxError("transaction reference must be a string or null")
        return payload
