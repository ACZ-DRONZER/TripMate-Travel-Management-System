# TripMate – Integrated Travel Management System
## Advanced Database Management System (ADBMS) — Phase 2 Project Documentation

---

### Project Metadata
* **Project Title:** TripMate – Integrated Travel Management System
* **Course:** Advanced Database Management Systems (ADBMS)
* **Backend Framework:** Python Flask
* **Database Management System:** MySQL 8.0+ (InnoDB Engine, UTF-8 Unicode)
* **Database Name:** `tripmate_db`
* **Architecture:** Relational Schema (3NF Normalization) with ACID Transactions, Triggers, and Analytical Views

---

## 1. Executive Summary & Problem Resolution

### Previous Relational Issue
The legacy code contained an erroneous relational assumption:
```sql
-- INCORRECT OLD QUERY (FAILED WITH Unknown column 'r.vehicle_id')
FROM routes r
JOIN vehicles v ON r.vehicle_id = v.id
```
In real-world travel systems, a **Route** is a static geographical path (e.g., *Delhi to Mumbai*), while a **Vehicle** is physical transit inventory (e.g., *Boeing 787*). Neither belongs directly to the other.

### The True Normal Form Relationship
The entity linking a vehicle and a route on a specific calendar date and time is a **Schedule**:
```
  +------------------+             +------------------+
  |     VEHICLES     |             |      ROUTES      |
  | (id, carrier,    |             | (id, origin,     |
  |  vehicle_number, |             |  destination,    |
  |  total_seats...) |             |  distance_km...) |
  +--------+---------+             +--------+---------+
           |                                |
           | vehicle_id                     | route_id
           +--------------->+<--------------+
                            |
                 +----------v-----------+
                 |      SCHEDULES       |
                 | (id, travel_date,    |
                 |  departure_time,     |
                 |  arrival_time,       |
                 |  base_price,         |
                 |  available_seats...) |
                 +----------+-----------+
                            |
                            | schedule_id
                 +----------v-----------+
                 |       BOOKINGS       |
                 | (id, booking_ref,    |
                 |  user_id, status...) |
                 +----+-----+-----+-----+
                      |     |     |
          +-----------+     |     +-----------+
          |                 |                 |
+---------v---------+ +-----v-------+ +-------v---------+
|    PASSENGERS     | |  PAYMENTS   | |     TICKETS     |
| (id, full_name,   | | (id, amount,| | (id, ticket_no, |
|  seat_number...)  | |  txn_id...) | |  qr_code...)    |
+---------+---------+ +-------------+ +-----------------+
          |                                   ^
          +-----------------------------------+
                       passenger_id
```

### Correct Relational Join (Used Everywhere in TripMate)
```sql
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
    s.available_seats,
    s.remarks
FROM vehicles v
JOIN schedules s ON s.vehicle_id = v.id
JOIN routes r ON s.route_id = r.id;
```

---

## 2. Complete Database Schema (10 Normalized Tables)

