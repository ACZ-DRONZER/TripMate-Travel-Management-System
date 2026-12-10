-- ============================================================================
-- TRIPMATE – INTEGRATED TRAVEL MANAGEMENT SYSTEM
-- ADBMS PHASE 4: TRANSACTIONS, CONCURRENCY CONTROL, INTEGRITY CONSTRAINTS & ACID MASTER SCRIPT
-- ============================================================================
-- Database: tripmate_db
-- Technology: MySQL 8.0+ / InnoDB
-- Project: TripMate Flask + MySQL ADBMS Project
-- ============================================================================

USE tripmate_db;

-- ============================================================================
-- 1. TRIGGER AUDIT & CLEANUP
-- ============================================================================
-- In Phase 4, seat decrement is strictly managed explicitly within the ACID
-- booking transaction using a SAVEPOINT before the seat update (Step 4 & 5).
-- To prevent double-decrement and allow SAVEPOINT rollback to function correctly,
-- the legacy after-insert trigger must be dropped:
DROP TRIGGER IF EXISTS trg_after_booking_insert;


-- ============================================================================
-- 2. PHASE 4 UPDATED STORED PROCEDURE: AddBooking
-- ============================================================================
-- Incorporates:
--  - Input validation (user existence, non-negative amount)
--  - Row-level concurrency locking (SELECT ... FOR UPDATE)
--  - Schedule existence and seat availability checks
--  - Booking insert
--  - SAVEPOINT before_seat_update
--  - Atomic seat decrement
--  - SQLEXCEPTION handler with ROLLBACK & RESIGNAL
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

    -- SQLEXCEPTION handler ensures automatic rollback on failure
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    -- Validation 1: Ensure total_amount is non-negative
    IF p_total_amount < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Validation Error: Booking total price cannot be negative.';
    END IF;

    -- Validation 2: Ensure user exists in users table
    SELECT COUNT(*) INTO v_user_count FROM users WHERE id = p_user_id;
    IF v_user_count = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Validation Error: User does not exist.';
    END IF;

    -- START TRANSACTION for ACID booking creation
    START TRANSACTION;

    -- Step 1 & Step 2: Row locking (FOR UPDATE) & schedule/seat availability check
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

    -- Step 4: Establish SAVEPOINT before seat update
    SAVEPOINT before_seat_update;

    -- Step 5: Update available seats
    UPDATE schedules
    SET available_seats = available_seats - 1
    WHERE id = p_schedule_id;

    -- Step 6: Commit transaction
    COMMIT;
END$$
DELIMITER ;


-- ============================================================================
-- 3. TRANSACTION & CONCURRENCY DEMONSTRATIONS
-- ============================================================================

-- 3.A. Standard ACID Transaction Flow with Concurrency Lock and Commit
START TRANSACTION;

-- Step 1 & 2: Row lock on schedule 1
SELECT id, available_seats, base_price 
FROM schedules 
WHERE id = 1 
FOR UPDATE;

-- Step 3: Insert booking
INSERT INTO bookings (booking_ref, user_id, schedule_id, total_passengers, total_price, status)
VALUES ('TM-BK-TXNDEMO-01', 1, 1, 1, 599.00, 'confirmed');

-- Step 4: SAVEPOINT
SAVEPOINT before_seat_update;

-- Step 5: Update seats
UPDATE schedules 
SET available_seats = available_seats - 1 
WHERE id = 1 AND available_seats >= 1;

-- Step 6: Commit (or rollback for demonstration)
ROLLBACK;


-- 3.B. Savepoint Verification Flow: Rollback to Savepoint Demonstration
START TRANSACTION;

-- Lock schedule row
SELECT available_seats FROM schedules WHERE id = 1 FOR UPDATE;

-- Insert booking record
INSERT INTO bookings (booking_ref, user_id, schedule_id, total_passengers, total_price, status)
VALUES ('TM-BK-SAVEPOINT-TEST', 1, 1, 1, 599.00, 'confirmed');

-- Establish savepoint
SAVEPOINT before_seat_update;

-- Attempt seat update
UPDATE schedules SET available_seats = available_seats - 1 WHERE id = 1;

