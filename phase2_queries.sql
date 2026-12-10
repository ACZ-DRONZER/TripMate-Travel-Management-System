-- ============================================================================
-- TRIPMATE – INTEGRATED TRAVEL MANAGEMENT SYSTEM
-- ADBMS PHASE 2: ADVANCED SQL DEMONSTRATION & TESTING SUITE
-- ============================================================================
-- Database: tripmate_db
-- Technology: MySQL 8.0+ / InnoDB
-- Project: TripMate Flask + MySQL ADBMS Project
-- ============================================================================

USE tripmate_db;

-- ============================================================================
-- SECTION 1: DATA DEFINITION LANGUAGE (DDL) OVERVIEW & REFERENCE
-- ============================================================================
-- Demonstrates:
--   1. Primary Key (PK)
--   2. Foreign Key (FK) with ON DELETE Actions (CASCADE, RESTRICT)
--   3. NOT NULL constraints
--   4. UNIQUE constraints
--   5. CHECK constraints (Domain integrity validation)
--   6. DEFAULT constraints
--   7. AUTO_INCREMENT identity columns
-- Note: The existing database already contains these normalized tables.
-- The DDL statements below document the exact, active schema.

/*
-- 1. USERS TABLE
CREATE TABLE IF NOT EXISTS users (
    id INT AUTO_INCREMENT PRIMARY KEY,
    first_name VARCHAR(100) NOT NULL,
    last_name VARCHAR(100) NULL,
    email VARCHAR(255) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    role VARCHAR(50) NOT NULL DEFAULT 'user',
    phone VARCHAR(50) NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 2. VEHICLES TABLE
CREATE TABLE IF NOT EXISTS vehicles (
    id INT AUTO_INCREMENT PRIMARY KEY,
    type VARCHAR(50) NOT NULL,
    name VARCHAR(255) NOT NULL,
    carrier VARCHAR(255) NOT NULL,
    vehicle_number VARCHAR(100) NOT NULL UNIQUE,
    total_seats INT NOT NULL,
    CONSTRAINT chk_total_seats CHECK (total_seats > 0)
) ENGINE=InnoDB;

-- 3. ROUTES TABLE
CREATE TABLE IF NOT EXISTS routes (
    id INT AUTO_INCREMENT PRIMARY KEY,
    origin VARCHAR(255) NOT NULL,
    destination VARCHAR(255) NOT NULL,
    distance_km DECIMAL(8, 2) NOT NULL,
    estimated_duration VARCHAR(50) NOT NULL,
    CONSTRAINT chk_distance CHECK (distance_km >= 0)
) ENGINE=InnoDB;

-- 4. SCHEDULES TABLE
CREATE TABLE IF NOT EXISTS schedules (
    id INT AUTO_INCREMENT PRIMARY KEY,
    vehicle_id INT NOT NULL,
    route_id INT NOT NULL,
    departure_time VARCHAR(50) NOT NULL,
    arrival_time VARCHAR(50) NOT NULL,
    travel_date DATE NOT NULL,
    base_price DECIMAL(10, 2) NOT NULL,
    available_seats INT NOT NULL,
    remarks TEXT NULL,
    CONSTRAINT fk_schedules_vehicle FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
    CONSTRAINT fk_schedules_route FOREIGN KEY (route_id) REFERENCES routes(id) ON DELETE CASCADE,
    CONSTRAINT chk_base_price CHECK (base_price >= 0),
    CONSTRAINT chk_avail_seats CHECK (available_seats >= 0)
) ENGINE=InnoDB;

-- 5. BOOKINGS TABLE
CREATE TABLE IF NOT EXISTS bookings (
    id INT AUTO_INCREMENT PRIMARY KEY,
    booking_ref VARCHAR(100) NOT NULL UNIQUE,
    user_id INT NOT NULL,
    schedule_id INT NOT NULL,
    total_passengers INT NOT NULL,
    total_price DECIMAL(10, 2) NOT NULL,
    status VARCHAR(50) NOT NULL DEFAULT 'confirmed',
    booking_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_bookings_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE RESTRICT,
    CONSTRAINT fk_bookings_schedule FOREIGN KEY (schedule_id) REFERENCES schedules(id) ON DELETE RESTRICT,
    CONSTRAINT chk_passengers_count CHECK (total_passengers > 0),
    CONSTRAINT chk_total_price CHECK (total_price >= 0)
) ENGINE=InnoDB;

-- 6. PASSENGERS TABLE
CREATE TABLE IF NOT EXISTS passengers (
    id INT AUTO_INCREMENT PRIMARY KEY,
    booking_id INT NOT NULL,
    full_name VARCHAR(255) NOT NULL,
    age INT NOT NULL,
    gender VARCHAR(20) NOT NULL,
    passenger_phone VARCHAR(50) NULL,
    seat_number VARCHAR(20) NOT NULL,
    CONSTRAINT fk_passengers_booking FOREIGN KEY (booking_id) REFERENCES bookings(id) ON DELETE CASCADE,
    CONSTRAINT chk_age CHECK (age > 0)
) ENGINE=InnoDB;

-- 7. PAYMENTS TABLE
CREATE TABLE IF NOT EXISTS payments (
    id INT AUTO_INCREMENT PRIMARY KEY,
    transaction_id VARCHAR(100) NOT NULL UNIQUE,
    booking_id INT NOT NULL,
    amount DECIMAL(10, 2) NOT NULL,
    payment_method VARCHAR(100) NOT NULL,
    payment_status VARCHAR(50) NOT NULL DEFAULT 'completed',
    payment_time TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_payments_booking FOREIGN KEY (booking_id) REFERENCES bookings(id) ON DELETE CASCADE,
    CONSTRAINT chk_payment_amount CHECK (amount >= 0)
) ENGINE=InnoDB;

-- 8. TICKETS TABLE
CREATE TABLE IF NOT EXISTS tickets (
    id INT AUTO_INCREMENT PRIMARY KEY,
    ticket_number VARCHAR(100) NOT NULL UNIQUE,
    booking_id INT NOT NULL,
    passenger_id INT NOT NULL,
    qr_code VARCHAR(255) NULL,
    issued_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    remarks TEXT NULL,
    CONSTRAINT fk_tickets_booking FOREIGN KEY (booking_id) REFERENCES bookings(id) ON DELETE CASCADE,
    CONSTRAINT fk_tickets_passenger FOREIGN KEY (passenger_id) REFERENCES passengers(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- 9. PACKAGES TABLE
CREATE TABLE IF NOT EXISTS packages (
    id INT AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(255) NOT NULL,
    destination VARCHAR(255) NOT NULL,
    duration_days INT NOT NULL,
    price DECIMAL(10, 2) NOT NULL,
    description TEXT NOT NULL,
    remarks TEXT NULL,
    CONSTRAINT chk_package_days CHECK (duration_days > 0),
    CONSTRAINT chk_package_price CHECK (price >= 0)
) ENGINE=InnoDB;

-- 10. REVIEWS TABLE
CREATE TABLE IF NOT EXISTS reviews (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    vehicle_id INT NOT NULL,
    rating INT NOT NULL,
    review_text TEXT NULL,
    review_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_reviews_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT fk_reviews_vehicle FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE,
    CONSTRAINT chk_rating CHECK (rating >= 1 AND rating <= 5)
) ENGINE=InnoDB;
*/

