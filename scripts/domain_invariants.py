"""Reference oracles for Kerdo domain invariants.

These helpers are deliberately storage-agnostic test models. They do not
replace Supabase RLS, PostgreSQL constraints, trusted Edge Functions, or
transaction/concurrency tests against a real database.
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timezone
import hashlib
import json
import threading
from typing import Callable
from uuid import UUID


class AuthorizationError(PermissionError):
    """Raised when an untrusted actor attempts a privileged transition."""


class IdempotencyConflict(ValueError):
    """Raised when an idempotency key is reused for a different request."""


class LedgerInvariantError(ValueError):
    """Raised when a journal violates the reference ledger invariants."""


@dataclass(frozen=True)
class ProviderAccount:
    """Provider state loaded from an authoritative server-side record."""

    role: str = "customer"
    verification_status: str = "not_requested"


def submit_provider_application(account: ProviderAccount) -> ProviderAccount:
    """Submit onboarding without granting provider privileges."""
    if account.verification_status not in {"not_requested", "rejected"}:
        raise ValueError("provider application is not available from this state")
    return ProviderAccount(role="customer", verification_status="pending")


def review_provider_application(
    account: ProviderAccount, *, approved: bool, actor_is_trusted_admin: bool
) -> ProviderAccount:
    """Apply a verification decision only from trusted server/admin context."""
    if not actor_is_trusted_admin:
        raise AuthorizationError("provider verification requires trusted admin authority")
    if account.verification_status != "pending":
        raise ValueError("only pending applications can be reviewed")
    if approved:
        return ProviderAccount(role="provider", verification_status="verified")
    return ProviderAccount(role="customer", verification_status="rejected")


def require_verified_provider(account: ProviderAccount) -> None:
    """Guard a provider-only operation using an authoritative account record."""
    if account.role != "provider" or account.verification_status != "verified":
        raise AuthorizationError("operation requires a verified provider")


def booking_request_fingerprint(
    *,
    service_id: str,
    scheduled_at: datetime,
    normalized_address: str,
    normalized_notes: str,
) -> str:
    """Hash normalized booking intent; price and fees are intentionally excluded."""
    if not service_id.strip():
        raise ValueError("service_id must not be blank")
    if scheduled_at.tzinfo is None or scheduled_at.utcoffset() is None:
        raise ValueError("scheduled_at must be timezone-aware")
    if not normalized_address.strip():
        raise ValueError("normalized_address must not be blank")
    # Canonicalize the instant to UTC; caller supplies already-normalized text.
    payload = {
        "service_id": service_id,
        "scheduled_at_utc": scheduled_at.astimezone(timezone.utc).isoformat(
            timespec="microseconds"
        ),
        "normalized_address": normalized_address,
        "normalized_notes": normalized_notes,
    }
    encoded = json.dumps(
        payload, ensure_ascii=False, sort_keys=True, separators=(",", ":")
    ).encode("utf-8")
    return hashlib.sha256(encoded).hexdigest()


class BookingIdempotencyRegistry:
    """Thread-safe in-memory oracle for customer-scoped idempotent creation."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._records: dict[tuple[str, str], tuple[str, str]] = {}

    def execute(
        self,
        *,
        customer_id: str,
        idempotency_key: str,
        request_fingerprint: str,
        create_booking: Callable[[], str],
    ) -> str:
        if not customer_id.strip():
            raise ValueError("customer_id must not be blank")
        try:
            canonical_key = str(UUID(idempotency_key))
        except (ValueError, TypeError, AttributeError) as exc:
            raise ValueError("idempotency_key must be a UUID") from exc
        if len(request_fingerprint) != 64 or any(
            char not in "0123456789abcdef" for char in request_fingerprint
        ):
            raise ValueError("request_fingerprint must be a lowercase SHA-256 hex digest")

        scope = (customer_id, canonical_key)
        with self._lock:
            existing = self._records.get(scope)
            if existing is not None:
                stored_fingerprint, booking_id = existing
                if stored_fingerprint != request_fingerprint:
                    raise IdempotencyConflict(
                        "idempotency key already belongs to a different request"
                    )
                return booking_id

            # Persist only after successful creation; exceptions leave no reservation.
            booking_id = create_booking()
            if not isinstance(booking_id, str) or not booking_id.strip():
                raise ValueError("create_booking must return a non-blank booking ID")
            self._records[scope] = (request_fingerprint, booking_id)
            return booking_id


@dataclass(frozen=True)
class JournalLine:
    account_id: str
    debit: int = 0
    credit: int = 0


@dataclass(frozen=True)
class JournalEntry:
    source_event_id: str
    currency: str
    lines: tuple[JournalLine, ...]


def validate_journal(entry: JournalEntry) -> None:
    """Validate one-currency, positive-integer, balanced journal lines."""
    if not isinstance(entry.source_event_id, str) or not entry.source_event_id.strip():
        raise LedgerInvariantError("source_event_id must not be blank")
    if entry.currency != "IDR":
        raise LedgerInvariantError("reference model currently supports IDR only")
    if not isinstance(entry.lines, tuple):
        raise LedgerInvariantError("journal lines must be an immutable tuple")
    if len(entry.lines) < 2:
        raise LedgerInvariantError("a journal requires at least two lines")

    total_debit = 0
    total_credit = 0
    for line in entry.lines:
        if not isinstance(line, JournalLine):
            raise LedgerInvariantError("every journal line must be a JournalLine")
        if not isinstance(line.account_id, str) or not line.account_id.strip():
            raise LedgerInvariantError("account_id must not be blank")
        for amount in (line.debit, line.credit):
            if isinstance(amount, bool) or not isinstance(amount, int) or amount < 0:
                raise LedgerInvariantError("debit and credit must be non-negative integer rupiah")
        if (line.debit > 0) == (line.credit > 0):
            raise LedgerInvariantError("each line must have exactly one positive side")
        total_debit += line.debit
        total_credit += line.credit

    if total_debit != total_credit:
        raise LedgerInvariantError("journal debits and credits must balance")


class LedgerBook:
    """Append-only in-memory oracle with source-event idempotency."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._entries: list[JournalEntry] = []
        self._by_source: dict[str, JournalEntry] = {}

    @property
    def entries(self) -> tuple[JournalEntry, ...]:
        with self._lock:
            return tuple(self._entries)

    def post(self, entry: JournalEntry) -> JournalEntry:
        validate_journal(entry)
        with self._lock:
            existing = self._by_source.get(entry.source_event_id)
            if existing is not None:
                if existing != entry:
                    raise IdempotencyConflict(
                        "source event already posted with different journal lines"
                    )
                return existing
            self._by_source[entry.source_event_id] = entry
            self._entries.append(entry)
            return entry
