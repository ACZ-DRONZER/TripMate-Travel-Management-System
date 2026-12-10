-- ============================================================================
-- TRIPMATE DATABASE - PHASE 2 & ADVANCED SQL MASTER SCRIPT
-- Contains:
--   1. DDL: Database & 10 Normalized Tables with PK, FK, UNIQUE, NOT NULL, CHECK
--   2. DML: INSERT Sample Data for all 10 tables
--   3. DML: UPDATE & DELETE Operations
--   4. NULL Handling Queries (IS NULL / IS NOT NULL)
--   5. Basic Queries (SELECT, WHERE, ORDER BY)
--   6. Aggregate Queries (COUNT, AVG, SUM, GROUP BY, HAVING)
--   7. Joins (INNER JOIN, LEFT JOIN, Multi-table JOIN)
--   8. Subqueries (Scalar, IN, EXISTS, Correlated Subqueries)
--   9. Views (Reporting & Dashboard Views)
--  10. Triggers & Stored Procedures (Seat Management Automation)
--  11. ACID Transactions (Atomic Booking Simulation)
-- ============================================================================

-- Drop database if already exists and recreate
DROP DATABASE IF EXISTS tripmate_db;
CREATE DATABASE tripmate_db CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE tripmate_db;

-- ============================================================================
-- 1. DDL: CREATE 10 TABLES WITH CONSTRAINTS
-- ============================================================================

