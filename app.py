import os
import random
import string
import datetime
from functools import wraps
from dotenv import load_dotenv
from flask import Flask, render_template, request, redirect, url_for, flash, session, g
from werkzeug.security import generate_password_hash, check_password_hash
from database import get_db_connection, init_db

# Load environment configuration
load_dotenv()

app = Flask(__name__)
app.secret_key = os.getenv("SECRET_KEY", "tripmate-super-secret-key-2026")

# Validate database on startup
init_db()


# ---------------------------------------------------------
# AUTH HELPERS & CONTEXT PROCESSOR
# ---------------------------------------------------------

def get_current_user():
    """Returns the current logged-in user details dictionary or None."""
    user_id = session.get("user_id")
    if not user_id:
        return None
    conn = get_db_connection()
    user = conn.execute(
        "SELECT id, first_name, last_name, email, role, phone, created_at FROM users WHERE id = %s",
        (user_id,)
    ).fetchone()
    conn.close()

    if user:
        u = dict(user)
        full_name = f"{u['first_name']} {u['last_name']}".strip() if u.get("last_name") else u["first_name"]
        u["name"] = full_name
        return u
    return None


@app.context_processor
def inject_user():
    """Injects current_user into all Jinja templates."""
    user = get_current_user()
    return {
        "current_user": user,
        "is_logged_in": user is not None,
        "is_admin": user.get("role") == "admin" if user else False
    }


def login_required(f):
    @wraps(f)
    def decorated_function(*args, **kwargs):
        if "user_id" not in session:
            flash("Please log in to access this page.", "warning")
            return redirect(url_for("login", next=request.url))
        return f(*args, **kwargs)
    return decorated_function


def admin_required(f):
    @wraps(f)
    def decorated_function(*args, **kwargs):
        if "user_id" not in session:
            flash("Please log in with an admin account.", "warning")
            return redirect(url_for("login", next=request.url))
        if session.get("user_role") != "admin":
            flash("Access denied: Admin privileges required.", "danger")
            return redirect(url_for("home"))
        return f(*args, **kwargs)
    return decorated_function


# ---------------------------------------------------------
# ROUTES: HOME & SEARCH
# ---------------------------------------------------------

@app.route("/")
def home():
    conn = get_db_connection()

    # Standard 3-table join query for schedules + vehicles + routes
    base_schedule_sql = """
        SELECT
            v.id AS vehicle_id,
            v.name AS vehicle_name,
            v.carrier,
            v.vehicle_number,
            v.type AS vehicle_type,
            v.total_seats,
            r.id AS route_id,
            r.origin,
            r.destination,
            r.distance_km,
            r.estimated_duration,
            r.estimated_duration AS duration,
            s.id AS schedule_id,
            s.id AS id,
            s.departure_time,
            s.arrival_time,
            s.travel_date,
            s.base_price,
            s.base_price AS price,
            s.available_seats,
            s.remarks
        FROM vehicles v
        JOIN schedules s ON s.vehicle_id = v.id
        JOIN routes r ON s.route_id = r.id
        WHERE LOWER(v.type) = %s
          AND s.available_seats > 0
        ORDER BY s.travel_date ASC, s.departure_time ASC
        LIMIT 6;
    """

    featured_buses = conn.execute(base_schedule_sql, ("bus",)).fetchall()
    featured_trains = conn.execute(base_schedule_sql, ("train",)).fetchall()
    featured_flights = conn.execute(base_schedule_sql, ("flight",)).fetchall()

    # Get distinct cities for autocomplete dropdown
    cities = conn.execute("""
        SELECT origin AS city FROM routes
        UNION
        SELECT destination AS city FROM routes
        ORDER BY city ASC;
    """).fetchall()
    city_list = [c["city"] for c in cities if c.get("city")]

    conn.close()
    return render_template(
        "home.html",
        featured_buses=featured_buses,
        featured_trains=featured_trains,
        featured_flights=featured_flights,
        city_list=city_list
    )


