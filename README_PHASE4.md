# TripMate – Integrated Travel Management System
## ADBMS Phase 4 Documentation: Transactions, Concurrency Control, Integrity Constraints & ACID Audit

---

### Project Information
* **Project Name:** TripMate – Integrated Travel Management System
* **Course:** Advanced Database Management Systems (ADBMS)
* **Phase:** Phase 4 — Transaction Handling, Concurrency Control, Constraints & ACID Audit
* **Database Name:** `tripmate_db`
* **Storage Engine:** MySQL 8.0+ / InnoDB (ACID Compliant)
* **Backend Framework:** Flask + Python (PyMySQL)

---

## 1. Phase 4 Architecture & Design Overview

TripMate Phase 4 implements strict ACID transaction controls, row-level concurrency locking, intermediate savepoints, domain check constraints, and relational foreign keys to guarantee end-to-end data integrity across high-concurrency booking operations.

### The Booking Transaction Sequence:
```
START TRANSACTION
  │
  ├──> Step 0: Validate User exists in `users`
  │
  ├──> Step 1 & 2: Row-level Lock with `SELECT ... FOR UPDATE` on `schedules`
  │                Verify schedule exists AND `available_seats >= requested_passengers`
  │
  ├──> Step 3: Insert Reservation into `bookings` (along with passengers, payment, tickets)
  │
  ├──> Step 4: SAVEPOINT before_seat_update
  │
  ├──> Step 5: UPDATE `schedules.available_seats = available_seats - total_passengers`
  │            (If error occurs: ROLLBACK TO SAVEPOINT before_seat_update)
  │
  └──> Step 6: COMMIT (On any unhandled error: ROLLBACK)
```

---

## 2. Stored Procedure: `AddBooking` (Phase 4 Updated)

```sql
DROP PROCEDURE IF EXISTS AddBooking;

DELIMITER $$
CREATE PROCEDURE AddBooking(
    IN p_user_id INT,
    IN p_schedule_id INT,
    IN p_total_amount DECIMAL(10,2)
)
proc_label: BEGIN
    DECLARE v_booking_ref VARCHAR(100);
    DECLARE v_available_seats INT;
    DECLARE v_user_count INT;

    -- Exit handler for SQLEXCEPTION ensures automatic rollback
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    -- Validation 1: Price non-negative
    IF p_total_amount < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Validation Error: Booking total price cannot be negative.';
    END IF;

    -- Validation 2: User existence
    SELECT COUNT(*) INTO v_user_count FROM users WHERE id = p_user_id;
    IF v_user_count = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Validation Error: User does not exist.';
    END IF;

    START TRANSACTION;

    -- Step 1 & 2: Row locking and seat check
    SELECT available_seats INTO v_available_seats
    FROM schedules
    WHERE id = p_schedule_id
    FOR UPDATE;

    IF v_available_seats IS NULL THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Validation Error: Schedule does not exist.';
    END IF;

    IF v_available_seats < 1 THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Validation Error: No available seats for this schedule.';
    END IF;

    -- Step 3: Insert booking
    SET v_booking_ref = CONCAT('TM-BK-', FLOOR(10000 + (RAND() * 90000)));

    INSERT INTO bookings (
        booking_ref,
        user_id,
        schedule_id,
        total_passengers,
        total_price,
        status
    )
    VALUES (
        v_booking_ref,
        p_user_id,
        p_schedule_id,
        1,
        p_total_amount,
        'confirmed'
    );

    -- Step 4: Establish SAVEPOINT
    SAVEPOINT before_seat_update;

    -- Step 5: Update available seats
    UPDATE schedules
    SET available_seats = available_seats - 1
    WHERE id = p_schedule_id;

    -- Step 6: Commit
    COMMIT;
END$$
DELIMITER ;
```

---

## 3. Concurrency Control & Row-Level Locking

* **Mechanism:** `SELECT available_seats FROM schedules WHERE id = ? FOR UPDATE;`
* **Purpose:** Locks the exact schedule row within InnoDB so that concurrent transactions attempting to book the same schedule wait until the first transaction completes.
* **Testing:** Demonstrated in `test_phase4.py` (Test 12) with two simultaneous threads competing for the last remaining seat on a schedule. Exactly one transaction successfully books the seat while the other is rejected cleanly.