### 1. `users`
*Stores registered travel accounts and administrative credentials.*
* `id` INT AUTO_INCREMENT PRIMARY KEY
* `first_name` VARCHAR(100) NOT NULL
* `last_name` VARCHAR(100) NULL *(Nullable)*
* `email` VARCHAR(255) NOT NULL UNIQUE *(Unique credential)*
* `password_hash` VARCHAR(255) NOT NULL *(Werkzeug scrypt hash)*
* `role` VARCHAR(50) NOT NULL DEFAULT 'user' *(Role-based access control)*
* `phone` VARCHAR(50) NULL *(Nullable)*
* `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP

### 2. `vehicles`
*Stores physical transportation assets (buses, trains, planes).*
* `id` INT AUTO_INCREMENT PRIMARY KEY
* `type` VARCHAR(50) NOT NULL *('bus', 'train', 'flight')*
* `name` VARCHAR(255) NOT NULL
* `carrier` VARCHAR(255) NOT NULL *(e.g. 'IndiGo', 'Indian Railways', 'IntrCity')*
* `vehicle_number` VARCHAR(100) NOT NULL UNIQUE *(Registration/flight number)*
* `total_seats` INT NOT NULL
* **Constraint:** `CHECK (total_seats > 0)`

### 3. `routes`
*Stores static geographic origin-destination pairs.*
* `id` INT AUTO_INCREMENT PRIMARY KEY
* `origin` VARCHAR(255) NOT NULL
* `destination` VARCHAR(255) NOT NULL
* `distance_km` DECIMAL(8, 2) NOT NULL
* `estimated_duration` VARCHAR(50) NOT NULL
* **Constraint:** `CHECK (distance_km >= 0)`

### 4. `schedules`
*Represents operational transit instances linking a vehicle and route.*
* `id` INT AUTO_INCREMENT PRIMARY KEY
* `vehicle_id` INT NOT NULL (FK -> `vehicles.id` ON DELETE CASCADE)
* `route_id` INT NOT NULL (FK -> `routes.id` ON DELETE CASCADE)
* `departure_time` VARCHAR(50) NOT NULL
* `arrival_time` VARCHAR(50) NOT NULL
* `travel_date` DATE NOT NULL
* `base_price` DECIMAL(10, 2) NOT NULL
* `available_seats` INT NOT NULL
* `remarks` TEXT NULL *(Nullable)*
* **Constraints:** `CHECK (base_price >= 0)`, `CHECK (available_seats >= 0)`

### 5. `bookings`
*Header record for each customer reservation.*
* `id` INT AUTO_INCREMENT PRIMARY KEY
* `booking_ref` VARCHAR(100) NOT NULL UNIQUE *(e.g. 'TM-BK-1001')*
* `user_id` INT NOT NULL (FK -> `users.id` ON DELETE RESTRICT)
* `schedule_id` INT NOT NULL (FK -> `schedules.id` ON DELETE RESTRICT)
* `total_passengers` INT NOT NULL
* `total_price` DECIMAL(10, 2) NOT NULL
* `status` VARCHAR(50) NOT NULL DEFAULT 'confirmed' *('confirmed', 'cancelled')*
* `booking_date` TIMESTAMP DEFAULT CURRENT_TIMESTAMP
* **Constraints:** `CHECK (total_passengers > 0)`, `CHECK (total_price >= 0)`

### 6. `passengers`
*Itemized travelers associated with each booking.*
* `id` INT AUTO_INCREMENT PRIMARY KEY
* `booking_id` INT NOT NULL (FK -> `bookings.id` ON DELETE CASCADE)
* `full_name` VARCHAR(255) NOT NULL
* `age` INT NOT NULL
* `gender` VARCHAR(20) NOT NULL
* `passenger_phone` VARCHAR(50) NULL *(Nullable)*
* `seat_number` VARCHAR(20) NOT NULL *(e.g. 'A1', '14F')*
* **Constraint:** `CHECK (age > 0)`

### 7. `payments`
*Financial ledger records for reservation payments.*
* `id` INT AUTO_INCREMENT PRIMARY KEY
* `transaction_id` VARCHAR(100) NOT NULL UNIQUE
* `booking_id` INT NOT NULL (FK -> `bookings.id` ON DELETE CASCADE)
* `amount` DECIMAL(10, 2) NOT NULL
* `payment_method` VARCHAR(100) NOT NULL *(e.g. 'UPI', 'Credit Card')*
* `payment_status` VARCHAR(50) NOT NULL DEFAULT 'completed' *('completed', 'refunded')*
* `payment_time` TIMESTAMP DEFAULT CURRENT_TIMESTAMP
* **Constraint:** `CHECK (amount >= 0)`

### 8. `tickets`
*Electronic boarding passes issued per passenger.*
* `id` INT AUTO_INCREMENT PRIMARY KEY
* `ticket_number` VARCHAR(100) NOT NULL UNIQUE *(e.g. 'TKT-9001')*
* `booking_id` INT NOT NULL (FK -> `bookings.id` ON DELETE CASCADE)
* `passenger_id` INT NOT NULL (FK -> `passengers.id` ON DELETE CASCADE)
* `qr_code` VARCHAR(255) NULL *(QR hash representation)*
* `issued_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP
* `remarks` TEXT NULL *(Nullable)*