@app.route("/search")
def search():
    origin = request.args.get("from", "").strip()
    destination = request.args.get("to", "").strip()
    travel_date = request.args.get("date", "").strip()
    transport = request.args.get("transport", "").strip().lower()
    passengers = int(request.args.get("passengers", 1) or 1)
    if passengers < 1:
        passengers = 1

    conn = get_db_connection()

    # Search query combining vehicles, schedules, and routes
    query = """
        SELECT
            v.id AS vehicle_id,
            v.name AS vehicle_name,
            v.carrier,
            v.vehicle_number,
            v.type AS vehicle_type,
            v.total_seats,
            r.id AS route_id,
            r.origin,
            r.destination,
            r.distance_km,
            r.estimated_duration,
            r.estimated_duration AS duration,
            s.id AS schedule_id,
            s.id AS id,
            s.departure_time,
            s.arrival_time,
            s.travel_date,
            s.base_price,
            s.base_price AS price,
            s.available_seats,
            s.remarks
        FROM vehicles v
        JOIN schedules s ON s.vehicle_id = v.id
        JOIN routes r ON s.route_id = r.id
        WHERE 1=1
    """
    params = []

    if origin:
        query += " AND LOWER(r.origin) LIKE %s"
        params.append(f"%{origin.lower()}%")

    if destination:
        query += " AND LOWER(r.destination) LIKE %s"
        params.append(f"%{destination.lower()}%")

    if travel_date:
        query += " AND s.travel_date = %s"
        params.append(travel_date)

    if transport and transport != "all":
        query += " AND LOWER(v.type) = %s"
        params.append(transport)

    query += " AND s.available_seats >= %s"
    params.append(passengers)

    query += " ORDER BY s.travel_date ASC, s.base_price ASC"

    routes = conn.execute(query, params).fetchall()

    # Distinct cities list for autocomplete
    cities = conn.execute("""
        SELECT origin AS city FROM routes
        UNION
        SELECT destination AS city FROM routes
        ORDER BY city ASC;
    """).fetchall()
    city_list = [c["city"] for c in cities if c.get("city")]

    conn.close()

    has_searched = bool(origin or destination or travel_date or transport)

    return render_template(
        "search.html",
        routes=routes,
        has_searched=has_searched,
        search_from=origin,
        search_to=destination,
        search_date=travel_date,
        search_transport=transport,
        search_passengers=passengers,
        city_list=city_list
    )


# ---------------------------------------------------------
# ROUTES: AUTHENTICATION
# ---------------------------------------------------------

@app.route("/login", methods=["GET", "POST"])
def login():
    if "user_id" in session:
        return redirect(url_for("home"))

    if request.method == "POST":
        email = request.form.get("email", "").strip().lower()
        password = request.form.get("password", "")

        conn = get_db_connection()
        user = conn.execute(
            "SELECT id, first_name, last_name, email, password_hash, role, phone FROM users WHERE LOWER(email) = %s",
            (email,)
        ).fetchone()
        conn.close()

        if user and check_password_hash(user["password_hash"], password):
            session["user_id"] = user["id"]
            full_name = f"{user['first_name']} {user['last_name']}".strip() if user.get("last_name") else user["first_name"]
            session["user_name"] = full_name
            session["user_email"] = user["email"]
            session["user_role"] = user["role"]

            flash(f"Welcome back, {full_name}!", "success")
            next_url = request.args.get("next")
            if next_url:
                return redirect(next_url)
            if user["role"] == "admin":
                return redirect(url_for("admin"))
            return redirect(url_for("home"))
        else:
            flash("Invalid email or password. Please try again.", "danger")

    return render_template("login.html")


