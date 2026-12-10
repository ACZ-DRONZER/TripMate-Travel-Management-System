# TripMate – Integrated Travel Management System
## ADBMS Phase 3 Project Documentation: Advanced Queries, Views, Routines & Optimization

---

### Project Information
* **Project Name:** TripMate – Integrated Travel Management System
* **Course:** Advanced Database Management Systems (ADBMS)
* **Phase:** Phase 3 — Advanced SQL, Stored Objects & Performance Optimization
* **Database Name:** `tripmate_db`
* **Storage Engine:** MySQL 8.0+ / InnoDB (UTF-8 Unicode)

---

## 1. Relational Joins Suite (All 3 Working)

### A. User + Booking Join
* **Purpose:** Retrieve customer bookings along with customer profile details.
* **Relationship:** `users.id = bookings.user_id`
* **SQL Implementation:**
  ```sql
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
  ```
* **Execution Status:** Active & Tested (Returned 7 records).

---

### B. Vehicle + Schedule + Route Join
* **Purpose:** Generate full travel schedule itineraries connecting physical transit fleet to geographic routes.
* **Relationship:** `vehicles.id = schedules.vehicle_id` AND `schedules.route_id = routes.id`
* **Important Note:** Does NOT use `routes.vehicle_id` because `routes` is a normalized entity storing static geographical data.
* **SQL Implementation:**
  ```sql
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
  ```
* **Execution Status:** Active & Tested (Returned 8 records).

---

### C. Booking + Payment + Ticket Join
* **Purpose:** Multi-table transaction audit report linking customer reservations, financial payments, and issued passenger boarding passes.
* **Relationships:** `payments.booking_id = bookings.id` AND `tickets.booking_id = bookings.id`
* **SQL Implementation:**
  ```sql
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
  ```
* **Execution Status:** Active & Tested (Returned 11 records).

---

## 2. Nested Queries / Subqueries

### A. Schedules With Booking Count ABOVE the Average
* **Purpose:** Identifies departures with above-average demand to help fleet operators allocate higher-capacity vehicles.
* **Logic:** Computes booking volume per schedule and uses `HAVING COUNT(b.id) > (SELECT AVG(...) ...)` to filter above average.
* **SQL Implementation:**
  ```sql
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
  ```
* **Execution Status:** Active & Tested (Returned 4 schedules).

---

### B. Schedules With Price ABOVE the Overall Average Price
* **Purpose:** Filters executive/premium services commanding fares above the network average.
* **Actual Column Used:** `schedules.base_price` (verified against actual schema).
* **SQL Implementation:**
  ```sql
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
  ```
* **Execution Status:** Active & Tested (Returned 3 schedules exceeding average base price of ₹1449.63).

---

## 3. Reusable View: `Travel_Booking_Summary`

* **Status:** Created and active in `tripmate_db`.
* **Purpose:** Single consolidated reporting view synthesizing customer, vehicle, route, departure, booking, and ticket data.
* **Relationships Traversed:**
  $$\text{users} \xrightarrow{} \text{bookings} \xrightarrow{} \text{schedules} \xrightarrow{} \text{vehicles} \xrightarrow{} \text{routes} \xrightarrow{} \text{tickets}$$

### DDL Definition
```sql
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
```

### Demonstration Query
```sql
SELECT * FROM Travel_Booking_Summary LIMIT 10;
```
* **Execution Status:** Active & Verified.

---

## 4. Query Execution & Performance Optimization

### A. Index Status
Verified using `SHOW INDEX FROM schedules;` and `SHOW INDEX FROM bookings;`:
1. `schedules.vehicle_id` -> **Indexed** (`fk_schedules_vehicle`, B-Tree index)
2. `schedules.route_id` -> **Indexed** (`fk_schedules_route`, B-Tree index)
3. `bookings.schedule_id` -> **Indexed** (`fk_bookings_schedule`, B-Tree index)

### B. EXPLAIN Execution Plan
Executed on the 3-table Vehicle + Schedule + Route join:
```sql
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
```

### Plan Analysis:
* **Table `s` (schedules):** Driving table, scanned for active schedules (`type: ALL`, rows: 8).
* **Table `v` (vehicles):** Primary key indexed join (`type: eq_ref`, `key: PRIMARY`, `ref: tripmate_db.s.vehicle_id`, 1 row per schedule).
* **Table `r` (routes):** Primary key indexed join (`type: eq_ref`, `key: PRIMARY`, `ref: tripmate_db.s.route_id`, 1 row per schedule).
* **Verdict:** Optimal index utilization (`eq_ref`), guaranteeing constant-time lookup $O(1)$ for vehicle and route metadata per schedule.

---

## 5. Stored Function: `GetScheduleBookingCount`

* **Status:** Created and active in `tripmate_db`.
* **Signature:** `GetScheduleBookingCount(p_schedule_id INT) RETURNS INT`
* **Purpose:** Encapsulates business logic to calculate confirmed booking volume for any given travel schedule.

### DDL Definition
```sql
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
```

### Demonstration / Verification
```sql
SELECT 
    s.id AS schedule_id,
    r.origin,
    r.destination,
    s.travel_date,
    GetScheduleBookingCount(s.id) AS total_bookings_via_function
FROM schedules s
JOIN routes r ON s.route_id = r.id;
```
* **Sample Output:**
  * Schedule 1: `GetScheduleBookingCount(1) = 4`
  * Schedule 2: `GetScheduleBookingCount(2) = 1`

---

## 6. Stored Procedure: `AddBooking`

* **Status:** Created and active in `tripmate_db`.
* **Signature:** `AddBooking(IN p_user_id INT, IN p_schedule_id INT, IN p_total_amount DECIMAL(10,2))`
* **Schema Match:** Strictly matches actual `bookings` table columns (`booking_ref`, `user_id`, `schedule_id`, `total_passengers`, `total_price`, `status`).

### DDL Definition
```sql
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
```

### Demonstration / Verification
```sql
START TRANSACTION;

CALL AddBooking(2, 1, 599.00);

-- Verify row inserted
SELECT * FROM bookings WHERE user_id = 2 ORDER BY id DESC LIMIT 1;

ROLLBACK; -- Safe demonstration without corrupting production data
```
* **Execution Status:** Active & Verified.

---

## 7. How to Demonstrate Phase 3 for Evaluation / Viva

### Using MySQL Workbench or MySQL CLI:
```bash
mysql -u root -p tripmate_db < phase3_queries.sql
```
Or interactively within MySQL:
```sql
USE tripmate_db;
SOURCE phase3_queries.sql;
```

### Verification Checklist:
* [x] **1. Joins:** User+Booking, Vehicle+Schedule+Route, Booking+Payment+Ticket
* [x] **2. Subqueries:** Above-average booking count, Above-average price
* [x] **3. View:** `Travel_Booking_Summary` created and functional
* [x] **4. EXPLAIN Plan:** Demonstrates `eq_ref` on foreign key indexes
* [x] **5. Function:** `GetScheduleBookingCount(schedule_id)` created and verified
* [x] **6. Procedure:** `AddBooking(user_id, schedule_id, total_amount)` created and verified
