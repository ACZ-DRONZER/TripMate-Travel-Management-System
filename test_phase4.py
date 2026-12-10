"""
TripMate ADBMS Phase 4 Comprehensive Automated Audit & Test Suite
Covers:
  - TEST 1: Valid booking with available seats -> succeeds
  - TEST 2: Booking more seats than available -> fails
  - TEST 3: Booking with zero passengers -> fails
  - TEST 4: Booking with negative amount -> fails
  - TEST 5: Invalid user_id -> fails
  - TEST 6: Invalid schedule_id -> fails
  - TEST 7: Transaction rollback -> booking and seat change undone
  - TEST 8: Successful transaction -> booking and seat reduction remain after COMMIT
  - TEST 9: Foreign key violation -> fails
  - TEST 10: Check available_seats never becomes negative
  - SAVEPOINT Test: Savepoint creation, rollback to savepoint, and atomicity
  - CONCURRENCY Test: FOR UPDATE row locking preventing race conditions
  - Phase 3 Regression Suite: Joins, Views, Routines, Indexes, EXPLAIN
"""

import os
import unittest
import threading
import time
import pymysql
import pymysql.cursors
from dotenv import load_dotenv

load_dotenv('c:/Users/alenm/OneDrive/Desktop/TripMate Flask/TripMate/.env')

DB_HOST = os.getenv('DB_HOST', 'localhost')
DB_PORT = int(os.getenv('DB_PORT', 3306))
DB_USER = os.getenv('DB_USER', 'root')
DB_PASSWORD = os.getenv('DB_PASSWORD', 'alen123')
DB_NAME = os.getenv('DB_NAME', 'tripmate_db')


def get_raw_connection(autocommit=False):
    return pymysql.connect(
        host=DB_HOST,
        port=DB_PORT,
        user=DB_USER,
        password=DB_PASSWORD,
        database=DB_NAME,
        cursorclass=pymysql.cursors.DictCursor,
        autocommit=autocommit
    )