@app.route("/register", methods=["GET", "POST"])
def register():
    if "user_id" in session:
        return redirect(url_for("home"))

    if request.method == "POST":
        # Accept either first_name/last_name or full name field
        first_name = request.form.get("first_name", "").strip()
        last_name = request.form.get("last_name", "").strip() or None
        name_input = request.form.get("name", "").strip()

        if not first_name and name_input:
            parts = name_input.split(" ", 1)
            first_name = parts[0]
            last_name = parts[1] if len(parts) > 1 else None

        email = request.form.get("email", "").strip().lower()
        password = request.form.get("password", "")
        phone = request.form.get("phone", "").strip() or None

        if not first_name or not email or not password:
            flash("Please fill in all required fields (Name, Email, Password).", "warning")
            return render_template("register.html")

        conn = get_db_connection()
        existing_user = conn.execute("SELECT id FROM users WHERE LOWER(email) = %s", (email,)).fetchone()

        if existing_user:
            conn.close()
            flash("An account with this email already exists. Please log in.", "danger")
            return redirect(url_for("login"))

        password_hash = generate_password_hash(password)
        cursor = conn.cursor()
        cursor.execute("""
            INSERT INTO users (first_name, last_name, email, password_hash, role, phone)
            VALUES (%s, %s, %s, %s, 'user', %s)
        """, (first_name, last_name, email, password_hash, phone))
        conn.commit()
        new_user_id = cursor.lastrowid
        conn.close()

        # Automatically log the user in
        session["user_id"] = new_user_id
        full_name = f"{first_name} {last_name}".strip() if last_name else first_name
        session["user_name"] = full_name
        session["user_email"] = email
        session["user_role"] = "user"

        flash("Account created successfully! Welcome to TripMate.", "success")
        return redirect(url_for("home"))

    return render_template("register.html")


@app.route("/logout")
def logout():
    session.clear()
    flash("You have been successfully logged out.", "info")
    return redirect(url_for("login"))


# ---------------------------------------------------------
# ROUTES: BOOKINGS & TICKETS (ACID TRANSACTIONS)
# ---------------------------------------------------------