### 9. `packages`
*Holiday tour packages bundling travel destinations.*
* `id` INT AUTO_INCREMENT PRIMARY KEY
* `title` VARCHAR(255) NOT NULL
* `destination` VARCHAR(255) NOT NULL
* `duration_days` INT NOT NULL
* `price` DECIMAL(10, 2) NOT NULL
* `description` TEXT NOT NULL
* `remarks` TEXT NULL
* **Constraints:** `CHECK (duration_days > 0)`, `CHECK (price >= 0)`

### 10. `reviews`
*User ratings and feedback per vehicle.*
* `id` INT AUTO_INCREMENT PRIMARY KEY
* `user_id` INT NOT NULL (FK -> `users.id` ON DELETE CASCADE)
* `vehicle_id` INT NOT NULL (FK -> `vehicles.id` ON DELETE CASCADE)
* `rating` INT NOT NULL
* `review_text` TEXT NULL
* `review_date` TIMESTAMP DEFAULT CURRENT_TIMESTAMP
* **Constraint:** `CHECK (rating BETWEEN 1 AND 5)`

---

## 3. Database Views

### View 1: `v_active_schedules`
*Aggregates active journey listings joining vehicle information, route details, and available seats.*
```sql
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
JOIN routes r ON s.route_id = r.id
WHERE s.available_seats > 0;
```

### View 2: `v_route_revenue_summary`
*Aggregates financial performance, total passengers, confirmed revenue, and cancellation loss per route.*
```sql
CREATE OR REPLACE VIEW v_route_revenue_summary AS
SELECT
    r.origin,
    r.destination,
    COUNT(b.id) AS total_bookings,
    SUM(CASE WHEN b.status = 'confirmed' THEN b.total_passengers ELSE 0 END) AS total_passengers_transported,
    COALESCE(SUM(CASE WHEN b.status = 'confirmed' THEN b.total_price ELSE 0 END), 0) AS confirmed_revenue,
    COALESCE(SUM(CASE WHEN b.status = 'cancelled' THEN b.total_price ELSE 0 END), 0) AS lost_to_cancellation
FROM routes r
LEFT JOIN schedules s ON r.id = s.route_id
LEFT JOIN bookings b ON s.id = b.schedule_id
GROUP BY r.id, r.origin, r.destination;
```

---

## 4. Phase 2 ADBMS Concept Demonstrations

### A. DDL Concepts Demonstrated
1. **PRIMARY KEY:** `id` in all 10 tables guarantees entity uniqueness.
2. **FOREIGN KEY:** Enforces referential integrity across schedules, bookings, passengers, payments, tickets, and reviews.
3. **NOT NULL:** Prevents critical missing data (`first_name`, `email`, `total_seats`, `departure_time`).
4. **UNIQUE:** Prevents duplicates (`users.email`, `vehicles.vehicle_number`, `bookings.booking_ref`, `payments.transaction_id`, `tickets.ticket_number`).
5. **CHECK:** Domain validation (`total_seats > 0`, `distance_km >= 0`, `base_price >= 0`, `available_seats >= 0`, `age > 0`, `rating BETWEEN 1 AND 5`).
6. **DEFAULT:** Automatic standard values (`role = 'user'`, `status = 'confirmed'`, `CURRENT_TIMESTAMP`).
7. **AUTO_INCREMENT:** Automatic monotonic surrogate key generation.

### B. DML Operations Demonstrated
All DML demonstrations in `phase2_queries.sql` are encapsulated in transactions with `ROLLBACK` where appropriate:
* **INSERT:** Adding new traveler records into `users` and `packages`.
* **UPDATE:** Applying promotional price adjustments to `schedules`.
* **DELETE:** Removing demonstration package records cleanly.

### C. Constraint Testing Matrix (12 Test Cases)