-- Safe DDL Demonstration: Adding and dropping a temporary demonstration index
-- (Safe, non-destructive to table data)
-- ALTER TABLE routes ADD INDEX idx_demo_origin_dest (origin, destination);
-- ALTER TABLE routes DROP INDEX idx_demo_origin_dest;


-- ============================================================================
-- SECTION 2: DATA MANIPULATION LANGUAGE (DML) DEMONSTRATIONS
-- Safe execution wrapped in transaction blocks so production data is untouched
-- ============================================================================

-- 2.1: DML INSERT Demonstration
START TRANSACTION;
INSERT INTO users (first_name, last_name, email, password_hash, role, phone)
VALUES ('Demo', 'Student', 'demo.student@college.edu', 'hash_test_123', 'user', '+91 91111 22222');

SELECT * FROM users WHERE email = 'demo.student@college.edu';
ROLLBACK; -- Safe rollback restores initial state

-- 2.2: DML UPDATE Demonstration
START TRANSACTION;
UPDATE schedules
SET base_price = base_price * 0.95
WHERE id = 1;

SELECT id, base_price, 'Discount Applied (Simulated)' AS status FROM schedules WHERE id = 1;
ROLLBACK; -- Safe rollback keeps original base_price

-- 2.3: DML DELETE Demonstration
START TRANSACTION;
INSERT INTO packages (title, destination, duration_days, price, description)
VALUES ('Demo Tour', 'Shimla', 3, 4999.00, 'Temporary package for delete demo');

DELETE FROM packages WHERE title = 'Demo Tour';