@app.route("/book/<int:schedule_id>", methods=["POST"])
@login_required
def book_route(schedule_id):
    # Form validation: passenger count
    try:
        passengers_count = int(request.form.get("passengers_count", 1) or 1)
    except (ValueError, TypeError):
        flash("Invalid passenger count. Please enter a valid number.", "danger")
        return redirect(url_for("search"))

    if passengers_count <= 0:
        flash("Booking error: Passenger count must be at least 1 (cannot be zero or negative).", "danger")
        return redirect(url_for("search"))

    user_id = session.get("user_id")
    if not user_id:
        flash("Please log in to make a booking.", "warning")
        return redirect(url_for("login"))

    payment_method = request.form.get("payment_method", "UPI / QR Code").strip()

    # Collect passenger names from form list or comma-separated string
    raw_names = request.form.getlist("passenger_names")
    passenger_name_list = []
    for item in raw_names:
        for n in item.split(","):
            cleaned = n.strip()
            if cleaned:
                passenger_name_list.append(cleaned)

    # Fallback to current user name if empty
    user_name = session.get("user_name", "Primary Passenger")
    while len(passenger_name_list) < passengers_count:
        p_index = len(passenger_name_list) + 1
        passenger_name_list.append(user_name if p_index == 1 else f"Passenger {p_index}")

    conn = get_db_connection()
    cursor = conn.cursor()

    try:
        # Phase 4 Transaction Sequence:
        # START TRANSACTION
        cursor.execute("START TRANSACTION")

        # Step 0: Validate that user exists in database
        cursor.execute("SELECT id, first_name, email FROM users WHERE id = %s", (user_id,))
        user_row = cursor.fetchone()
        if not user_row:
            conn.rollback()
            conn.close()
            flash("Booking error: User account does not exist or has been removed.", "danger")
            return redirect(url_for("home"))

        # Step 1 & Step 2: Concurrency Lock (FOR UPDATE) & check schedule existence & seat count
        cursor.execute("""
            SELECT
                s.id,
                s.vehicle_id,
                s.route_id,
                s.departure_time,
                s.arrival_time,
                s.travel_date,
                s.base_price,
                s.available_seats,
                v.name AS vehicle_name,
                v.carrier,
                v.type AS vehicle_type,
                v.vehicle_number,
                r.origin,
                r.destination
            FROM schedules s
            JOIN vehicles v ON s.vehicle_id = v.id
            JOIN routes r ON s.route_id = r.id
            WHERE s.id = %s
            FOR UPDATE
        """, (schedule_id,))
        schedule = cursor.fetchone()

        if not schedule:
            conn.rollback()
            conn.close()
            flash("Selected travel schedule was not found.", "danger")
            return redirect(url_for("search"))

        # Price validation
        base_price = float(schedule["base_price"])
        if base_price < 0:
            conn.rollback()
            conn.close()
            flash("Booking error: Schedule price cannot be negative.", "danger")
            return redirect(url_for("search"))

        total_price = round(base_price * passengers_count, 2)
        if total_price < 0:
            conn.rollback()
            conn.close()
            flash("Booking error: Total booking price cannot be negative.", "danger")
            return redirect(url_for("search"))

        # Check available seats against requested count
        current_available = schedule["available_seats"]
        if current_available < passengers_count:
            conn.rollback()
            conn.close()
            flash(f"Booking error: Insufficient seats available. Requested {passengers_count}, but only {current_available} seats remain.", "danger")
            return redirect(url_for("search"))

        # Step 3: Insert booking into bookings table
        booking_ref = f"TM-BK-{random.randint(10000, 99999)}"
        cursor.execute("""
            INSERT INTO bookings (booking_ref, user_id, schedule_id, total_passengers, total_price, status)
            VALUES (%s, %s, %s, %s, %s, 'confirmed')
        """, (booking_ref, user_id, schedule_id, passengers_count, total_price))
        booking_id = cursor.lastrowid

        # Insert passenger records
        seat_prefix = "A" if schedule["vehicle_type"] == "bus" else ("C" if schedule["vehicle_type"] == "train" else "F")
        passenger_ids = []

        for idx in range(passengers_count):
            p_name = passenger_name_list[idx]
            p_age = 25  # Sensible default passing age > 0 check
            p_gender = "General"
            p_seat = f"{seat_prefix}{random.randint(1, 45)}"

            cursor.execute("""
                INSERT INTO passengers (booking_id, full_name, age, gender, passenger_phone, seat_number)
                VALUES (%s, %s, %s, %s, NULL, %s)
            """, (booking_id, p_name, p_age, p_gender, p_seat))
            pid = cursor.lastrowid
            passenger_ids.append((pid, p_name, p_seat))

        # Insert Payment record
        txn_id = f"TXN-{random.randint(10000000, 99999999)}"
        cursor.execute("""
            INSERT INTO payments (transaction_id, booking_id, amount, payment_method, payment_status)
            VALUES (%s, %s, %s, %s, 'completed')
        """, (txn_id, booking_id, total_price, payment_method))

        # Insert Ticket records for each passenger
        for pid, p_name, p_seat in passenger_ids:
            tkt_number = f"TKT-{random.randint(10000, 99999)}"
            qr_code = f"QR_{booking_ref}_{pid}_{p_seat}"
            remarks = f"Boarding pass for {p_name} ({schedule['origin']} to {schedule['destination']})"
            cursor.execute("""
                INSERT INTO tickets (ticket_number, booking_id, passenger_id, qr_code, remarks)
                VALUES (%s, %s, %s, %s, %s)
            """, (tkt_number, booking_id, pid, qr_code, remarks))

        # Step 4: SAVEPOINT before final seat update
        cursor.execute("SAVEPOINT before_seat_update")

        # Step 5: Update schedules.available_seats atomically
        cursor.execute("""
            UPDATE schedules
            SET available_seats = available_seats - %s
            WHERE id = %s AND available_seats >= %s
        """, (passengers_count, schedule_id, passengers_count))

        if cursor.rowcount == 0:
            cursor.execute("ROLLBACK TO SAVEPOINT before_seat_update")
            raise Exception("Unable to reserve seats: insufficient seats or concurrent update conflict.")

        # Step 6: Commit transaction
        conn.commit()
        conn.close()

        flash(f"Booking Confirmed! Your Reference ID is {booking_ref}.", "success")
        return redirect(url_for("view_ticket", booking_ref=booking_ref))

    except Exception as e:
        try:
            conn.rollback()
        except Exception:
            pass
        finally:
            conn.close()
        flash(f"Transaction failed: {str(e)}", "danger")
        return redirect(url_for("search"))


