-- ============================================================================
-- TRIPMATE – INTEGRATED TRAVEL MANAGEMENT SYSTEM
-- ADBMS PHASE 3: ADVANCED QUERIES, VIEWS, ROUTINES & OPTIMIZATION MASTER SCRIPT
-- ============================================================================
-- Database: tripmate_db
-- Technology: MySQL 8.0+ / InnoDB
-- Project: TripMate Flask + MySQL ADBMS Project
-- ============================================================================

USE tripmate_db;

-- ============================================================================
-- 1. JOINS (CORE THREE-RELATIONSHIP SUITE)
-- ============================================================================

-- 1.A. USER + BOOKING JOIN
-- Purpose: Retrieve customer booking information with customer profiles.
-- Relationship: users.id = bookings.user_id
SELECT
    u.id AS user_id,
    CONCAT(u.first_name, ' ', COALESCE(u.last_name, '')) AS user_name,
    u.email AS user_email,
    u.phone AS user_phone,
    b.id AS booking_id,
    b.booking_ref,
    b.total_passengers,
    b.total_price,
    b.status AS booking_status,
    b.booking_date
FROM users u
JOIN bookings b ON u.id = b.user_id
ORDER BY b.booking_date DESC;

-- 1.B. VEHICLE + SCHEDULE + ROUTE JOIN
-- Purpose: Complete travel schedule report without using obsolete routes.vehicle_id.
-- Relationship: vehicles.id = schedules.vehicle_id AND schedules.route_id = routes.id
SELECT
    v.id AS vehicle_id,
    v.name AS vehicle_name,
    v.carrier,
    v.type AS vehicle_type,
    v.vehicle_number,
    s.id AS schedule_id,
    s.travel_date,
    s.departure_time,
    s.arrival_time,
    s.base_price,
    s.available_seats,
    r.id AS route_id,
    r.origin,
    r.destination,
    r.distance_km,
    r.estimated_duration
FROM vehicles v
JOIN schedules s ON s.vehicle_id = v.id
JOIN routes r ON s.route_id = r.id
ORDER BY s.travel_date ASC, s.departure_time ASC;

-- 1.C. BOOKING + PAYMENT + TICKET JOIN
-- Purpose: Comprehensive audit report linking customer reservations, financial transactions, and boarding tickets.
-- Relationships: payments.booking_id = bookings.id AND tickets.booking_id = bookings.id
SELECT
    b.id AS booking_id,
    b.booking_ref,
    b.total_passengers,
    b.total_price,
    b.status AS booking_status,
    p.id AS payment_id,
    p.transaction_id,
    p.amount AS payment_amount,
    p.payment_method,
    p.payment_status,
    t.id AS ticket_id,
    t.ticket_number,
    t.passenger_id,
    t.qr_code,
    t.issued_at
FROM bookings b
JOIN payments p ON p.booking_id = b.id
JOIN tickets t ON t.booking_id = b.id
ORDER BY b.id DESC, t.id ASC;


-- ============================================================================
-- 2. NESTED QUERIES / SUBQUERIES
-- ============================================================================

-- 2.A. Schedules whose booking count is ABOVE the average booking count
-- Purpose: Identifies popular, high-demand travel departures.
-- Logic: Calculates bookings per schedule, compares against average across all schedules.
SELECT
    s.id AS schedule_id,
    r.origin,
    r.destination,
    s.travel_date,
    s.departure_time,
    s.base_price,
    COUNT(b.id) AS schedule_booking_count
FROM schedules s
JOIN routes r ON s.route_id = r.id
LEFT JOIN bookings b ON s.id = b.schedule_id
GROUP BY s.id, r.origin, r.destination, s.travel_date, s.departure_time, s.base_price
HAVING COUNT(b.id) > (
    SELECT AVG(sub.booking_count_per_schedule)
    FROM (
        SELECT COUNT(b2.id) AS booking_count_per_schedule
        FROM schedules s2
        LEFT JOIN bookings b2 ON s2.id = b2.schedule_id
        GROUP BY s2.id
    ) AS sub
)
ORDER BY schedule_booking_count DESC;

-- 2.B. Schedules whose price is ABOVE the overall average price
-- Purpose: Identifies premium/executive travel options.
-- Actual Column Used: schedules.base_price
SELECT
    s.id AS schedule_id,
    v.name AS vehicle_name,
    v.carrier,
    v.type AS transport_mode,
    r.origin,
    r.destination,
    s.travel_date,
    s.base_price,
    ROUND((SELECT AVG(base_price) FROM schedules), 2) AS overall_avg_price,
    ROUND(s.base_price - (SELECT AVG(base_price) FROM schedules), 2) AS price_difference