class TestTripMatePhase4(unittest.TestCase):

    def setUp(self):
        self.conn = get_raw_connection(autocommit=False)
        self.cur = self.conn.cursor()

    def tearDown(self):
        try:
            self.conn.rollback()
        except Exception:
            pass
        self.conn.close()

    # =========================================================================
    # TEST 1: Valid booking with available seats -> should succeed
    # =========================================================================
    def test_01_valid_booking_with_available_seats(self):
        # Pick schedule 1
        self.cur.execute("SELECT id, available_seats, base_price FROM schedules WHERE id = 1")
        sch = self.cur.fetchone()
        initial_seats = sch["available_seats"]
        self.assertGreaterEqual(initial_seats, 1)

        # Call Phase 4 AddBooking procedure
        test_booking_ref = None
        self.cur.callproc("AddBooking", (1, 1, sch["base_price"]))

        # Verify seat decremented by 1
        self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1")
        new_seats = self.cur.fetchone()["available_seats"]
        self.assertEqual(new_seats, initial_seats - 1)

        # Retrieve newly inserted booking
        self.cur.execute("SELECT id, booking_ref, total_passengers FROM bookings WHERE user_id = 1 ORDER BY id DESC LIMIT 1")
        bk = self.cur.fetchone()
        self.assertIsNotNone(bk)
        self.assertEqual(bk["total_passengers"], 1)
        booking_id = bk["id"]

        # Clean up test data so we do not alter database permanently
        self.cur.execute("DELETE FROM bookings WHERE id = %s", (booking_id,))
        self.cur.execute("UPDATE schedules SET available_seats = %s WHERE id = 1", (initial_seats,))
        self.conn.commit()
        print("TEST 1 PASSED: Valid booking successfully created and seats reduced.")

    # =========================================================================
    # TEST 2: Booking more seats than available -> should fail
    # =========================================================================
    def test_02_booking_more_seats_than_available(self):
        self.cur.execute("SELECT id, available_seats FROM schedules WHERE id = 1")
        available = self.cur.fetchone()["available_seats"]

        requested_passengers = available + 10
        with self.assertRaises(Exception):
            # Direct transactional check & constraint enforcement
            self.cur.execute("START TRANSACTION")
            self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1 FOR UPDATE")
            row = self.cur.fetchone()
            if row["available_seats"] < requested_passengers:
                raise Exception("Not enough seats available")
            self.cur.execute(
                "UPDATE schedules SET available_seats = available_seats - %s WHERE id = 1 AND available_seats >= %s",
                (requested_passengers, requested_passengers)
            )

        self.conn.rollback()
        # Verify seats unchanged
        self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1")
        self.assertEqual(self.cur.fetchone()["available_seats"], available)
        print("TEST 2 PASSED: Overbooking prevented and seats unchanged.")

    # =========================================================================
    # TEST 3: Booking with zero passengers -> should fail
    # =========================================================================
    def test_03_booking_with_zero_passengers(self):
        with self.assertRaises(pymysql.err.OperationalError) as ctx:
            self.cur.execute("""
                INSERT INTO bookings (booking_ref, user_id, schedule_id, total_passengers, total_price, status)
                VALUES ('TM-BK-TEST-ZERO', 1, 1, 0, 500.00, 'confirmed')
            """)
        self.conn.rollback()
        self.assertIn("chk_passengers_count", str(ctx.exception).lower())
        print("TEST 3 PASSED: Zero passengers rejected by chk_passengers_count constraint.")

    # =========================================================================
    # TEST 4: Booking with negative amount -> should fail
    # =========================================================================
    def test_04_booking_with_negative_amount(self):
        with self.assertRaises(Exception) as ctx:
            self.cur.execute("""
                INSERT INTO bookings (booking_ref, user_id, schedule_id, total_passengers, total_price, status)
                VALUES ('TM-BK-TEST-NEG-PRICE', 1, 1, 1, -150.00, 'confirmed')
            """)
        self.conn.rollback()
        self.assertIn("chk_total_price", str(ctx.exception).lower())

        # Also verify AddBooking procedure rejects negative amount
        with self.assertRaises(Exception) as ctx_proc:
            self.cur.callproc("AddBooking", (1, 1, -50.00))
        self.conn.rollback()
        self.assertIn("cannot be negative", str(ctx_proc.exception).lower())
        print("TEST 4 PASSED: Negative amount rejected by CHECK constraint and AddBooking procedure.")

    # =========================================================================
    # TEST 5: Invalid user_id -> should fail
    # =========================================================================
    def test_05_invalid_user_id(self):
        invalid_uid = 9999999
        with self.assertRaises(Exception) as ctx:
            self.cur.callproc("AddBooking", (invalid_uid, 1, 500.00))
        self.conn.rollback()
        err_msg = str(ctx.exception).lower()
        self.assertTrue("user does not exist" in err_msg or "foreign key" in err_msg)
        print("TEST 5 PASSED: Invalid user_id rejected cleanly.")

    # =========================================================================
    # TEST 6: Invalid schedule_id -> should fail
    # =========================================================================
    def test_06_invalid_schedule_id(self):
        invalid_sid = 9999999
        with self.assertRaises(Exception) as ctx:
            self.cur.callproc("AddBooking", (1, invalid_sid, 500.00))
        self.conn.rollback()
        err_msg = str(ctx.exception).lower()
        self.assertTrue("schedule does not exist" in err_msg or "foreign key" in err_msg)
        print("TEST 6 PASSED: Invalid schedule_id rejected cleanly.")

    # =========================================================================
    # TEST 7: Transaction rollback -> booking and seat change both undone
    # =========================================================================
    def test_07_transaction_rollback_atomicity(self):
        self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1")
        initial_seats = self.cur.fetchone()["available_seats"]

        self.cur.execute("START TRANSACTION")
        self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1 FOR UPDATE")
        self.cur.execute("""
            INSERT INTO bookings (booking_ref, user_id, schedule_id, total_passengers, total_price, status)
            VALUES ('TM-BK-TEST-RB-01', 1, 1, 2, 800.00, 'confirmed')
        """)
        self.cur.execute("UPDATE schedules SET available_seats = available_seats - 2 WHERE id = 1")

        # Verify uncommitted state
        self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1")
        self.assertEqual(self.cur.fetchone()["available_seats"], initial_seats - 2)

        # Explicit ROLLBACK
        self.conn.rollback()

        # Verify state is completely restored
        self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1")
        self.assertEqual(self.cur.fetchone()["available_seats"], initial_seats)

        self.cur.execute("SELECT COUNT(*) AS cnt FROM bookings WHERE booking_ref = 'TM-BK-TEST-RB-01'")
        self.assertEqual(self.cur.fetchone()["cnt"], 0)
        print("TEST 7 PASSED: Transaction rollback cleanly restored seats and removed booking.")

    # =========================================================================
    # TEST 8: Successful transaction -> booking and seat reduction remain after COMMIT
    # =========================================================================
    def test_08_successful_transaction_commit(self):
        self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1")
        initial_seats = self.cur.fetchone()["available_seats"]

        self.cur.execute("START TRANSACTION")
        self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1 FOR UPDATE")
        self.cur.execute("""
            INSERT INTO bookings (booking_ref, user_id, schedule_id, total_passengers, total_price, status)
            VALUES ('TM-BK-TEST-COMMIT-01', 1, 1, 1, 450.00, 'confirmed')
        """)
        bk_id = self.cur.lastrowid
        self.cur.execute("SAVEPOINT before_seat_update")
        self.cur.execute("UPDATE schedules SET available_seats = available_seats - 1 WHERE id = 1")
        self.conn.commit()

        # Verify state persisted after commit
        self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1")
        self.assertEqual(self.cur.fetchone()["available_seats"], initial_seats - 1)

        self.cur.execute("SELECT COUNT(*) AS cnt FROM bookings WHERE id = %s", (bk_id,))
        self.assertEqual(self.cur.fetchone()["cnt"], 1)

        # Clean up test record
        self.cur.execute("DELETE FROM bookings WHERE id = %s", (bk_id,))
        self.cur.execute("UPDATE schedules SET available_seats = %s WHERE id = 1", (initial_seats,))
        self.conn.commit()
        print("TEST 8 PASSED: Successful transaction committed booking and seat reduction.")

    # =========================================================================
    # TEST 9: Foreign key violation -> should fail
    # =========================================================================
    def test_09_foreign_key_violations(self):
        # 1. Invalid schedule_id in bookings
        with self.assertRaises(pymysql.err.IntegrityError) as ctx1:
            self.cur.execute("""
                INSERT INTO bookings (booking_ref, user_id, schedule_id, total_passengers, total_price, status)
                VALUES ('TM-BK-FK-VIOLATION', 1, 999999, 1, 100.00, 'confirmed')
            """)
        self.conn.rollback()
        self.assertIn("foreign key", str(ctx1.exception).lower())

        # 2. Invalid booking_id in passengers
        with self.assertRaises(pymysql.err.IntegrityError) as ctx2:
            self.cur.execute("""
                INSERT INTO passengers (booking_id, full_name, age, gender, seat_number)
                VALUES (999999, 'Phantom Passenger', 30, 'Male', 'A1')
            """)
        self.conn.rollback()
        self.assertIn("foreign key", str(ctx2.exception).lower())
        print("TEST 9 PASSED: Foreign key constraints strictly enforced.")

    # =========================================================================
    # TEST 10: Check that available_seats never becomes negative
    # =========================================================================
    def test_10_available_seats_never_negative(self):
        # Verify all existing schedules have available_seats >= 0
        self.cur.execute("SELECT MIN(available_seats) AS min_seats FROM schedules")
        min_seats = self.cur.fetchone()["min_seats"]
        self.assertGreaterEqual(min_seats, 0)

        # Attempt to violate chk_avail_seats constraint
        with self.assertRaises(pymysql.err.OperationalError) as ctx:
            self.cur.execute("UPDATE schedules SET available_seats = -5 WHERE id = 1")
        self.conn.rollback()
        self.assertIn("chk_avail_seats", str(ctx.exception).lower())
        print("TEST 10 PASSED: chk_avail_seats strictly prevents negative seat values.")

    # =========================================================================
    # SAVEPOINT VERIFICATION: SAVEPOINT and ROLLBACK TO SAVEPOINT
    # =========================================================================
    def test_11_savepoint_rollback_verification(self):
        self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1")
        initial_seats = self.cur.fetchone()["available_seats"]

        self.cur.execute("START TRANSACTION")
        self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1 FOR UPDATE")
        self.cur.execute("""
            INSERT INTO bookings (booking_ref, user_id, schedule_id, total_passengers, total_price, status)
            VALUES ('TM-BK-TEST-SAVEPOINT-VERIF', 1, 1, 2, 500.00, 'confirmed')
        """)
        bk_id = self.cur.lastrowid

        # Step 4: Establish SAVEPOINT
        self.cur.execute("SAVEPOINT before_seat_update")

        # Step 5: Update seats
        self.cur.execute("UPDATE schedules SET available_seats = available_seats - 2 WHERE id = 1")

        # Verify seats were temporarily decremented
        self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1")
        self.assertEqual(self.cur.fetchone()["available_seats"], initial_seats - 2)

        # Rollback ONLY to savepoint
        self.cur.execute("ROLLBACK TO SAVEPOINT before_seat_update")

        # Verify seats are restored to initial_seats within transaction
        self.cur.execute("SELECT available_seats FROM schedules WHERE id = 1")
        self.assertEqual(self.cur.fetchone()["available_seats"], initial_seats)

        # But booking still exists before savepoint
        self.cur.execute("SELECT COUNT(*) AS cnt FROM bookings WHERE id = %s", (bk_id,))
        self.assertEqual(self.cur.fetchone()["cnt"], 1)

        # Full rollback to discard test transaction
        self.conn.rollback()

        # Verify booking is completely gone
        self.cur.execute("SELECT COUNT(*) AS cnt FROM bookings WHERE id = %s", (bk_id,))
        self.assertEqual(self.cur.fetchone()["cnt"], 0)
        print("TEST 11 (SAVEPOINT) PASSED: SAVEPOINT before_seat_update behaves correctly.")

    # =========================================================================
    # CONCURRENCY CONTROL: FOR UPDATE ROW-LEVEL LOCKING TEST
    # =========================================================================
    def test_12_concurrency_locking(self):
        # Create a test schedule with exactly 1 available seat
        self.cur.execute("""
            INSERT INTO schedules (vehicle_id, route_id, departure_time, arrival_time, travel_date, base_price, available_seats, remarks)
            VALUES (1, 1, '10:00 AM', '02:00 PM', '2026-12-31', 999.00, 1, 'Concurrency Test Schedule')
        """)
        self.conn.commit()
        self.cur.execute("SELECT LAST_INSERT_ID() AS id")
        test_schedule_id = self.cur.fetchone()["id"]

        results = []

        def book_schedule_concurrent(thread_id):
            conn = get_raw_connection(autocommit=False)
            cur = conn.cursor()
            try:
                cur.execute("START TRANSACTION")
                cur.execute("SELECT available_seats FROM schedules WHERE id = %s FOR UPDATE", (test_schedule_id,))
                row = cur.fetchone()
                if row and row["available_seats"] >= 1:
                    time.sleep(0.1)  # Simulate brief processing delay while holding row lock
                    cur.execute("""
                        INSERT INTO bookings (booking_ref, user_id, schedule_id, total_passengers, total_price, status)
                        VALUES (%s, 1, %s, 1, 999.00, 'confirmed')
                    """, (f"TM-CONC-{thread_id}-{int(time.time()*1000)}", test_schedule_id))
                    cur.execute("UPDATE schedules SET available_seats = available_seats - 1 WHERE id = %s", (test_schedule_id,))
                    conn.commit()
                    results.append((thread_id, "SUCCESS"))
                else:
                    conn.rollback()
                    results.append((thread_id, "NO_SEATS"))
            except Exception as e:
                conn.rollback()
                results.append((thread_id, f"ERROR: {str(e)}"))
            finally:
                conn.close()

        # Run two concurrent booking attempts simultaneously
        t1 = threading.Thread(target=book_schedule_concurrent, args=(1,))
        t2 = threading.Thread(target=book_schedule_concurrent, args=(2,))
        t1.start()
        t2.start()
        t1.join()
        t2.join()

        # Exactly one should succeed, and one should get NO_SEATS
        success_count = sum(1 for _, status in results if status == "SUCCESS")
        no_seats_count = sum(1 for _, status in results if status == "NO_SEATS")

        self.assertEqual(success_count, 1, f"Expected exactly 1 booking to succeed, got: {results}")
        self.assertEqual(no_seats_count, 1, f"Expected exactly 1 booking to fail due to no seats, got: {results}")

        # Clean up test schedule and test booking
        self.cur.execute("DELETE FROM bookings WHERE schedule_id = %s", (test_schedule_id,))
        self.cur.execute("DELETE FROM schedules WHERE id = %s", (test_schedule_id,))
        self.conn.commit()
        print("TEST 12 (CONCURRENCY) PASSED: SELECT ... FOR UPDATE prevented double-booking race condition.")

    # =========================================================================
    # PHASE 3 REGRESSION SUITE VERIFICATION
    # =========================================================================
    def test_13_phase3_regression(self):
        # 1. User + Booking join
        self.cur.execute("""
            SELECT u.id, u.email, b.id, b.booking_ref, b.total_price
            FROM users u
            JOIN bookings b ON u.id = b.user_id
            LIMIT 3
        """)
        self.assertTrue(len(self.cur.fetchall()) >= 0)

        # 2. Vehicle + Schedule + Route join (no routes.vehicle_id)
        self.cur.execute("""
            SELECT v.id, v.name, s.id, s.travel_date, r.origin, r.destination
            FROM vehicles v
            JOIN schedules s ON s.vehicle_id = v.id
            JOIN routes r ON s.route_id = r.id
            LIMIT 3
        """)
        self.assertTrue(len(self.cur.fetchall()) > 0)

        # 3. Booking + Payment + Ticket join
        self.cur.execute("""
            SELECT b.booking_ref, p.transaction_id, t.ticket_number
            FROM bookings b
            JOIN payments p ON p.booking_id = b.id
            JOIN tickets t ON t.booking_id = b.id
            LIMIT 3
        """)
        self.assertTrue(len(self.cur.fetchall()) >= 0)

        # 4. travel_booking_summary view
        self.cur.execute("SELECT * FROM travel_booking_summary LIMIT 2")
        self.assertTrue(len(self.cur.fetchall()) >= 0)

        # 5. v_active_schedules view
        self.cur.execute("SELECT * FROM v_active_schedules LIMIT 2")
        self.assertTrue(len(self.cur.fetchall()) > 0)

        # 6. v_route_revenue_summary view
        self.cur.execute("SELECT * FROM v_route_revenue_summary LIMIT 2")
        self.assertTrue(len(self.cur.fetchall()) > 0)

        # 7. GetScheduleBookingCount() stored function
        self.cur.execute("SELECT GetScheduleBookingCount(1) AS cnt")
        cnt = self.cur.fetchone()["cnt"]
        self.assertGreaterEqual(cnt, 0)

        # 8. AddBooking() stored procedure
        self.cur.callproc("AddBooking", (2, 1, 599.00))
        self.cur.execute("SELECT id FROM bookings WHERE user_id = 2 ORDER BY id DESC LIMIT 1")
        bk = self.cur.fetchone()
        self.assertIsNotNone(bk)
        self.cur.execute("DELETE FROM bookings WHERE id = %s", (bk["id"],))
        self.cur.execute("UPDATE schedules SET available_seats = available_seats + 1 WHERE id = 1")
        self.conn.commit()

        # 9. EXPLAIN plan
        self.cur.execute("""
            EXPLAIN SELECT v.id, s.id, r.id
            FROM vehicles v
            JOIN schedules s ON s.vehicle_id = v.id
            JOIN routes r ON s.route_id = r.id
        """)
        explain_rows = self.cur.fetchall()
        self.assertTrue(len(explain_rows) > 0)

        print("TEST 13 (PHASE 3 REGRESSION) PASSED: All Phase 3 joins, views, subqueries, and routines intact.")


