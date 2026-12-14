from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone, timedelta
import unittest

from scripts.domain_invariants import (
    AuthorizationError,
    BookingIdempotencyRegistry,
    IdempotencyConflict,
    JournalEntry,
    JournalLine,
    LedgerBook,
    LedgerInvariantError,
    ProviderAccount,
    booking_request_fingerprint,
    require_verified_provider,
    review_provider_application,
    submit_provider_application,
    validate_journal,
)


class ProviderAuthorizationTests(unittest.TestCase):
    def test_application_does_not_grant_provider_role(self):
        account = submit_provider_application(ProviderAccount())
        self.assertEqual(account, ProviderAccount("customer", "pending"))
        with self.assertRaises(AuthorizationError):
            require_verified_provider(account)

    def test_untrusted_actor_cannot_approve_provider(self):
        pending = submit_provider_application(ProviderAccount())
        with self.assertRaises(AuthorizationError):
            review_provider_application(
                pending, approved=True, actor_is_trusted_admin=False
            )

    def test_trusted_approval_grants_verified_provider_state(self):
        pending = submit_provider_application(ProviderAccount())
        approved = review_provider_application(
            pending, approved=True, actor_is_trusted_admin=True
        )
        self.assertEqual(approved, ProviderAccount("provider", "verified"))
        require_verified_provider(approved)

    def test_rejection_does_not_grant_provider_role(self):
        pending = submit_provider_application(ProviderAccount())
        rejected = review_provider_application(
            pending, approved=False, actor_is_trusted_admin=True
        )
        self.assertEqual(rejected, ProviderAccount("customer", "rejected"))
        with self.assertRaises(AuthorizationError):
            require_verified_provider(rejected)

    def test_customer_with_forged_verified_flag_is_not_provider(self):
        with self.assertRaises(AuthorizationError):
            require_verified_provider(ProviderAccount("customer", "verified"))


class BookingIdempotencyTests(unittest.TestCase):
    def setUp(self):
        self.registry = BookingIdempotencyRegistry()
        self.key = "a4d6b4aa-d09d-4514-a61e-4e18f3d827cf"
        self.fingerprint = "a" * 64

    def test_retry_returns_original_booking_without_second_create(self):
        calls = []
        create = lambda: calls.append("created") or "booking-1"
        first = self.registry.execute(
            customer_id="customer-1", idempotency_key=self.key,
            request_fingerprint=self.fingerprint, create_booking=create
        )
        second = self.registry.execute(
            customer_id="customer-1", idempotency_key=self.key,
            request_fingerprint=self.fingerprint, create_booking=create
        )
        self.assertEqual((first, second), ("booking-1", "booking-1"))
        self.assertEqual(len(calls), 1)

    def test_same_key_with_changed_payload_is_rejected(self):
        self.registry.execute(
            customer_id="customer-1", idempotency_key=self.key,
            request_fingerprint=self.fingerprint, create_booking=lambda: "booking-1"
        )
        with self.assertRaises(IdempotencyConflict):
            self.registry.execute(
                customer_id="customer-1", idempotency_key=self.key,
                request_fingerprint="b" * 64, create_booking=lambda: "booking-2"
            )

    def test_key_is_scoped_to_customer(self):
        first = self.registry.execute(
            customer_id="customer-1", idempotency_key=self.key,
            request_fingerprint=self.fingerprint, create_booking=lambda: "booking-1"
        )
        second = self.registry.execute(
            customer_id="customer-2", idempotency_key=self.key,
            request_fingerprint=self.fingerprint, create_booking=lambda: "booking-2"
        )
        self.assertNotEqual(first, second)

    def test_failed_create_does_not_reserve_key(self):
        def fail():
            raise RuntimeError("simulated database failure")
        with self.assertRaises(RuntimeError):
            self.registry.execute(
                customer_id="customer-1", idempotency_key=self.key,
                request_fingerprint=self.fingerprint, create_booking=fail
            )
        result = self.registry.execute(
            customer_id="customer-1", idempotency_key=self.key,
            request_fingerprint=self.fingerprint, create_booking=lambda: "booking-1"
        )
        self.assertEqual(result, "booking-1")

    def test_concurrent_same_key_executes_create_once(self):
        calls = []
        def create():
            calls.append(1)
            return "booking-concurrent"
        def submit(_):
            return self.registry.execute(
                customer_id="customer-1", idempotency_key=self.key,
                request_fingerprint=self.fingerprint, create_booking=create
            )
        with ThreadPoolExecutor(max_workers=12) as pool:
            results = list(pool.map(submit, range(40)))
        self.assertEqual(set(results), {"booking-concurrent"})
        self.assertEqual(len(calls), 1)

    def test_invalid_uuid_is_rejected(self):
        with self.assertRaises(ValueError):
            self.registry.execute(
                customer_id="customer-1", idempotency_key="not-a-uuid",
                request_fingerprint=self.fingerprint, create_booking=lambda: "booking-1"
            )

    def test_fingerprint_normalizes_timezone_to_same_utc_instant(self):
        utc_time = datetime(2026, 12, 14, 10, 0, tzinfo=timezone.utc)
        offset_time = utc_time.astimezone(timezone(timedelta(hours=7)))
        kwargs = dict(
            service_id="service-1", normalized_address="Jl. Merdeka 1",
            normalized_notes="call on arrival"
        )
        self.assertEqual(
            booking_request_fingerprint(scheduled_at=utc_time, **kwargs),
            booking_request_fingerprint(scheduled_at=offset_time, **kwargs),
        )

    def test_fingerprint_excludes_server_price_by_contract(self):
        scheduled = datetime(2026, 12, 14, 10, 0, tzinfo=timezone.utc)
        fingerprint = booking_request_fingerprint(
            service_id="service-1", scheduled_at=scheduled,
            normalized_address="Jl. Merdeka 1", normalized_notes=""
        )
        self.assertEqual(len(fingerprint), 64)