SELECT COUNT(*) AS demo_package_count FROM packages WHERE title = 'Demo Tour';
COMMIT;


-- ============================================================================
-- SECTION 3: INTEGRITY CONSTRAINT TESTING & EXPECTED ERRORS
-- Demonstrates 12 specific constraints. Each block explains the expected error
-- ============================================================================

-- Test 1: UNIQUE Email Violation
-- Expected Error: ERROR 1062 (23000): Duplicate entry 'admin@tripmate.com' for key 'users.email'
-- (Uncomment to test live in MySQL Workbench / CLI)
-- INSERT INTO users (first_name, last_name, email, password_hash, role)
-- VALUES ('Duplicate', 'User', 'admin@tripmate.com', 'pwd_hash', 'user');

-- Test 2: UNIQUE Vehicle Registration Number Violation
-- Expected Error: ERROR 1062 (23000): Duplicate entry 'DL-01-AB-1234' for key 'vehicles.vehicle_number'
-- INSERT INTO vehicles (type, name, carrier, vehicle_number, total_seats)
-- VALUES ('bus', 'Test Bus', 'Test Carrier', 'DL-01-AB-1234', 40);

-- Test 3: UNIQUE Payment Transaction ID Violation
-- Expected Error: ERROR 1062 (23000): Duplicate entry 'TXN-88001122' for key 'payments.transaction_id'
-- INSERT INTO payments (transaction_id, booking_id, amount, payment_method)
-- VALUES ('TXN-88001122', 1, 500.00, 'UPI');

-- Test 4: UNIQUE Ticket Number Violation
-- Expected Error: ERROR 1062 (23000): Duplicate entry 'TKT-9001' for key 'tickets.ticket_number'
-- INSERT INTO tickets (ticket_number, booking_id, passenger_id)
-- VALUES ('TKT-9001', 1, 1);

-- Test 5: NOT NULL Constraint Violation (Missing required first_name in users)
-- Expected Error: ERROR 1048 (23000): Column 'first_name' cannot be null
-- INSERT INTO users (first_name, last_name, email, password_hash)
-- VALUES (NULL, 'Smith', 'null_name@test.com', 'hash123');

-- Test 6: CHECK Constraint: Negative Route Distance (chk_distance: distance_km >= 0)
-- Expected Error: ERROR 3819 (HY000): Check constraint 'chk_distance' is violated.
-- INSERT INTO routes (origin, destination, distance_km, estimated_duration)
-- VALUES ('Delhi', 'Agra', -210.00, '3h 30m');

-- Test 7: CHECK Constraint: Negative / Zero Vehicle Total Seats (chk_total_seats: total_seats > 0)
-- Expected Error: ERROR 3819 (HY000): Check constraint 'chk_total_seats' is violated.
-- INSERT INTO vehicles (type, name, carrier, vehicle_number, total_seats)
-- VALUES ('bus', 'Zero Seat Coach', 'Carrier', 'TEST-001', 0);

-- Test 8: CHECK Constraint: Negative Schedule Base Price (chk_base_price: base_price >= 0)
-- Expected Error: ERROR 3819 (HY000): Check constraint 'chk_base_price' is violated.
-- INSERT INTO schedules (vehicle_id, route_id, departure_time, arrival_time, travel_date, base_price, available_seats)
-- VALUES (1, 1, '10:00 AM', '02:00 PM', '2026-09-20', -450.00, 30);

-- Test 9: CHECK Constraint: Negative Available Seats (chk_avail_seats: available_seats >= 0)
-- Expected Error: ERROR 3819 (HY000): Check constraint 'chk_avail_seats' is violated.
-- INSERT INTO schedules (vehicle_id, route_id, departure_time, arrival_time, travel_date, base_price, available_seats)
-- VALUES (1, 1, '10:00 AM', '02:00 PM', '2026-09-20', 500.00, -5);

-- Test 10: CHECK Constraint: Invalid Passenger Age (chk_age: age > 0)
-- Expected Error: ERROR 3819 (HY000): Check constraint 'chk_age' is violated.
-- INSERT INTO passengers (booking_id, full_name, age, gender, seat_number)
-- VALUES (1, 'Invalid Age Passenger', -12, 'Male', 'B2');

-- Test 11: CHECK Constraint: Invalid Package Duration (chk_package_days: duration_days > 0)
-- Expected Error: ERROR 3819 (HY000): Check constraint 'chk_package_days' is violated.
-- INSERT INTO packages (title, destination, duration_days, price, description)
-- VALUES ('Impossible Trip', 'Goa', 0, 1500.00, 'Zero day trip');