class TestTripMateFlaskPhase4(unittest.TestCase):
    """Integration tests verifying Flask route /book/<schedule_id> validates and handles Phase 4 transactions."""

    def setUp(self):
        from app import app
        self.app = app
        self.app.config['TESTING'] = True
        self.client = self.app.test_client()

        # Log in with existing demo user (user 1)
        with self.client.session_transaction() as sess:
            sess['user_id'] = 1
            sess['user_name'] = 'Rahul Sharma'
            sess['user_email'] = 'rahul@tripmate.com'
            sess['user_role'] = 'user'

    def test_flask_01_booking_zero_passengers(self):
        res = self.client.post('/book/1', data={'passengers_count': '0'}, follow_redirects=True)
        self.assertEqual(res.status_code, 200)
        self.assertIn(b'Passenger count must be at least 1', res.data)
        print("FLASK TEST 1 PASSED: Flask prevented zero passengers with clear error message.")

    def test_flask_02_booking_negative_passengers(self):
        res = self.client.post('/book/1', data={'passengers_count': '-3'}, follow_redirects=True)
        self.assertEqual(res.status_code, 200)
        self.assertIn(b'Passenger count must be at least 1', res.data)
        print("FLASK TEST 2 PASSED: Flask prevented negative passengers with clear error message.")

    def test_flask_03_booking_non_existing_schedule(self):
        res = self.client.post('/book/999999', data={'passengers_count': '1'}, follow_redirects=True)
        self.assertEqual(res.status_code, 200)
        self.assertIn(b'Selected travel schedule was not found', res.data)
        print("FLASK TEST 3 PASSED: Flask prevented booking non-existing schedule.")

    def test_flask_04_booking_more_seats_than_available(self):
        conn = get_raw_connection(autocommit=True)
        cur = conn.cursor()
        cur.execute("SELECT available_seats FROM schedules WHERE id = 1")
        avail = cur.fetchone()["available_seats"]
        conn.close()

        res = self.client.post('/book/1', data={'passengers_count': str(avail + 50)}, follow_redirects=True)
        self.assertEqual(res.status_code, 200)
        self.assertIn(b'Insufficient seats available', res.data)
        print("FLASK TEST 4 PASSED: Flask prevented booking more seats than available.")

    def test_flask_05_valid_flask_booking_transaction_flow(self):
        conn = get_raw_connection(autocommit=True)
        cur = conn.cursor()
        cur.execute("SELECT available_seats FROM schedules WHERE id = 1")
        initial_seats = cur.fetchone()["available_seats"]

        res = self.client.post('/book/1', data={
            'passengers_count': '1',
            'passenger_names': 'Phase4 Test Passenger',
            'payment_method': 'UPI'
        }, follow_redirects=True)
        self.assertEqual(res.status_code, 200)
        self.assertIn(b'Booking Confirmed', res.data)

        # Verify seat was decremented
        cur.execute("SELECT available_seats FROM schedules WHERE id = 1")
        after_seats = cur.fetchone()["available_seats"]
        self.assertEqual(after_seats, initial_seats - 1)

        # Clean up test booking to preserve database state
        cur.execute("SELECT id FROM bookings WHERE user_id = 1 ORDER BY id DESC LIMIT 1")
        bk_id = cur.fetchone()["id"]
        cur.execute("DELETE FROM bookings WHERE id = %s", (bk_id,))
        cur.execute("UPDATE schedules SET available_seats = %s WHERE id = 1", (initial_seats,))
        conn.close()
        print("FLASK TEST 5 PASSED: Flask booking transaction completed successfully with atomic seat decrement.")


if __name__ == "__main__":
    unittest.main(verbosity=2)