| Test # | Constraint Under Test | Target Table | Invalid Condition | Expected MySQL Error Code & Message |
| :--- | :--- | :--- | :--- | :--- |
| **1** | `UNIQUE` | `users` | Duplicate `email` | `ERROR 1062 (23000): Duplicate entry 'admin@tripmate.com' for key 'users.email'` |
| **2** | `UNIQUE` | `vehicles` | Duplicate `vehicle_number` | `ERROR 1062 (23000): Duplicate entry 'DL-01-AB-1234' for key 'vehicles.vehicle_number'` |
| **3** | `UNIQUE` | `payments` | Duplicate `transaction_id` | `ERROR 1062 (23000): Duplicate entry 'TXN-88001122' for key 'payments.transaction_id'` |
| **4** | `UNIQUE` | `tickets` | Duplicate `ticket_number` | `ERROR 1062 (23000): Duplicate entry 'TKT-9001' for key 'tickets.ticket_number'` |
| **5** | `NOT NULL` | `users` | `NULL` in `first_name` | `ERROR 1048 (23000): Column 'first_name' cannot be null` |
| **6** | `CHECK` (`chk_distance`) | `routes` | `distance_km = -210` | `ERROR 3819 (HY000): Check constraint 'chk_distance' is violated.` |
| **7** | `CHECK` (`chk_total_seats`) | `vehicles` | `total_seats = 0` | `ERROR 3819 (HY000): Check constraint 'chk_total_seats' is violated.` |
| **8** | `CHECK` (`chk_base_price`) | `schedules` | `base_price = -450` | `ERROR 3819 (HY000): Check constraint 'chk_base_price' is violated.` |
| **9** | `CHECK` (`chk_avail_seats`) | `schedules` | `available_seats = -5` | `ERROR 3819 (HY000): Check constraint 'chk_avail_seats' is violated.` |
| **10** | `CHECK` (`chk_age`) | `passengers` | `age = -12` | `ERROR 3819 (HY000): Check constraint 'chk_age' is violated.` |
| **11** | `CHECK` (`chk_package_days`)| `packages` | `duration_days = 0` | `ERROR 3819 (HY000): Check constraint 'chk_package_days' is violated.` |
| **12** | `CHECK` (`chk_rating`) | `reviews` | `rating = 7` | `ERROR 3819 (HY000): Check constraint 'chk_rating' is violated.` |

### D. NULL Handling
The system safely manages NULL fields:
* `users.last_name`: Combines cleanly as `f"{first_name} {last_name}".strip()` or `CONCAT(first_name, ' ', COALESCE(last_name, ''))`.
* `users.phone` & `passengers.passenger_phone`: Optional emergency contact numbers.
* `tickets.qr_code`: Supports offline physical checks when digital QR code is unavailable.
* `schedules.remarks` & `packages.remarks`: Optional notes.
* `reviews.review_text`: Rating-only reviews without text.

### E. ACID Database Transactions in Booking Flow
When a user books seats via `/book/<schedule_id>`, all operations succeed or fail atomically:
1. **START TRANSACTION / FOR UPDATE:** Schedule seats are verified.
2. **INSERT bookings:** Header record created.
3. **INSERT passengers:** Passenger manifest rows added.
4. **INSERT payments:** Transaction marked completed.
5. **INSERT tickets:** Individual boarding tickets and QR passes issued.
6. **UPDATE schedules:** Available seats decremented.
7. **COMMIT:** If any step fails, `ROLLBACK` executes, ensuring zero corrupted or half-completed bookings.

---

## 5. How to Run the Application & Phase 2 SQL

### Environment Setup
1. Open PowerShell terminal in the project root:
```powershell
cd "c:\Users\alenm\OneDrive\Desktop\TripMate Flask\TripMate"
```

2. Confirm `.env` configuration:
```ini
DB_TYPE=mysql
DB_HOST=localhost
DB_PORT=3306
DB_USER=root
DB_PASSWORD=alen123
DB_NAME=tripmate_db
SECRET_KEY=tripmate-super-secret-key-2026
FLASK_DEBUG=True
FLASK_PORT=5000
```