-- Rollback ONLY the seat update to the savepoint
ROLLBACK TO SAVEPOINT before_seat_update;

-- Clean up demonstration transaction
ROLLBACK;


-- ============================================================================
-- 4. INTEGRITY CONSTRAINTS AUDIT (FOREIGN KEYS)
-- ============================================================================
-- Verifies all 10 required relational foreign keys in information_schema:
SELECT 
    TABLE_NAME, 
    COLUMN_NAME, 
    CONSTRAINT_NAME, 
    REFERENCED_TABLE_NAME, 
    REFERENCED_COLUMN_NAME
FROM information_schema.KEY_COLUMN_USAGE
WHERE TABLE_SCHEMA = 'tripmate_db'
  AND REFERENCED_TABLE_NAME IS NOT NULL
ORDER BY TABLE_NAME, CONSTRAINT_NAME;


-- ============================================================================
-- 5. CHECK CONSTRAINTS AUDIT
-- ============================================================================
-- Verifies all 10 required domain check constraints in information_schema:
SELECT 
    cc.CONSTRAINT_NAME, 
    tc.TABLE_NAME, 
    cc.CHECK_CLAUSE
FROM information_schema.CHECK_CONSTRAINTS cc
JOIN information_schema.TABLE_CONSTRAINTS tc 
  ON cc.CONSTRAINT_NAME = tc.CONSTRAINT_NAME 
 AND cc.CONSTRAINT_SCHEMA = tc.CONSTRAINT_SCHEMA
WHERE cc.CONSTRAINT_SCHEMA = 'tripmate_db'
ORDER BY tc.TABLE_NAME, cc.CONSTRAINT_NAME;


-- ============================================================================
-- 6. PHASE 3 REGRESSION SUITE QUERIES
-- ============================================================================

-- 6.A. User + Booking Join
SELECT u.id AS user_id, u.email, b.id AS booking_id, b.booking_ref, b.total_price
FROM users u
JOIN bookings b ON u.id = b.user_id
LIMIT 5;

-- 6.B. Vehicle + Schedule + Route Join (Never using non-existent routes.vehicle_id)
SELECT v.name AS vehicle_name, v.type, s.id AS schedule_id, r.origin, r.destination, s.travel_date, s.base_price, s.available_seats
FROM vehicles v
JOIN schedules s ON s.vehicle_id = v.id
JOIN routes r ON s.route_id = r.id
LIMIT 5;

-- 6.C. Booking + Payment + Ticket Join
SELECT b.booking_ref, p.transaction_id, p.amount, t.ticket_number
FROM bookings b
JOIN payments p ON p.booking_id = b.id
JOIN tickets t ON t.booking_id = b.id
LIMIT 5;

-- 6.D. Booking-Count Subquery (schedules whose booking count is above average)
SELECT s.id, COUNT(b.id) AS schedule_bookings
FROM schedules s
LEFT JOIN bookings b ON s.id = b.schedule_id
GROUP BY s.id
HAVING COUNT(b.id) > (
    SELECT AVG(sub.cnt) FROM (
        SELECT COUNT(b2.id) AS cnt FROM schedules s2 LEFT JOIN bookings b2 ON s2.id = b2.schedule_id GROUP BY s2.id
    ) sub
);

-- 6.E. Average-Price Subquery (schedules above average base_price)
SELECT id, base_price FROM schedules WHERE base_price > (SELECT AVG(base_price) FROM schedules);

-- 6.F. Views Check
SELECT * FROM travel_booking_summary LIMIT 2;
SELECT * FROM v_active_schedules LIMIT 2;
SELECT * FROM v_route_revenue_summary LIMIT 2;

-- 6.G. Function Check
SELECT id, GetScheduleBookingCount(id) AS booking_count FROM schedules LIMIT 3;

-- 6.H. Procedure Check (Safe transaction test)
START TRANSACTION;
CALL AddBooking(2, 1, 599.00);
SELECT * FROM bookings WHERE user_id = 2 ORDER BY id DESC LIMIT 1;
ROLLBACK;

-- ============================================================================
-- END OF PHASE 4 MASTER SCRIPT
-- ============================================================================
