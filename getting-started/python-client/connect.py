"""
Connecting to MySQL from Python with the official driver, mysql-connector-python
(the MySQL equivalent of psycopg2 for PostgreSQL).

Shows: connection settings, server information, parameterized queries,
transactions (commit / rollback), error handling and a connection pool.
"""
import os

import mysql.connector
from mysql.connector import errorcode, pooling

# 1. Connection settings: where the server is and who we are
CONFIG = {
    "host": os.getenv("DB_HOST", "localhost"),   # address of the server
    "port": int(os.getenv("DB_PORT", "3306")),   # MySQL's default port
    "user": "root",
    "password": "Root123!",
    "database": "tutorial",                       # created by sql/01-create.sql
    "connection_timeout": 5,
    # The driver's default is autocommit=False (every statement opens a transaction).
    # With True, each statement is saved at once, and transactions are started explicitly.
    "autocommit": True,
}


def title(text):
    print(f"\n== {text} ==")


def main():
    # 2. Open a connection
    conn = mysql.connector.connect(**CONFIG)
    cur = conn.cursor(dictionary=True)            # rows come back as dicts: {"column": value}

    title("Server")
    cur.execute("SELECT VERSION() AS version, @@hostname AS host, @@port AS port, "
                "CURRENT_USER() AS user, @@character_set_server AS charset")
    for key, value in cur.fetchone().items():
        print(f"  {key:8} {value}")
    cur.execute("SHOW SESSION STATUS LIKE 'Ssl_cipher'")
    cipher = cur.fetchone()["Value"]
    print(f"  TLS      {cipher or 'not encrypted'}")

    # 3. Parameterized query: values are sent separately from the SQL,
    #    so a value can never be executed as SQL (protection against SQL injection)
    title("Parameterized query: cards of one board")
    cur.execute("""
        SELECT c.title, bc.name AS column_name, u.username AS assignee
        FROM cards c
        JOIN board_columns bc ON bc.id = c.column_id
        LEFT JOIN users u ON u.id = c.assignee_id
        WHERE bc.board_id = %s
        ORDER BY bc.sort_order, c.sort_order""", (1,))
    for row in cur.fetchall():
        print(f"  [{row['column_name']:11}] {row['title']:28} -> {row['assignee'] or '-'}")

    # 4. Transaction: several changes saved together, or not at all
    title("Transaction with rollback")
    cur.execute("SELECT COUNT(*) AS n FROM cards")
    before = cur.fetchone()["n"]
    conn.start_transaction()
    cur.execute("INSERT INTO cards (column_id, title, sort_order) VALUES (%s, %s, %s)", (1, "Temporary card", 99))
    cur.execute("SELECT COUNT(*) AS n FROM cards")
    during = cur.fetchone()["n"]
    conn.rollback()                               # cancel: the insert disappears
    cur.execute("SELECT COUNT(*) AS n FROM cards")
    after = cur.fetchone()["n"]
    print(f"  cards before={before}, inside the transaction={during}, after rollback={after}")

    # 5. Errors come back with a MySQL error code
    title("Error handling")
    try:
        cur.execute("INSERT INTO users (username) VALUES (%s)", ("ali",))   # duplicate username
    except mysql.connector.Error as err:
        name = "ER_DUP_ENTRY" if err.errno == errorcode.ER_DUP_ENTRY else str(err.errno)
        print(f"  error {err.errno} ({name}): {err.msg}")
        conn.rollback()

    cur.close()
    conn.close()

    # 6. Connection pool: connections are opened once and reused (what a backend does)
    title("Connection pool")
    pool = pooling.MySQLConnectionPool(pool_name="tutorial", pool_size=3, **CONFIG)
    for i in range(5):
        c = pool.get_connection()
        k = c.cursor()
        k.execute("SELECT CONNECTION_ID()")
        print(f"  request {i + 1} served by MySQL connection id {k.fetchone()[0]}")
        k.close()
        c.close()                                 # returns the connection to the pool
    print("\nDone.")


if __name__ == "__main__":
    main()