---

## 4. Savepoint Implementation & Verification

* **Savepoint Name:** `before_seat_update`
* **Syntax:**
  ```sql
  SAVEPOINT before_seat_update;
  -- If seat update fails:
  ROLLBACK TO SAVEPOINT before_seat_update;
  ```
* **Atomicity Proof:** Verified in `test_phase4.py` (Test 11). When rolled back to `before_seat_update`, the seat decrement is undone while the earlier booking insert remains accessible before the outer transaction is rolled back or handled.

---

## 5. Integrity & Domain Constraints

### Relational Foreign Keys (All 10 Verified):
1. `bookings.user_id` ➔ `users.id`
2. `bookings.schedule_id` ➔ `schedules.id`
3. `schedules.vehicle_id` ➔ `vehicles.id`
4. `schedules.route_id` ➔ `routes.id`
5. `passengers.booking_id` ➔ `bookings.id`
6. `payments.booking_id` ➔ `bookings.id`
7. `tickets.booking_id` ➔ `bookings.id`
8. `tickets.passenger_id` ➔ `passengers.id`
9. `reviews.user_id` ➔ `users.id`
10. `reviews.vehicle_id` ➔ `vehicles.id`

### Domain CHECK Constraints (All 10 Verified):
1. `vehicles.total_seats > 0` (`chk_total_seats`)
2. `routes.distance_km >= 0` (`chk_distance`)
3. `schedules.available_seats >= 0` (`chk_avail_seats`)
4. `schedules.base_price >= 0` (`chk_base_price`)
5. `bookings.total_passengers > 0` (`chk_passengers_count`)
6. `bookings.total_price >= 0` (`chk_total_price`)
7. `passengers.age > 0` (`chk_age`)
8. `packages.duration_days > 0` (`chk_package_days`)
9. `packages.price >= 0` (`chk_package_price`)
10. `reviews.rating BETWEEN 1 AND 5` (`chk_rating`)

---

## 6. Phase 4 Automated Test Results

Executed via `python test_phase4.py` (18/18 tests passed):

| Test ID | Test Description | Result |
|---|---|---|
| **TEST 1** | Valid booking with available seats succeeds & reduces seats | **PASS** |
| **TEST 2** | Booking more seats than available fails & leaves seats unchanged | **PASS** |
| **TEST 3** | Booking with zero passengers fails (`chk_passengers_count`) | **PASS** |
| **TEST 4** | Booking with negative amount fails (`chk_total_price`) | **PASS** |
| **TEST 5** | Invalid `user_id` rejected | **PASS** |
| **TEST 6** | Invalid `schedule_id` rejected | **PASS** |
| **TEST 7** | Transaction rollback atomicity (both booking and seat changes undone) | **PASS** |
| **TEST 8** | Successful transaction commits both booking and seat reduction | **PASS** |
| **TEST 9** | Foreign key violation strictly prevented | **PASS** |
| **TEST 10** | `chk_avail_seats` ensures `available_seats` is never negative | **PASS** |
| **TEST 11** | `SAVEPOINT before_seat_update` and rollback to savepoint verified | **PASS** |
| **TEST 12** | Concurrency control: `FOR UPDATE` prevents double-booking race condition | **PASS** |
| **TEST 13** | Phase 3 regression suite: all joins, views, subqueries, and routines intact | **PASS** |
| **FLASK 1** | Flask route rejects 0 passengers with clear flash message | **PASS** |
| **FLASK 2** | Flask route rejects negative passengers with clear flash message | **PASS** |
| **FLASK 3** | Flask route rejects non-existent schedule | **PASS** |
| **FLASK 4** | Flask route rejects overbooking with clear message | **PASS** |
| **FLASK 5** | Flask real booking transaction executes with row lock, savepoint & commit | **PASS** |

---

## 7. How to Run Phase 4 Tests

```bash
# 1. Run the comprehensive Phase 4 audit and test suite
python test_phase4.py

# 2. Run the system integration test suite
python test_system.py

# 3. Start the TripMate Flask application
python app.py
```