@app.route("/bookings")
@login_required
def bookings():
    conn = get_db_connection()

    # Join bookings -> schedules -> routes -> vehicles -> payments
    user_bookings = conn.execute("""
        SELECT
            b.id,
            b.booking_ref,
            b.user_id,
            b.schedule_id,
            b.total_passengers,
            b.total_passengers AS passengers_count,
            b.total_price,
            b.status,
            b.booking_date,
            b.booking_date AS created_at,
            r.origin,
            r.destination,
            r.distance_km,
            r.estimated_duration,
            r.estimated_duration AS duration,
            s.travel_date,
            s.departure_time,
            s.arrival_time,
            s.base_price AS unit_price,
            v.name AS vehicle_name,
            v.carrier,
            v.vehicle_number,
            v.type AS vehicle_type,
            p.transaction_id,
            p.payment_method,
            p.payment_status,
            (
                SELECT GROUP_CONCAT(pax.full_name SEPARATOR ', ')
                FROM passengers pax
                WHERE pax.booking_id = b.id
            ) AS passenger_names
        FROM bookings b
        JOIN schedules s ON b.schedule_id = s.id
        JOIN routes r ON s.route_id = r.id
        JOIN vehicles v ON s.vehicle_id = v.id
        LEFT JOIN payments p ON p.booking_id = b.id
        WHERE b.user_id = %s
        ORDER BY b.booking_date DESC;
    """, (session["user_id"],)).fetchall()

    conn.close()
    return render_template("bookings.html", bookings=user_bookings)


@app.route("/ticket/<booking_ref>")
@login_required
def view_ticket(booking_ref):
    conn = get_db_connection()

    # Fetch booking and journey summary
    booking = conn.execute("""
        SELECT
            b.id,
            b.booking_ref,
            b.user_id,
            b.schedule_id,
            b.total_passengers,
            b.total_passengers AS passengers_count,
            b.total_price,
            b.status,
            b.booking_date,
            u.first_name,
            u.last_name,
            CONCAT(u.first_name, ' ', COALESCE(u.last_name, '')) AS user_name,
            u.email AS user_email,
            u.phone AS user_phone,
            r.origin,
            r.destination,
            r.distance_km,
            r.estimated_duration,
            r.estimated_duration AS duration,
            s.travel_date,
            s.departure_time,
            s.arrival_time,
            s.base_price AS unit_price,
            v.name AS vehicle_name,
            v.carrier,
            v.vehicle_number,
            v.type AS vehicle_type,
            p.transaction_id,
            p.payment_method,
            p.payment_status,
            p.amount AS payment_amount,
            (
                SELECT GROUP_CONCAT(pax.full_name SEPARATOR ', ')
                FROM passengers pax
                WHERE pax.booking_id = b.id
            ) AS passenger_names
        FROM bookings b
        JOIN users u ON b.user_id = u.id
        JOIN schedules s ON b.schedule_id = s.id
        JOIN routes r ON s.route_id = r.id
        JOIN vehicles v ON s.vehicle_id = v.id
        LEFT JOIN payments p ON p.booking_id = b.id
        WHERE b.booking_ref = %s;
    """, (booking_ref,)).fetchone()

    if not booking:
        conn.close()
        flash("Booking ticket not found.", "danger")
        return redirect(url_for("bookings"))

    # Only allow ticket owner or admin
    if booking["user_id"] != session["user_id"] and session.get("user_role") != "admin":
        conn.close()
        flash("You are not authorized to view this ticket.", "danger")
        return redirect(url_for("bookings"))

    # Fetch individual tickets & passenger records for this booking
    tickets = conn.execute("""
        SELECT
            t.id AS ticket_id,
            t.ticket_number,
            t.qr_code,
            t.remarks AS ticket_remarks,
            t.issued_at,
            pax.id AS passenger_id,
            pax.full_name,
            pax.age,
            pax.gender,
            pax.passenger_phone,
            pax.seat_number
        FROM tickets t
        JOIN passengers pax ON t.passenger_id = pax.id
        WHERE t.booking_id = %s
        ORDER BY t.id ASC;
    """, (booking["id"],)).fetchall()

    conn.close()
    return render_template("ticket.html", booking=booking, tickets=tickets)