class LedgerInvariantTests(unittest.TestCase):
    def valid_entry(self, source="payment-1"):
        return JournalEntry(
            source_event_id=source,
            currency="IDR",
            lines=(
                JournalLine("processor-clearing", debit=86250),
                JournalLine("provider-payable", credit=75000),
                JournalLine("platform-fee", credit=11250),
            ),
        )

    def test_balanced_entry_is_valid(self):
        validate_journal(self.valid_entry())

    def test_unbalanced_entry_is_rejected(self):
        entry = JournalEntry(
            "payment-1", "IDR",
            (JournalLine("cash", debit=100), JournalLine("revenue", credit=99)),
        )
        with self.assertRaises(LedgerInvariantError):
            validate_journal(entry)

    def test_line_with_both_sides_populated_is_rejected(self):
        entry = JournalEntry(
            "payment-1", "IDR",
            (JournalLine("account-a", debit=10, credit=10), JournalLine("account-b", credit=10)),
        )
        with self.assertRaises(LedgerInvariantError):
            validate_journal(entry)

    def test_float_and_bool_amounts_are_rejected(self):
        for amount in (10.5, True, -1):
            entry = JournalEntry(
                "payment-1", "IDR",
                (JournalLine("cash", debit=amount), JournalLine("revenue", credit=10)),
            )
            with self.subTest(amount=amount), self.assertRaises(LedgerInvariantError):
                validate_journal(entry)

    def test_duplicate_source_event_is_idempotent(self):
        book = LedgerBook()
        entry = self.valid_entry()
        self.assertIs(book.post(entry), entry)
        self.assertIs(book.post(entry), entry)
        self.assertEqual(len(book.entries), 1)

    def test_duplicate_source_with_different_amount_is_rejected(self):
        book = LedgerBook()
        book.post(self.valid_entry())
        altered = JournalEntry(
            "payment-1", "IDR",
            (JournalLine("processor-clearing", debit=86251),
             JournalLine("provider-payable", credit=75000),
             JournalLine("platform-fee", credit=11251)),
        )
        with self.assertRaises(IdempotencyConflict):
            book.post(altered)

    def test_entries_exposed_as_immutable_tuple(self):
        book = LedgerBook()
        book.post(self.valid_entry())
        self.assertIsInstance(book.entries, tuple)
        with self.assertRaises(AttributeError):
            book.entries.append(self.valid_entry("payment-2"))


if __name__ == "__main__":
    unittest.main()