-- Table 1: USERS
CREATE TABLE users (
    id INT AUTO_INCREMENT PRIMARY KEY,
    first_name VARCHAR(100) NOT NULL,
    last_name VARCHAR(100) NULL,                         -- Optional / NULL allowed
    email VARCHAR(255) NOT NULL UNIQUE,                  -- UNIQUE email constraint
    password_hash VARCHAR(255) NOT NULL,
    role VARCHAR(50) NOT NULL DEFAULT 'user',
    phone VARCHAR(50) NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- Table 2: VEHICLES
CREATE TABLE vehicles (
    id INT AUTO_INCREMENT PRIMARY KEY,
    type VARCHAR(50) NOT NULL,                           -- 'bus', 'train', 'flight'
    name VARCHAR(255) NOT NULL,
    carrier VARCHAR(255) NOT NULL,
    vehicle_number VARCHAR(100) NOT NULL UNIQUE,         -- UNIQUE vehicle registration
    total_seats INT NOT NULL,
    CONSTRAINT chk_total_seats CHECK (total_seats > 0)  -- Non-negative seats
) ENGINE=InnoDB;

-- Table 3: ROUTES
CREATE TABLE routes (
    id INT AUTO_INCREMENT PRIMARY KEY,
    origin VARCHAR(255) NOT NULL,
    destination VARCHAR(255) NOT NULL,
    distance_km DECIMAL(8, 2) NOT NULL,
    estimated_duration VARCHAR(50) NOT NULL,
    CONSTRAINT chk_distance CHECK (distance_km >= 0)     -- Non-negative distance
) ENGINE=InnoDB;

-- Table 4: SCHEDULES (Travel schedules linking Vehicle & Route)
CREATE TABLE schedules (
    id INT AUTO_INCREMENT PRIMARY KEY,
    vehicle_id INT NOT NULL,
    route_id INT NOT NULL,
    departure_time VARCHAR(50) NOT NULL,
    arrival_time VARCHAR(50) NOT NULL,
    travel_date DATE NOT NULL,
    base_price DECIMAL(10, 2) NOT NULL,
    available_seats INT NOT NULL,
    remarks TEXT NULL,                                   -- Optional remarks
    CONSTRAINT fk_schedules_vehicle FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
    CONSTRAINT fk_schedules_route FOREIGN KEY (route_id) REFERENCES routes(id) ON DELETE CASCADE,
    CONSTRAINT chk_base_price CHECK (base_price >= 0),  -- Non-negative price
    CONSTRAINT chk_avail_seats CHECK (available_seats >= 0) -- Non-negative seats
) ENGINE=InnoDB;

-- Table 5: BOOKINGS
CREATE TABLE bookings (
    id INT AUTO_INCREMENT PRIMARY KEY,
    booking_ref VARCHAR(100) NOT NULL UNIQUE,           -- UNIQUE booking reference
    user_id INT NOT NULL,
    schedule_id INT NOT NULL,
    total_passengers INT NOT NULL,
    total_price DECIMAL(10, 2) NOT NULL,
    status VARCHAR(50) NOT NULL DEFAULT 'confirmed',    -- 'confirmed', 'cancelled', 'completed'
    booking_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_bookings_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE RESTRICT,
    CONSTRAINT fk_bookings_schedule FOREIGN KEY (schedule_id) REFERENCES schedules(id) ON DELETE RESTRICT,
    CONSTRAINT chk_passengers_count CHECK (total_passengers > 0),
    CONSTRAINT chk_total_price CHECK (total_price >= 0)
) ENGINE=InnoDB;

-- Table 6: PASSENGERS
CREATE TABLE passengers (
    id INT AUTO_INCREMENT PRIMARY KEY,
    booking_id INT NOT NULL,
    full_name VARCHAR(255) NOT NULL,
    age INT NOT NULL,
    gender VARCHAR(20) NOT NULL,
    passenger_phone VARCHAR(50) NULL,                   -- Optional phone
    seat_number VARCHAR(20) NOT NULL,
    CONSTRAINT fk_passengers_booking FOREIGN KEY (booking_id) REFERENCES bookings(id) ON DELETE CASCADE,
    CONSTRAINT chk_age CHECK (age > 0)                  -- Valid age
) ENGINE=InnoDB;

-- Table 7: TICKETS
CREATE TABLE tickets (
    id INT AUTO_INCREMENT PRIMARY KEY,
    ticket_number VARCHAR(100) NOT NULL UNIQUE,         -- UNIQUE ticket number
    booking_id INT NOT NULL,
    passenger_id INT NOT NULL,
    qr_code VARCHAR(255) NULL,                          -- Optional QR code
    issued_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    remarks TEXT NULL,                                  -- Optional remarks
    CONSTRAINT fk_tickets_booking FOREIGN KEY (booking_id) REFERENCES bookings(id) ON DELETE CASCADE,
    CONSTRAINT fk_tickets_passenger FOREIGN KEY (passenger_id) REFERENCES passengers(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Table 8: PAYMENTS
CREATE TABLE payments (
    id INT AUTO_INCREMENT PRIMARY KEY,
    transaction_id VARCHAR(100) NOT NULL UNIQUE,        -- UNIQUE transaction ID
    booking_id INT NOT NULL,
    amount DECIMAL(10, 2) NOT NULL,
    payment_method VARCHAR(100) NOT NULL,               -- 'UPI', 'Credit Card', 'Net Banking'
    payment_status VARCHAR(50) NOT NULL DEFAULT 'completed',
    payment_time TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_payments_booking FOREIGN KEY (booking_id) REFERENCES bookings(id) ON DELETE CASCADE,
    CONSTRAINT chk_payment_amount CHECK (amount >= 0)
) ENGINE=InnoDB;

-- Table 9: PACKAGES (Holiday / Tour packages)
CREATE TABLE packages (
    id INT AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(255) NOT NULL,
    destination VARCHAR(255) NOT NULL,
    duration_days INT NOT NULL,
    price DECIMAL(10, 2) NOT NULL,
    description TEXT NOT NULL,
    remarks TEXT NULL,                                  -- Optional remarks
    CONSTRAINT chk_package_days CHECK (duration_days > 0),
    CONSTRAINT chk_package_price CHECK (price >= 0)
) ENGINE=InnoDB;

-- Table 10: REVIEWS (User reviews for trips/vehicles)
CREATE TABLE reviews (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    vehicle_id INT NOT NULL,
    rating INT NOT NULL,
    review_text TEXT NULL,                              -- Optional review comment
    review_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_reviews_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT fk_reviews_vehicle FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
    CONSTRAINT chk_rating CHECK (rating >= 1 AND rating <= 5)
) ENGINE=InnoDB;


-- ============================================================================
-- 2. DML: INSERT SAMPLE DATA FOR ALL 10 TABLES
-- ============================================================================

-- 1. Users
INSERT INTO users (first_name, last_name, email, password_hash, role, phone) VALUES
('Admin', 'Manager', 'admin@tripmate.com', 'scrypt:32768:8:1$hash1', 'admin', '+91 98765 43210'),
('John', 'Doe', 'john.doe@example.com', 'scrypt:32768:8:1$hash2', 'user', '+91 91234 56789'),
('Alice', 'Smith', 'alice.smith@example.com', 'scrypt:32768:8:1$hash3', 'user', '+91 99887 76655'),
('Rahul', 'Sharma', 'rahul.s@example.com', 'scrypt:32768:8:1$hash4', 'user', NULL),              -- Phone is NULL
('Priya', NULL, 'priya.patel@example.com', 'scrypt:32768:8:1$hash5', 'user', '+91 94455 66778'); -- Last name is NULL

-- 2. Vehicles
INSERT INTO vehicles (type, name, carrier, vehicle_number, total_seats) VALUES
('bus', 'IntrCity SmartBus AC Sleeper', 'IntrCity', 'DL-01-AB-1234', 36),
('bus', 'Zingbus Luxury Multi-Axle Volvo', 'Zingbus', 'HR-26-CD-5678', 42),
('train', 'Vande Bharat Express', 'Indian Railways', 'TRN-22436', 530),
('train', 'Rajdhani Superfast Special', 'Indian Railways', 'TRN-12952', 720),
('flight', 'IndiGo Airbus A320neo', 'IndiGo', '6E-204', 180),
('flight', 'Air India Boeing 787 Dreamliner', 'Air India', 'AI-805', 250);

-- 3. Routes
INSERT INTO routes (origin, destination, distance_km, estimated_duration) VALUES
('Delhi', 'Jaipur', 280.00, '5h 00m'),
('Delhi', 'Manali', 540.00, '12h 30m'),
('Delhi', 'Mumbai', 1420.00, '2h 15m'),
('Bengaluru', 'Goa', 560.00, '11h 00m'),
('Mumbai', 'Goa', 590.00, '7h 50m');

-- 4. Schedules
INSERT INTO schedules (vehicle_id, route_id, departure_time, arrival_time, travel_date, base_price, available_seats, remarks) VALUES
(1, 1, '06:30 AM', '11:30 AM', '2026-09-15', 599.00, 32, 'On-time guarantee with complimentary water'),
(2, 2, '08:00 PM', '08:30 AM', '2026-09-15', 1299.00, 20, 'Night sleeper service, blankets provided'),
(3, 3, '06:00 AM', '02:00 PM', '2026-09-16', 1750.00, 118, 'Catering included in executive class'),
(5, 3, '06:00 AM', '08:15 AM', '2026-09-16', 4200.00, 45, NULL),                             -- Remarks is NULL
(4, 5, '05:25 AM', '01:15 PM', '2026-09-17', 1450.00, 95, 'Scenic coastal route view');

-- 5. Bookings
INSERT INTO bookings (booking_ref, user_id, schedule_id, total_passengers, total_price, status) VALUES
('TM-BK-1001', 2, 1, 2, 1198.00, 'confirmed'),
('TM-BK-1002', 3, 4, 1, 4200.00, 'confirmed'),
('TM-BK-1003', 4, 2, 1, 1299.00, 'cancelled'),
('TM-BK-1004', 5, 3, 2, 3500.00, 'confirmed');

-- 6. Passengers
INSERT INTO passengers (booking_id, full_name, age, gender, passenger_phone, seat_number) VALUES
(1, 'John Doe', 30, 'Male', '+91 91234 56789', 'A1'),
(1, 'Jane Doe', 28, 'Female', NULL, 'A2'),                                                     -- passenger_phone is NULL
(2, 'Alice Smith', 26, 'Female', '+91 99887 76655', '14F'),
(3, 'Rahul Sharma', 32, 'Male', NULL, 'B4'),                                                   -- passenger_phone is NULL
(4, 'Priya Patel', 29, 'Female', '+91 94455 66778', 'C3'),
(4, 'Aarav Patel', 6, 'Male', NULL, 'C4');

-- 7. Tickets
INSERT INTO tickets (ticket_number, booking_id, passenger_id, qr_code, remarks) VALUES
('TKT-9001', 1, 1, 'QR_DATA_JOHN_A1_HASH', 'Boarding pass valid at Delhi Terminal'),
('TKT-9002', 1, 2, 'QR_DATA_JANE_A2_HASH', 'Boarding pass valid at Delhi Terminal'),
('TKT-9003', 2, 3, 'QR_DATA_ALICE_14F_HASH', 'Web check-in completed'),
('TKT-9004', 3, 4, NULL, 'Booking was cancelled - ticket void'),                              -- qr_code is NULL
('TKT-9005', 4, 5, 'QR_DATA_PRIYA_C3_HASH', NULL),                                           -- remarks is NULL
('TKT-9006', 4, 6, 'QR_DATA_AARAV_C4_HASH', 'Child ticket under supervision');

-- 8. Payments
INSERT INTO payments (transaction_id, booking_id, amount, payment_method, payment_status) VALUES
('TXN-88001122', 1, 1198.00, 'UPI / Google Pay', 'completed'),
('TXN-88001123', 2, 4200.00, 'Credit Card (Visa)', 'completed'),
('TXN-88001124', 3, 1299.00, 'UPI / PhonePe', 'refunded'),
('TXN-88001125', 4, 3500.00, 'Net Banking (HDFC)', 'completed');

-- 9. Packages
INSERT INTO packages (title, destination, duration_days, price, description, remarks) VALUES
('Royal Rajasthan Tour', 'Jaipur & Udaipur', 4, 9999.00, 'Explore historic forts and luxury palace stays', 'Includes 3-star hotel stay & breakfast'),
('Manali Snow Adventure', 'Manali', 5, 12499.00, 'Solang valley adventure sports and mountain camping', 'Winter gear included'),
('Goa Beach Escape', 'Goa', 3, 7999.00, 'Relaxing seaside resort with water sports and cruise party', NULL); -- remarks is NULL

-- 10. Reviews
INSERT INTO reviews (user_id, vehicle_id, rating, review_text) VALUES
(2, 1, 5, 'Super clean bus and arrived right on schedule! Very comfortable seats.'),
(3, 5, 4, 'Great flight with IndiGo, flight crew was polite.'),
(4, 2, 3, 'Average journey, AC was too cold throughout the night.'),
(5, 3, 5, NULL);                                                                              -- review_text is NULL


-- ============================================================================
-- 3. DML: UPDATE & DELETE OPERATIONS
-- ============================================================================

-- UPDATE: Update schedule departure time and available seats
UPDATE schedules 
SET departure_time = '07:00 AM', available_seats = available_seats - 2 
WHERE id = 1;

-- UPDATE: Update booking status to 'cancelled'
UPDATE bookings 
SET status = 'cancelled' 
WHERE booking_ref = 'TM-BK-1002';

-- DELETE: Safe delete testing (Package record not referenced by foreign keys)
DELETE FROM packages 
WHERE id = 3;


-- ============================================================================
-- 4. NULL HANDLING (IS NULL / IS NOT NULL)
-- ============================================================================

-- Query: Find all passengers who DO NOT have a phone number provided (IS NULL)
SELECT id, full_name, age, seat_number, passenger_phone 
FROM passengers 
WHERE passenger_phone IS NULL;

-- Query: Find all tickets that have a valid QR code issued (IS NOT NULL)
SELECT ticket_number, booking_id, qr_code, issued_at 
FROM tickets 
WHERE qr_code IS NOT NULL;

-- Query: Find users who did not enter a last name (IS NULL)
SELECT id, first_name, email, phone 
FROM users 
WHERE last_name IS NULL;

-- Query: Find schedules that have special remarks provided (IS NOT NULL)
SELECT id, travel_date, departure_time, base_price, remarks 
FROM schedules 
WHERE remarks IS NOT NULL;


-- ============================================================================
-- 5. BASIC QUERIES (SELECT, WHERE, ORDER BY)
-- ============================================================================

-- Query: Display all available vehicles ordered by seat capacity descending
SELECT id, type, name, carrier, vehicle_number, total_seats 
FROM vehicles 
WHERE total_seats > 30 
ORDER BY total_seats DESC;

-- Query: Search travel schedules for specific date with price sorting
SELECT s.id, v.name AS vehicle, r.origin, r.destination, s.travel_date, s.departure_time, s.base_price, s.available_seats
FROM schedules s
JOIN vehicles v ON s.vehicle_id = v.id
JOIN routes r ON s.route_id = r.id
WHERE s.available_seats > 0
ORDER BY s.base_price ASC;

-- Query: View confirmed bookings with passenger count and total price
SELECT booking_ref, user_id, total_passengers, total_price, status, booking_date 
FROM bookings 
WHERE status = 'confirmed' 
ORDER BY total_price DESC;

-- Query: View completed payment records ordered by payment date
SELECT transaction_id, booking_id, amount, payment_method, payment_status, payment_time 
FROM payments 
WHERE payment_status = 'completed' 
ORDER BY payment_time DESC;


-- ============================================================================
-- 6. AGGREGATE FUNCTIONS (COUNT, AVG, SUM, GROUP BY, HAVING)
-- ============================================================================

-- COUNT: Total number of bookings per schedule
SELECT schedule_id, COUNT(id) AS total_bookings_count
FROM bookings
GROUP BY schedule_id;

-- AVG: Average ticket price across all travel schedules
SELECT AVG(base_price) AS average_ticket_price,
       MIN(base_price) AS minimum_ticket_price,
       MAX(base_price) AS maximum_ticket_price
FROM schedules;

-- SUM: Total revenue collected from all completed payments
SELECT SUM(amount) AS total_revenue_collected,
       COUNT(id) AS total_successful_transactions
FROM payments
WHERE payment_status = 'completed';

-- GROUP BY & HAVING: Total revenue grouped by payment method where total exceeds 1000
SELECT payment_method, 
       COUNT(id) AS transaction_count, 
       SUM(amount) AS total_amount_collected, 
       AVG(amount) AS average_transaction_amount
FROM payments
GROUP BY payment_method
HAVING total_amount_collected > 1000.00
ORDER BY total_amount_collected DESC;


-- ============================================================================
-- 7. JOINS (INNER JOIN, LEFT JOIN, MULTI-TABLE 4-WAY JOIN)
-- ============================================================================

-- 4-Table Join: Detailed Master Booking Manifest
SELECT 
    b.booking_ref,
    CONCAT(u.first_name, ' ', IFNULL(u.last_name, '')) AS booked_by_user,
    u.email AS user_email,
    v.type AS transport_mode,
    v.name AS vehicle_name,
    v.vehicle_number,
    r.origin,
    r.destination,
    s.travel_date,
    s.departure_time,
    p.full_name AS passenger_name,
    p.seat_number,
    t.ticket_number,
    b.total_price,
    b.status AS booking_status
FROM bookings b
JOIN users u ON b.user_id = u.id
JOIN schedules s ON b.schedule_id = s.id
JOIN vehicles v ON s.vehicle_id = v.id
JOIN routes r ON s.route_id = r.id
JOIN passengers p ON p.booking_id = b.id
LEFT JOIN tickets t ON t.passenger_id = p.id
ORDER BY b.id DESC;

-- Left Outer Join: Vehicles and their Average Customer Review Rating
SELECT 
    v.id,
    v.name AS vehicle_name,
    v.type,
    v.carrier,
    COUNT(rev.id) AS review_count,
    IFNULL(ROUND(AVG(rev.rating), 2), 0.00) AS average_rating
FROM vehicles v
LEFT JOIN reviews rev ON v.id = rev.vehicle_id
GROUP BY v.id, v.name, v.type, v.carrier
ORDER BY average_rating DESC;


-- ============================================================================
-- 8. SUBQUERIES & NESTED QUERIES
-- ============================================================================

-- Subquery with IN: Find users who have placed at least one confirmed booking
SELECT id, first_name, email, phone 
FROM users 
WHERE id IN (
    SELECT DISTINCT user_id 
    FROM bookings 
    WHERE status = 'confirmed'
);

-- Scalar Subquery: Find all schedules whose base price is strictly higher than average
SELECT s.id, r.origin, r.destination, s.travel_date, s.base_price
FROM schedules s
JOIN routes r ON s.route_id = r.id
WHERE s.base_price > (SELECT AVG(base_price) FROM schedules)
ORDER BY s.base_price DESC;

-- Correlated Subquery with EXISTS: Find routes that currently have available seats > 20
SELECT r.id, r.origin, r.destination, r.distance_km
FROM routes r
WHERE EXISTS (
    SELECT 1 
    FROM schedules s 
    WHERE s.route_id = r.id AND s.available_seats > 20
);


-- ============================================================================
-- 9. DATABASE VIEWS (FOR REPORTING & DASHBOARDS)
-- ============================================================================

-- View 1: Active Trips & Schedule Overview
CREATE OR REPLACE VIEW v_active_schedules AS
SELECT 
    s.id AS schedule_id,
    v.type AS vehicle_type,
    v.name AS vehicle_name,
    v.carrier,
    r.origin,
    r.destination,
    r.distance_km,
    s.travel_date,
    s.departure_time,
    s.arrival_time,
    s.base_price,
    s.available_seats
FROM schedules s
JOIN vehicles v ON s.vehicle_id = v.id
JOIN routes r ON s.route_id = r.id;

-- View 2: Financial & Revenue Summary per Route
CREATE OR REPLACE VIEW v_route_revenue_summary AS
SELECT 
    r.origin,
    r.destination,
    COUNT(b.id) AS total_bookings,
    SUM(b.total_passengers) AS total_passengers_transported,
    IFNULL(SUM(CASE WHEN b.status = 'confirmed' THEN b.total_price ELSE 0 END), 0.00) AS confirmed_revenue,
    IFNULL(SUM(CASE WHEN b.status = 'cancelled' THEN b.total_price ELSE 0 END), 0.00) AS lost_to_cancellation
FROM routes r
LEFT JOIN schedules s ON r.id = s.route_id
LEFT JOIN bookings b ON s.id = b.schedule_id
GROUP BY r.id, r.origin, r.destination;


-- ============================================================================
-- 10. STORED PROCEDURES & TRIGGERS
-- ============================================================================

DELIMITER $$

-- Trigger: Automatically decrement available seats when a new booking is confirmed
DROP TRIGGER IF EXISTS trg_after_booking_insert$$
CREATE TRIGGER trg_after_booking_insert
AFTER INSERT ON bookings
FOR EACH ROW
BEGIN
    IF NEW.status = 'confirmed' THEN
        UPDATE schedules 
        SET available_seats = available_seats - NEW.total_passengers 
        WHERE id = NEW.schedule_id;
    END IF;
END$$

-- Stored Procedure: Cancel a booking and restore available seats
DROP PROCEDURE IF EXISTS sp_cancel_booking$$
CREATE PROCEDURE sp_cancel_booking(
    IN p_booking_ref VARCHAR(100),
    OUT p_message VARCHAR(255)
)
BEGIN
    DECLARE v_booking_id INT;
    DECLARE v_schedule_id INT;
    DECLARE v_passengers INT;
    DECLARE v_status VARCHAR(50);

    -- Find booking info
    SELECT id, schedule_id, total_passengers, status 
    INTO v_booking_id, v_schedule_id, v_passengers, v_status
    FROM bookings 
    WHERE booking_ref = p_booking_ref;

    IF v_booking_id IS NULL THEN
        SET p_message = 'ERROR: Booking reference not found.';
    ELSEIF v_status = 'cancelled' THEN
        SET p_message = 'WARNING: Booking is already cancelled.';
    ELSE
        -- Update booking status
        UPDATE bookings SET status = 'cancelled' WHERE id = v_booking_id;
        
        -- Restore seats in schedule
        UPDATE schedules SET available_seats = available_seats + v_passengers WHERE id = v_schedule_id;
        
        -- Update payment record to refunded
        UPDATE payments SET payment_status = 'refunded' WHERE booking_id = v_booking_id;

        SET p_message = 'SUCCESS: Booking cancelled and seats restored successfully.';
    END IF;
END$$

DELIMITER ;


-- ============================================================================
-- 11. ACID TRANSACTIONS (ATOMIC BOOKING SIMULATION)
-- ============================================================================

-- Simulating an atomic transaction for booking creation with payment
START TRANSACTION;

-- Step A: Insert Booking
INSERT INTO bookings (booking_ref, user_id, schedule_id, total_passengers, total_price, status)
VALUES ('TM-BK-TXN-999', 2, 1, 1, 599.00, 'confirmed');

SET @new_booking_id = LAST_INSERT_ID();

-- Step B: Insert Passenger Record
INSERT INTO passengers (booking_id, full_name, age, gender, passenger_phone, seat_number)
VALUES (@new_booking_id, 'Vikram Singh', 27, 'Male', '+91 97711 22334', 'A3');

SET @new_passenger_id = LAST_INSERT_ID();

-- Step C: Generate E-Ticket
INSERT INTO tickets (ticket_number, booking_id, passenger_id, qr_code, remarks)
VALUES ('TKT-9999', @new_booking_id, @new_passenger_id, 'QR_VIKRAM_A3_999', 'Transaction Test Ticket');

-- Step D: Record Successful Payment
INSERT INTO payments (transaction_id, booking_id, amount, payment_method, payment_status)
VALUES ('TXN-AUTOPAY-999', @new_booking_id, 599.00, 'UPI / GPay', 'completed');

-- Finalize all 4 actions atomically
COMMIT;