### Running the Flask Application
Run using the virtual environment:
```powershell
.\.venv\Scripts\python.exe app.py
```
Open your browser and navigate to:
```
http://127.0.0.1:5000
```

### Demo Accounts for Testing
* **Administrator:**
  * **Email:** `admin@tripmate.com`
  * **Password:** `admin123`
  * **Access:** Admin Dashboard (`/admin`), Add Route/Schedule, Fleet view, Revenue metrics.
* **Standard User:**
  * **Email:** `john.doe@example.com`
  * **Password:** `user123`
  * **Access:** Search routes (`/search`), Book tickets, View Boarding Pass (`/ticket/<ref>`), Cancel and Refund bookings (`/bookings`).

### Running Phase 2 SQL Demonstrations
You can run the demonstration script `phase2_queries.sql` in MySQL Workbench or via MySQL Command Line Client:
```bash
mysql -u root -p tripmate_db < phase2_queries.sql
```
Or interactively inspect the queries:
```sql
USE tripmate_db;
SOURCE phase2_queries.sql;
```

### Running Automated Test Suite
To verify all pages and database operations automatically:
```powershell
.\.venv\Scripts\python.exe test_system.py
```
**Expected Result:**
```
test_01_home_page (__main__.TestTripMate) ... ok
test_02_search_page (__main__.TestTripMate) ... ok
test_03_auth_and_booking_flow (__main__.TestTripMate) ... ok
test_04_admin_dashboard (__main__.TestTripMate) ... ok

----------------------------------------------------------------------
Ran 4 tests in 1.6s

OK
PASSED: Home Page
PASSED: Search Filtering
PASSED: User Registration & Auto-login
PASSED: Schedule Booking & Payment Creation
PASSED: Schedule available_seats decrement
PASSED: My Bookings Retrieval
PASSED: E-Ticket View
PASSED: Booking Cancellation & Seat Restoration
PASSED: Admin Dashboard & Aggregate Statistics
PASSED: Admin Route & Schedule Addition
```

---

## 6. Summary of Fixed Files

1. **`app.py`**:
   - Resolved `Unknown column 'r.vehicle_id'` error completely.
   - Converted all route queries to the correct 3-table join (`vehicles` -> `schedules` -> `routes`).
   - Replaced old non-existent columns (`r.price`, `r.duration`, `b.route_id`, `passengers_count`, `v.number`, etc.) with actual schema columns.
   - Built atomic ACID transactions for booking with passengers, payments, tickets, and seat updates.
   - Added cancellation seat restoration.
   - Updated user authentication to work with `first_name`, `last_name`, and Werkzeug password hashing.
   - Updated Admin dashboard aggregates (`COUNT`, `SUM`).
   - Implemented Admin Add Schedule/Route with static route reuse.
2. **`database.py`**:
   - Removed obsolete table creation that was altering the schema.
   - Added connection verification and transaction methods (`begin()`, `commit()`, `rollback()`).
   - Ensured demo users have valid Werkzeug hashes.
3. **`templates/ticket.html`**:
   - Added passenger ticket manifest table showing individual ticket numbers, passenger age, gender, seat numbers, and QR code badges.
4. **`templates/search.html`**:
   - Updated booking modal action to target `schedule_id`.
5. **`templates/register.html`**:
   - Split name into First Name and Last Name inputs matching `users` table.
6. **`templates/admin.html`**:
   - Fixed vehicle number reference (`v.vehicle_number`), added `distance_km` and `remarks` fields.
7. **`test_system.py`**:
   - Aligned test queries with `schedules` table and verified end-to-end booking and cancellation.
8. **`phase2_queries.sql`**:
   - Standalone, safe Phase 2 SQL demonstration script covering DDL, DML, 12 Constraint Tests, NULL queries, Aggregates, Joins, and Views.
9. **`README_PHASE2.md`**:
   - Comprehensive Phase 2 ADBMS documentation for college demonstration.