@app.route("/cancel-booking/<int:booking_id>", methods=["POST"])
@login_required
def cancel_booking(booking_id):
    conn = get_db_connection()
    booking = conn.execute("SELECT * FROM bookings WHERE id = %s", (booking_id,)).fetchone()

    if not booking:
        conn.close()
        flash("Booking not found.", "danger")
        return redirect(url_for("bookings"))

    if booking["user_id"] != session["user_id"] and session.get("user_role") != "admin":
        conn.close()
        flash("Unauthorized action.", "danger")
        return redirect(url_for("bookings"))

    if booking["status"] == "cancelled":
        conn.close()
        flash("This booking is already cancelled.", "info")
        return redirect(url_for("bookings"))

    cursor = conn.cursor()
    try:
        cursor.execute("START TRANSACTION")

        # Lock schedule row
        cursor.execute("SELECT id, available_seats FROM schedules WHERE id = %s FOR UPDATE", (booking["schedule_id"],))

        # Update booking status
        cursor.execute("UPDATE bookings SET status = 'cancelled' WHERE id = %s", (booking_id,))

        # Update payment status
        cursor.execute("UPDATE payments SET payment_status = 'refunded' WHERE booking_id = %s", (booking_id,))

        # Restore schedule seats
        cursor.execute("""
            UPDATE schedules
            SET available_seats = available_seats + %s
            WHERE id = %s
        """, (booking["total_passengers"], booking["schedule_id"]))

        conn.commit()
        conn.close()

        flash(f"Booking {booking['booking_ref']} cancelled successfully. Refund initiated.", "success")
    except Exception as e:
        try:
            conn.rollback()
        except Exception:
            pass
        finally:
            conn.close()
        flash(f"Cancellation error: {str(e)}", "danger")

    return redirect(url_for("bookings"))


# ---------------------------------------------------------
# ROUTES: ADMIN DASHBOARD
# ---------------------------------------------------------

@app.route("/admin")
@admin_required
def admin():
    conn = get_db_connection()

    # Aggregate Statistics using SQL functions
    total_bookings = conn.execute("SELECT COUNT(*) AS count FROM bookings").fetchone()["count"]
    total_passengers = conn.execute("SELECT COUNT(*) AS count FROM passengers").fetchone()["count"]
    total_vehicles = conn.execute("SELECT COUNT(*) AS count FROM vehicles").fetchone()["count"]
    total_routes = conn.execute("SELECT COUNT(*) AS count FROM routes").fetchone()["count"]
    total_schedules = conn.execute("SELECT COUNT(*) AS count FROM schedules").fetchone()["count"]
    total_payments = conn.execute("SELECT COUNT(*) AS count FROM payments").fetchone()["count"]
    total_revenue = conn.execute("""
        SELECT COALESCE(SUM(amount), 0) AS rev
        FROM payments
        WHERE payment_status = 'completed'
    """).fetchone()["rev"]

    # Recent Bookings with full relational detail
    recent_bookings = conn.execute("""
        SELECT
            b.id,
            b.booking_ref,
            b.total_passengers,
            b.total_price,
            b.status,
            b.booking_date,
            CONCAT(u.first_name, ' ', COALESCE(u.last_name, '')) AS user_name,
            u.email AS user_email,
            r.origin,
            r.destination,
            s.travel_date,
            v.name AS vehicle_name,
            v.type AS vehicle_type,
            v.carrier
        FROM bookings b
        LEFT JOIN users u ON b.user_id = u.id
        LEFT JOIN schedules s ON b.schedule_id = s.id
        LEFT JOIN routes r ON s.route_id = r.id
        LEFT JOIN vehicles v ON s.vehicle_id = v.id
        ORDER BY b.booking_date DESC
        LIMIT 10;
    """).fetchall()

    # Active schedules
    schedules_list = conn.execute("""
        SELECT
            s.id AS schedule_id,
            s.id AS id,
            s.departure_time,
            s.arrival_time,
            s.travel_date,
            s.base_price,
            s.base_price AS price,
            s.available_seats,
            s.remarks,
            r.id AS route_id,
            r.origin,
            r.destination,
            r.distance_km,
            r.estimated_duration,
            r.estimated_duration AS duration,
            v.id AS vehicle_id,
            v.name AS vehicle_name,
            v.carrier,
            v.vehicle_number,
            v.type AS vehicle_type
        FROM schedules s
        JOIN routes r ON s.route_id = r.id
        JOIN vehicles v ON s.vehicle_id = v.id
        ORDER BY s.travel_date DESC, s.id DESC
        LIMIT 30;
    """).fetchall()

    # Vehicles list for the add-schedule dropdown
    vehicles_list = conn.execute("SELECT * FROM vehicles ORDER BY type, name").fetchall()

    # Users list
    users_list = conn.execute("""
        SELECT
            id,
            first_name,
            last_name,
            CONCAT(first_name, ' ', COALESCE(last_name, '')) AS name,
            email,
            role,
            phone,
            created_at
        FROM users
        ORDER BY created_at DESC;
    """).fetchall()

    conn.close()

    return render_template(
        "admin.html",
        stats={
            "bookings": total_bookings,
            "passengers": total_passengers,
            "vehicles": total_vehicles,
            "routes": total_routes,
            "schedules": total_schedules,
            "payments": total_payments,
            "revenue": float(total_revenue)
        },
        recent_bookings=recent_bookings,
        routes=schedules_list,
        vehicles=vehicles_list,
        users=users_list
    )


