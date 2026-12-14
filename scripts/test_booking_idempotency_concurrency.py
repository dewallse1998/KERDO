"""Verify idempotent booking under real concurrent PostgreSQL sessions.

Runs only against the disposable local Supabase database started by CI.
Creates synthetic users/provider/listing, submits one request concurrently
from independent authenticated sessions, verifies one booking and its price
snapshot, and removes the fixtures.
"""

from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
import os
from threading import Barrier
from uuid import uuid4

import psycopg2


def connect(db_dsn: str):
    return psycopg2.connect(db_dsn, connect_timeout=15)


def main() -> int:
    db_dsn = os.environ.get("KERDO_DATABASE_URL")
    if not db_dsn:
        raise SystemExit("KERDO_DATABASE_URL is required")

    customer_id = uuid4()
    provider_id = uuid4()
    idempotency_key = uuid4()
    scheduled_at = datetime.now(timezone.utc) + timedelta(days=2)
    service_id = None
    worker_count = 12
    barrier = Barrier(worker_count)
    admin = connect(db_dsn)

    try:
        with admin:
            with admin.cursor() as cursor:
                cursor.execute(
                    """
                    insert into auth.users (
                        id, aud, role, email, encrypted_password,
                        email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
                        created_at, updated_at
                    ) values
                    (%s, 'authenticated', 'authenticated', %s, '',
                     now(), '{"provider":"email"}'::jsonb, '{}'::jsonb, now(), now()),
                    (%s, 'authenticated', 'authenticated', %s, '',
                     now(), '{"provider":"email"}'::jsonb, '{}'::jsonb, now(), now())
                    """,
                    (
                        str(customer_id),
                        f"{customer_id}@example.invalid",
                        str(provider_id),
                        f"{provider_id}@example.invalid",
                    ),
                )
                cursor.execute(
                    """
                    insert into kerdo_private.user_roles (user_id, role, granted_by)
                    values (%s, 'provider', %s)
                    """,
                    (str(provider_id), str(provider_id)),
                )
                cursor.execute(
                    """
                    insert into public.kerdo_provider_accounts (user_id, approved_by)
                    values (%s, %s)
                    """,
                    (str(provider_id), str(provider_id)),
                )
                cursor.execute(
                    """
                    insert into public.kerdo_service_listings (
                        provider_user_id, title, description, base_price_idr
                    ) values (%s, 'Concurrency fixture',
                              'Synthetic service for booking race test', 75000)
                    returning service_id
                    """,
                    (str(provider_id),),
                )
                service_id = cursor.fetchone()[0]

        def submit_once(_index: int) -> str:
            connection = connect(db_dsn)
            try:
                with connection:
                    with connection.cursor() as cursor:
                        cursor.execute("set local role authenticated")
                        cursor.execute("set local statement_timeout = '30s'")
                        cursor.execute("set local lock_timeout = '20s'")
                        cursor.execute(
                            "select set_config('request.jwt.claim.sub', %s, true)",
                            (str(customer_id),),
                        )
                        # Release all independent database sessions at once.
                        barrier.wait(timeout=20)
                        cursor.execute(
                            """
                            select public.kerdo_create_booking(
                                %s, %s, %s, %s, %s
                            )
                            """,
                            (
                                str(idempotency_key),
                                str(service_id),
                                scheduled_at,
                                "Concurrency test address, Denpasar",
                                "Synthetic concurrent retry",
                            ),
                        )
                        booking_id = cursor.fetchone()[0]
                return str(booking_id)
            finally:
                connection.close()

        with ThreadPoolExecutor(max_workers=worker_count) as pool:
            booking_ids = list(pool.map(submit_once, range(worker_count)))

        if len(set(booking_ids)) != 1:
            raise AssertionError(
                f"Concurrent calls returned {len(set(booking_ids))} distinct booking IDs"
            )

        with admin:
            with admin.cursor() as cursor:
                cursor.execute(
                    """
                    select count(*), min(booking_id::text), min(service_price_idr),
                           min(platform_fee_idr), min(customer_total_idr)
                    from public.kerdo_bookings
                    where customer_user_id = %s and service_id = %s
                    """,
                    (str(customer_id), str(service_id)),
                )
                count, booking_id, price, fee, total = cursor.fetchone()

                cursor.execute(
                    """
                    select count(*), min(booking_id::text)
                    from kerdo_private.booking_requests
                    where customer_user_id = %s and idempotency_key = %s
                    """,
                    (str(customer_id), str(idempotency_key)),
                )
                request_count, request_booking_id = cursor.fetchone()

        if count != 1 or request_count != 1:
            raise AssertionError(
                f"Expected one booking and one request row; got {count} and {request_count}"
            )
        if booking_id != booking_ids[0] or request_booking_id != booking_ids[0]:
            raise AssertionError("The idempotency row does not reference the returned booking")
        if (price, fee, total) != (75000, 11250, 86250):
            raise AssertionError(
                f"Unexpected immutable commission snapshot: {(price, fee, total)}"
            )

        print(
            f"PASS: {worker_count} concurrent PostgreSQL sessions produced one booking "
            f"({booking_ids[0]}); snapshot Rp75,000 + Rp11,250 = Rp86,250."
        )
        return 0
    finally:
        try:
            with admin:
                with admin.cursor() as cursor:
                    if service_id is not None:
                        cursor.execute(
                            """
                            delete from kerdo_private.booking_requests
                            where customer_user_id = %s
                            """,
                            (str(customer_id),),
                        )
                        # Booking lifecycle events are append-only for clients and
                        # intentionally restrict booking deletion. The privileged test
                        # fixture cleanup removes only its own synthetic audit rows first.
                        cursor.execute(
                            """
                            delete from public.kerdo_booking_events
                            where booking_id in (
                                select booking_id
                                from public.kerdo_bookings
                                where customer_user_id = %s or provider_user_id = %s
                            )
                            """,
                            (str(customer_id), str(provider_id)),
                        )
                        cursor.execute(
                            """
                            delete from public.kerdo_bookings
                            where customer_user_id = %s or provider_user_id = %s
                            """,
                            (str(customer_id), str(provider_id)),
                        )
                        cursor.execute(
                            "delete from public.kerdo_service_listings where service_id = %s",
                            (str(service_id),),
                        )
                    cursor.execute(
                        "delete from public.kerdo_provider_accounts where user_id = %s",
                        (str(provider_id),),
                    )
                    cursor.execute(
                        "delete from kerdo_private.user_roles where user_id = %s",
                        (str(provider_id),),
                    )
                    cursor.execute(
                        "delete from auth.users where id in (%s, %s)",
                        (str(customer_id), str(provider_id)),
                    )
        finally:
            admin.close()


if __name__ == "__main__":
    raise SystemExit(main())