-- Test 12: CHECK Constraint: Invalid Review Rating (chk_rating: rating BETWEEN 1 AND 5)
-- Expected Error: ERROR 3819 (HY000): Check constraint 'chk_rating' is violated.
-- INSERT INTO reviews (user_id, vehicle_id, rating, review_text)
-- VALUES (2, 1, 7, 'Seven stars out of five - invalid rating');


-- ============================================================================
-- SECTION 4: NULL VALUE HANDLING QUERIES (IS NULL / IS NOT NULL)
-- ============================================================================

-- 4.1: Find users with missing last name or missing phone number
SELECT id, first_name, last_name, email, phone
FROM users
WHERE last_name IS NULL OR phone IS NULL;

-- 4.2: Find complete user profiles (both last name and phone are provided)
SELECT id, first_name, last_name, email, phone
FROM users
WHERE last_name IS NOT NULL
  AND phone IS NOT NULL;

-- 4.3: Find passengers where emergency contact phone is not provided
SELECT id, booking_id, full_name, passenger_phone, seat_number
FROM passengers
WHERE passenger_phone IS NULL;

-- 4.4: Find tickets where QR code is missing or remarks are null
SELECT id, ticket_number, qr_code, remarks
FROM tickets
WHERE qr_code IS NULL OR remarks IS NULL;


-- ============================================================================
-- SECTION 5: BASIC SELECT QUERIES ACROSS CORE TABLES
-- ============================================================================

SELECT * FROM users;
SELECT * FROM vehicles;
SELECT * FROM routes;
SELECT * FROM schedules;
SELECT * FROM bookings;
SELECT * FROM passengers;
SELECT * FROM payments;
SELECT * FROM tickets;
SELECT * FROM packages;
SELECT * FROM reviews;


-- ============================================================================
-- SECTION 6: FILTERED QUERIES (WHERE CLAUSE)
-- ============================================================================

-- 6.1: Filter vehicles by type
SELECT id, name, carrier, vehicle_number, total_seats
FROM vehicles
WHERE LOWER(type) = 'bus';

-- 6.2: Filter schedules that have available seats
SELECT id, vehicle_id, route_id, travel_date, departure_time, base_price, available_seats
FROM schedules
WHERE available_seats > 0;

-- 6.3: Filter routes by distance
SELECT id, origin, destination, distance_km, estimated_duration
FROM routes
WHERE distance_km > 0;

-- 6.4: Filter bookings by confirmed status
SELECT id, booking_ref, user_id, schedule_id, total_passengers, total_price, status
FROM bookings
WHERE status = 'confirmed';

-- 6.5: Filter payments by completed status
SELECT id, transaction_id, booking_id, amount, payment_method, payment_status
FROM payments
WHERE payment_status = 'completed';


-- ============================================================================
-- SECTION 7: SORTING QUERIES (ORDER BY)
-- ============================================================================

-- 7.1: Fleet sorted by seating capacity descending
SELECT id, name, carrier, type, total_seats
FROM vehicles
ORDER BY total_seats DESC;

-- 7.2: Upcoming travel schedules sorted chronologically
SELECT id, vehicle_id, route_id, travel_date, departure_time, base_price
FROM schedules
ORDER BY travel_date ASC, departure_time ASC;

-- 7.3: Routes sorted by distance from longest to shortest
SELECT id, origin, destination, distance_km, estimated_duration
FROM routes
ORDER BY distance_km DESC;

-- 7.4: Recent bookings sorted by timestamp descending
SELECT id, booking_ref, user_id, total_price, status, booking_date
FROM bookings
ORDER BY booking_date DESC;

-- 7.5: Payments sorted by highest transaction amount
SELECT id, transaction_id, booking_id, amount, payment_method, payment_time
FROM payments
ORDER BY amount DESC;


-- ============================================================================
-- SECTION 8: SQL AGGREGATE FUNCTIONS & GROUP BY
-- Demonstrates: COUNT, SUM, AVG, MIN, MAX, GROUP BY, HAVING
-- ============================================================================

-- 8.1: System metrics summary
SELECT COUNT(*) AS total_users FROM users;
SELECT COUNT(*) AS total_vehicles FROM vehicles;
SELECT COUNT(*) AS total_routes FROM routes;
SELECT COUNT(*) AS total_schedules FROM schedules;
SELECT COUNT(*) AS total_bookings FROM bookings;
SELECT COUNT(*) AS total_passengers FROM passengers;
SELECT COUNT(*) AS total_payments FROM payments;