@app.route("/admin/add-route", methods=["POST"])
@admin_required
def admin_add_route():
    vehicle_id = request.form.get("vehicle_id")
    origin = request.form.get("origin", "").strip()
    destination = request.form.get("destination", "").strip()
    departure_time = request.form.get("departure_time", "").strip()
    arrival_time = request.form.get("arrival_time", "").strip()
    duration = request.form.get("duration", "").strip() or "4h 00m"
    distance_km = float(request.form.get("distance_km", 300.0) or 300.0)
    price = float(request.form.get("price", 500.0) or 500.0)
    available_seats = int(request.form.get("available_seats", 30) or 30)
    travel_date = request.form.get("travel_date", "").strip()
    remarks = request.form.get("remarks", "").strip() or None

    if not (vehicle_id and origin and destination and departure_time and arrival_time and travel_date):
        flash("Please fill in all required route and schedule fields.", "danger")
        return redirect(url_for("admin"))

    conn = get_db_connection()
    cursor = conn.cursor()

    try:
        # Step 1: Check if static route (origin -> destination) already exists to avoid duplicates
        existing_route = conn.execute(
            "SELECT id FROM routes WHERE LOWER(origin) = %s AND LOWER(destination) = %s LIMIT 1",
            (origin.lower(), destination.lower())
        ).fetchone()

        if existing_route:
            route_id = existing_route["id"]
        else:
            cursor.execute("""
                INSERT INTO routes (origin, destination, distance_km, estimated_duration)
                VALUES (%s, %s, %s, %s)
            """, (origin, destination, distance_km, duration))
            route_id = cursor.lastrowid

        # Step 2: Insert into schedules with vehicle_id, route_id, travel_date, etc.
        cursor.execute("""
            INSERT INTO schedules (vehicle_id, route_id, departure_time, arrival_time, travel_date, base_price, available_seats, remarks)
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
        """, (vehicle_id, route_id, departure_time, arrival_time, travel_date, price, available_seats, remarks))

        conn.commit()
        conn.close()

        flash(f"New schedule for {origin} ➔ {destination} on {travel_date} added successfully!", "success")
    except Exception as e:
        conn.rollback()
        conn.close()
        flash(f"Failed to add schedule: {str(e)}", "danger")

    return redirect(url_for("admin"))


@app.route("/admin/delete-route/<int:route_id>", methods=["POST"])
@admin_required
def admin_delete_route(route_id):
    conn = get_db_connection()
    cursor = conn.cursor()
    try:
        # In the admin table, route_id refers to the schedule ID
        cursor.execute("DELETE FROM schedules WHERE id = %s", (route_id,))
        conn.commit()
        flash("Travel schedule removed successfully.", "info")
    except Exception as e:
        conn.rollback()
        flash(f"Could not remove schedule: {str(e)}", "danger")
    finally:
        conn.close()

    return redirect(url_for("admin"))


if __name__ == "__main__":
    port = int(os.getenv("FLASK_PORT", 5000))
    debug = os.getenv("FLASK_DEBUG", "True").lower() in ("true", "1", "t")
    print(f"[*] TripMate Flask running on MySQL database (http://127.0.0.1:{port})")
    app.run(debug=debug, port=port)
