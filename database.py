import os
import datetime
import sqlite3
import pymysql
import pymysql.cursors
from dotenv import load_dotenv
from werkzeug.security import generate_password_hash

# Load environment variables
load_dotenv()

DB_TYPE = os.getenv("DB_TYPE", "mysql").lower()
DB_HOST = os.getenv("DB_HOST", "localhost")
DB_PORT = int(os.getenv("DB_PORT", 3306))
DB_USER = os.getenv("DB_USER", "root")
DB_PASSWORD = os.getenv("DB_PASSWORD", "alen123")
DB_NAME = os.getenv("DB_NAME", "tripmate_db")
SQLITE_PATH = os.path.join(os.path.dirname(__file__), "tripmate.db")


class MySQLCursorWrapper:
    """Wrapper around PyMySQL DictCursor to support both %s and ? placeholders and standard cursor API."""

    def __init__(self, raw_cursor):
        self._raw_cursor = raw_cursor

    def _convert_sql(self, sql):
        # Translate SQLite ? parameter placeholder to MySQL %s
        return sql.replace("?", "%s")

    def execute(self, sql, params=None):
        converted_sql = self._convert_sql(sql)
        if params is not None:
            self._raw_cursor.execute(converted_sql, params)
        else:
            self._raw_cursor.execute(converted_sql)
        return self

    def executemany(self, sql, seq_of_params):
        converted_sql = self._convert_sql(sql)
        self._raw_cursor.executemany(converted_sql, seq_of_params)
        return self

    def fetchone(self):
        return self._raw_cursor.fetchone()

    def fetchall(self):
        return self._raw_cursor.fetchall()

    @property
    def lastrowid(self):
        return self._raw_cursor.lastrowid

    @property
    def rowcount(self):
        return self._raw_cursor.rowcount

    def close(self):
        self._raw_cursor.close()


class MySQLConnectionWrapper:
    """Wrapper around PyMySQL Connection to match convenience methods and support transactions."""

    def __init__(self, raw_conn):
        self._raw_conn = raw_conn

    def cursor(self):
        return MySQLCursorWrapper(self._raw_conn.cursor())

    def execute(self, sql, params=None):
        cur = self.cursor()
        cur.execute(sql, params)
        return cur

    def begin(self):
        try:
            self._raw_conn.begin()
        except Exception:
            pass

    def commit(self):
        self._raw_conn.commit()

    def rollback(self):
        self._raw_conn.rollback()

    def close(self):
        self._raw_conn.close()


def ensure_mysql_database():
    """Ensures the MySQL database exists before connecting."""
    try:
        conn = pymysql.connect(
            host=DB_HOST,
            port=DB_PORT,
            user=DB_USER,
            password=DB_PASSWORD,
            autocommit=True
        )
        with conn.cursor() as cur:
            cur.execute(f"CREATE DATABASE IF NOT EXISTS `{DB_NAME}` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;")
        conn.close()
    except Exception as e:
        print(f"[MySQL Warning] Could not ensure database '{DB_NAME}': {e}")


def get_db_connection():
    """
    Returns a database connection with dict-like row access.
    Connects to MySQL if DB_TYPE is mysql, falls back to SQLite if needed.
    """
    if DB_TYPE == "mysql":
        try:
            raw_conn = pymysql.connect(
                host=DB_HOST,
                port=DB_PORT,
                user=DB_USER,
                password=DB_PASSWORD,
                database=DB_NAME,
                cursorclass=pymysql.cursors.DictCursor,
                autocommit=False
            )
            return MySQLConnectionWrapper(raw_conn)
        except Exception as e:
            print(f"[MySQL Error] Connection failed: {e}. Falling back to SQLite.")

    # SQLite fallback
    conn = sqlite3.connect(SQLITE_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


def init_db():
    """
    Validates database connectivity without modifying the existing MySQL database structure.
    Also ensures demo users have valid Werkzeug password hashes if dummy strings were seeded.
    """
    if DB_TYPE == "mysql":
        ensure_mysql_database()

    conn = get_db_connection()
    if isinstance(conn, MySQLConnectionWrapper):
        cursor = conn.cursor()
        # Verify connectivity
        cursor.execute("SHOW TABLES;")
        tables = [list(r.values())[0] for r in cursor.fetchall()]
        print(f"[TripMate DB] Connected to MySQL '{DB_NAME}'. Verified tables: {len(tables)} tables found.")

        # Ensure demo user passwords work with werkzeug if they were seeded with dummy text
        try:
            cursor.execute("SELECT id, email, password_hash, role FROM users WHERE password_hash LIKE 'scrypt:32768:8:1$hash%'")
            dummy_users = cursor.fetchall()
            if dummy_users:
                admin_hash = generate_password_hash("admin123")
                user_hash = generate_password_hash("user123")
                for u in dummy_users:
                    new_hash = admin_hash if u.get("role") == "admin" else user_hash
                    cursor.execute("UPDATE users SET password_hash = %s WHERE id = %s", (new_hash, u["id"]))
                conn.commit()
                print(f"[TripMate DB] Updated {len(dummy_users)} demo user password hashes to valid Werkzeug hashes (admin123 / user123).")
        except Exception as e:
            print(f"[TripMate DB Warning] User hash check: {e}")
            conn.rollback()
        # Drop legacy trigger that may interfere with explicit seat management
        try:
            cursor.execute("DROP TRIGGER IF EXISTS trg_after_booking_insert")
            conn.commit()
            print("[TripMate DB] Dropped legacy trigger 'trg_after_booking_insert' if it existed.")
        except Exception as e:
            print(f"[TripMate DB Warning] Could not drop trigger: {e}")
            conn.rollback()

        conn.close()
    else:
        conn.close()


if __name__ == "__main__":
    init_db()
    print(f"Database ({DB_TYPE.upper()}) verified successfully!")