FROM schedules s
JOIN vehicles v ON s.vehicle_id = v.id
JOIN routes r ON s.route_id = r.id
WHERE s.base_price > (SELECT AVG(base_price) FROM schedules)
ORDER BY s.base_price DESC;


-- ============================================================================
-- 3. REUSABLE VIEW: Travel_Booking_Summary
-- ============================================================================

-- DDL: Create the Travel_Booking_Summary View
CREATE OR REPLACE VIEW Travel_Booking_Summary AS
SELECT 
    b.id AS booking_id,
    b.booking_ref,
    CONCAT(u.first_name, ' ', COALESCE(u.last_name, '')) AS user_name,
    u.email AS user_email,
    v.type AS transport_type,
    v.name AS vehicle_name,
    v.carrier,
    v.vehicle_number,
    r.origin AS source,
    r.destination,
    s.travel_date,
    s.departure_time,
    s.arrival_time,
    b.total_passengers,
    b.total_price,
    b.status AS booking_status,
    t.ticket_number,
    t.qr_code
FROM users u
JOIN bookings b ON u.id = b.user_id
JOIN schedules s ON b.schedule_id = s.id
JOIN vehicles v ON s.vehicle_id = v.id
JOIN routes r ON s.route_id = r.id
LEFT JOIN tickets t ON t.booking_id = b.id;

-- Demonstration Query: Querying the View
SELECT * FROM Travel_Booking_Summary LIMIT 10;


-- ============================================================================
-- 4. QUERY EXECUTION AND OPTIMIZATION (EXPLAIN & INDEXES)
-- ============================================================================

-- 4.A. Index Verification
SHOW INDEX FROM schedules;
SHOW INDEX FROM bookings;

-- 4.B. EXPLAIN Plan for Vehicle + Schedule + Route Join
EXPLAIN SELECT
    v.id AS vehicle_id,
    v.name AS vehicle_name,
    v.carrier,
    v.vehicle_number,
    v.type AS vehicle_type,
    r.id AS route_id,
    r.origin,
    r.destination,
    s.id AS schedule_id,
    s.departure_time,
    s.arrival_time,
    s.travel_date,
    s.base_price,
    s.available_seats
FROM vehicles v
JOIN schedules s ON s.vehicle_id = v.id
JOIN routes r ON s.route_id = r.id;

-- 4.C. EXPLAIN Plan for Customer Booking Lookup
EXPLAIN SELECT
    b.id AS booking_id,
    b.booking_ref,
    b.total_price,
    b.status,
    s.travel_date,
    s.departure_time
FROM bookings b
JOIN schedules s ON b.schedule_id = s.id
WHERE b.schedule_id = 1;


-- ============================================================================
-- 5. STORED FUNCTION: GetScheduleBookingCount
-- ============================================================================

DROP FUNCTION IF EXISTS GetScheduleBookingCount;

DELIMITER $$
CREATE FUNCTION GetScheduleBookingCount(p_schedule_id INT)
RETURNS INT
DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_count INT DEFAULT 0;
    
    SELECT COUNT(*) INTO v_count
    FROM bookings
    WHERE schedule_id = p_schedule_id;
    
    RETURN v_count;
END$$
DELIMITER ;

-- Function Testing Demonstrations:
SELECT 
    s.id AS schedule_id,
    r.origin,
    r.destination,
    s.travel_date,
    GetScheduleBookingCount(s.id) AS total_bookings_via_function
FROM schedules s
JOIN routes r ON s.route_id = r.id;


-- ============================================================================
-- 6. STORED PROCEDURE: AddBooking
-- ============================================================================

DROP PROCEDURE IF EXISTS AddBooking;

DELIMITER $$
CREATE PROCEDURE AddBooking(
    IN p_user_id INT,
    IN p_schedule_id INT,
    IN p_total_amount DECIMAL(10,2)
)
BEGIN
    DECLARE v_booking_ref VARCHAR(100);
    SET v_booking_ref = CONCAT('TM-BK-', FLOOR(10000 + (RAND() * 90000)));
    
    -- Inserts into actual bookings table matching schema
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
END$$
DELIMITER ;

-- Procedure Safe Demonstration (Executed inside a transaction with rollback):
START TRANSACTION;

CALL AddBooking(2, 1, 599.00);

-- Inspect newly added booking record
SELECT * FROM bookings WHERE user_id = 2 ORDER BY id DESC LIMIT 1;

-- Rollback ensures testing data does not alter production data
ROLLBACK;

-- ============================================================================
-- END OF PHASE 3 ADVANCED SQL SCRIPT
-- ============================================================================
