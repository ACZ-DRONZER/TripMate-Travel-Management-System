import unittest
import time
from app import app
from database import get_db_connection

class TestTripMate(unittest.TestCase):
    def setUp(self):
        self.app = app
        self.app.config['TESTING'] = True
        self.client = self.app.test_client()

    def test_01_home_page(self):
        res = self.client.get('/')
        self.assertEqual(res.status_code, 200)
        self.assertIn(b'TripMate', res.data)
        self.assertIn(b'Search', res.data)
        self.assertIn(b'Featured Travel Routes', res.data)
        print('PASSED: Home Page')

    def test_02_search_page(self):
        res = self.client.get('/search?from=Delhi&to=Mumbai&transport=flight')
        self.assertEqual(res.status_code, 200)
        self.assertIn(b'Delhi', res.data)
        self.assertIn(b'Mumbai', res.data)
        print('PASSED: Search Filtering')

    def test_03_auth_and_booking_flow(self):
        # 1. Register new user with first_name and last_name
        test_email = f"traveler_{int(time.time() * 1000)}@test.com"
        res = self.client.post('/register', data={
            'first_name': 'Test',
            'last_name': 'Traveler',
            'email': test_email,
            'password': 'password123',
            'phone': '+91 99999 88888'
        }, follow_redirects=True)
        self.assertEqual(res.status_code, 200)
        print('PASSED: User Registration & Auto-login')

        # 2. Query available schedule (available_seats in schedules table)
        conn = get_db_connection()
        schedule = conn.execute('SELECT * FROM schedules WHERE available_seats >= 2 LIMIT 1').fetchone()
        self.assertIsNotNone(schedule, "Must have an active schedule with available seats")
        schedule_id = schedule['id']
        initial_seats = schedule['available_seats']
        conn.close()

        # 3. Book the schedule
        res = self.client.post(f'/book/{schedule_id}', data={
            'passengers_count': '2',
            'passenger_names': 'Test Traveler, Alice Traveler',
            'payment_method': 'UPI / Google Pay / PhonePe'
        }, follow_redirects=True)
        self.assertEqual(res.status_code, 200)
        self.assertIn(b'Booking Confirmed', res.data)
        print('PASSED: Schedule Booking & Payment Creation')

        # 4. Verify schedule available_seats decrement in database
        conn = get_db_connection()
        updated_schedule = conn.execute('SELECT * FROM schedules WHERE id = %s', (schedule_id,)).fetchone()
        self.assertEqual(updated_schedule['available_seats'], initial_seats - 2)
        print('PASSED: Schedule available_seats decrement')

        # 5. Check My Bookings page
        res = self.client.get('/bookings')
        self.assertEqual(res.status_code, 200)
        self.assertIn(b'Test Traveler', res.data)
        print('PASSED: My Bookings Retrieval')

        # 6. Fetch booking to cancel
        booking = conn.execute(
            'SELECT * FROM bookings WHERE user_id = (SELECT id FROM users WHERE email = %s) ORDER BY id DESC LIMIT 1',
            (test_email,)
        ).fetchone()
        self.assertIsNotNone(booking)
        booking_id = booking['id']
        booking_ref = booking['booking_ref']
        conn.close()

        # 7. View E-Ticket
        res = self.client.get(f'/ticket/{booking_ref}')
        self.assertEqual(res.status_code, 200)
        self.assertIn(b'TripMate E-Ticket', res.data)
        print('PASSED: E-Ticket View')

        # 8. Cancel booking
        res = self.client.post(f'/cancel-booking/{booking_id}', follow_redirects=True)
        self.assertEqual(res.status_code, 200)
        self.assertIn(b'cancelled successfully', res.data)

        # 9. Verify seat restoration in schedules
        conn = get_db_connection()
        restored_schedule = conn.execute('SELECT * FROM schedules WHERE id = %s', (schedule_id,)).fetchone()
        self.assertEqual(restored_schedule['available_seats'], initial_seats)
        conn.close()
        print('PASSED: Booking Cancellation & Seat Restoration')

    def test_04_admin_dashboard(self):
        # 1. Login as Admin
        self.client.get('/logout')
        res = self.client.post('/login', data={
            'email': 'admin@tripmate.com',
            'password': 'admin123'
        }, follow_redirects=True)
        self.assertEqual(res.status_code, 200)

        # 2. Access Admin Dashboard
        res = self.client.get('/admin')
        self.assertEqual(res.status_code, 200)
        self.assertIn(b'Admin Dashboard', res.data)
        self.assertIn(b'Gross Revenue', res.data)
        print('PASSED: Admin Dashboard & Aggregate Statistics')

        # 3. Add Route / Schedule as Admin
        res = self.client.post('/admin/add-route', data={
            'vehicle_id': 1,
            'origin': 'Chandigarh',
            'destination': 'Shimla',
            'distance_km': 115.0,
            'departure_time': '07:00 AM',
            'arrival_time': '11:00 AM',
            'duration': '4h 00m',
            'price': 499.0,
            'available_seats': 30,
            'travel_date': '2026-09-20',
            'remarks': 'Scenic mountain road'
        }, follow_redirects=True)
        self.assertEqual(res.status_code, 200)
        self.assertIn(b'added successfully', res.data)
        print('PASSED: Admin Route & Schedule Addition')

if __name__ == '__main__':
    unittest.main(verbosity=2)