-- 8.2: Financial aggregates
SELECT
    COUNT(*) AS completed_transactions,
    SUM(amount) AS total_revenue,
    AVG(amount) AS average_ticket_payment,
    MIN(amount) AS lowest_payment,
    MAX(amount) AS highest_payment
FROM payments
WHERE payment_status = 'completed';

-- 8.3: Schedule pricing metrics
SELECT
    MIN(base_price) AS minimum_price,
    MAX(base_price) AS maximum_price,
    AVG(base_price) AS average_price
FROM schedules;

-- 8.4: GROUP BY: Booking count and total passenger volume per schedule
SELECT
    b.schedule_id,
    COUNT(*) AS total_bookings,
    SUM(b.total_passengers) AS total_passengers_booked,
    SUM(b.total_price) AS schedule_gross_revenue
FROM bookings b
GROUP BY b.schedule_id;

-- 8.5: GROUP BY with HAVING: Routes with multiple active bookings
SELECT
    r.origin,
    r.destination,
    COUNT(b.id) AS booking_count
FROM routes r
JOIN schedules s ON r.id = s.route_id
JOIN bookings b ON s.id = b.schedule_id
GROUP BY r.origin, r.destination
HAVING COUNT(b.id) >= 1;


-- ============================================================================
-- SECTION 9: MULTI-TABLE JOINS (INNER JOIN, LEFT JOIN)
-- ============================================================================

-- 9.1: Correct Three-Table Travel Schedule Join
-- Correct relationship: vehicles -> schedules -> routes
SELECT
    v.id AS vehicle_id,
    v.name AS vehicle_name,
    v.carrier,
    v.vehicle_number,
    v.type AS vehicle_type,
    r.id AS route_id,
    r.origin,
    r.destination,
    r.distance_km,
    r.estimated_duration,
    s.id AS schedule_id,
    s.departure_time,
    s.arrival_time,
    s.travel_date,
    s.base_price,
    s.available_seats
FROM vehicles v
JOIN schedules s ON s.vehicle_id = v.id
JOIN routes r ON s.route_id = r.id
ORDER BY s.travel_date ASC;

-- 9.2: Master Booking & Payment Audit Report (6-Table Join)
SELECT
    b.booking_ref,
    CONCAT(u.first_name, ' ', COALESCE(u.last_name, '')) AS booked_by,
    u.email AS user_email,
    v.carrier,
    v.name AS vehicle,
    v.type AS transport_mode,
    r.origin,
    r.destination,
    s.travel_date,
    s.departure_time,
    b.total_passengers,
    b.total_price,
    b.status AS booking_status,
    p.transaction_id,
    p.payment_method,
    p.payment_status
FROM bookings b
JOIN users u ON b.user_id = u.id
JOIN schedules s ON b.schedule_id = s.id
JOIN routes r ON s.route_id = r.id
JOIN vehicles v ON s.vehicle_id = v.id
LEFT JOIN payments p ON p.booking_id = b.id
ORDER BY b.booking_date DESC;

-- 9.3: Detailed Boarding Pass & Passenger Manifest Report
SELECT
    t.ticket_number,
    pax.full_name AS passenger_name,
    pax.age,
    pax.gender,
    pax.seat_number,
    v.carrier,
    v.name AS vehicle_name,
    v.vehicle_number,
    r.origin,
    r.destination,
    s.travel_date,
    s.departure_time,
    b.booking_ref,
    t.qr_code
FROM tickets t
JOIN passengers pax ON t.passenger_id = pax.id
JOIN bookings b ON t.booking_id = b.id
JOIN schedules s ON b.schedule_id = s.id
JOIN routes r ON s.route_id = r.id
JOIN vehicles v ON s.vehicle_id = v.id
ORDER BY t.id ASC;


-- ============================================================================
-- SECTION 10: DATABASE VIEWS EXECUTION & VERIFICATION
-- ============================================================================

-- View 1: Active Travel Schedules
-- Combines vehicles, schedules, and routes with active seat availability
SELECT * FROM v_active_schedules;

-- View 2: Route Revenue & Performance Summary
-- Aggregates confirmed passenger volume, completed earnings, and cancellations
SELECT * FROM v_route_revenue_summary;

-- ============================================================================
-- END OF PHASE 2 ADVANCED SQL DEMONSTRATION SCRIPT
-- ============================================================================
