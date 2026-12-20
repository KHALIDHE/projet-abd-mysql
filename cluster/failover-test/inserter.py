"""
Failover test: an independent client that INSERTs one row every 0.2 s through MySQL Router
and counts what is lost while nodes go down and come back.

Each row stores the node that accepted it, so the switch to a new PRIMARY is visible.
Stop with Ctrl+C to print the summary.
"""
import os
import time
from datetime import datetime

import mysql.connector

HOST = os.getenv("DB_HOST", "router")
PORT = int(os.getenv("DB_PORT", "6446"))          # 6446 = read-write port = current primary
USER = os.getenv("DB_USER", "root")
PASSWORD = os.getenv("DB_PASSWORD", "Root123!")
INTERVAL = float(os.getenv("INTERVAL", "0.2"))


def log(message):
    print(f"{datetime.now():%H:%M:%S.%f}"[:-3] + "  " + message, flush=True)


def connect():
    conn = mysql.connector.connect(host=HOST, port=PORT, user=USER, password=PASSWORD,
                                   database="kanban", connection_timeout=3, autocommit=True)
    cur = conn.cursor()
    cur.execute("""
        CREATE TABLE IF NOT EXISTS failover_test (
          id      BIGINT      NOT NULL AUTO_INCREMENT PRIMARY KEY,
          seq     BIGINT      NOT NULL,
          node    VARCHAR(20) NOT NULL,
          sent_at DATETIME(6) NOT NULL
        )""")
    return conn


def main():
    sent = ok = lost = 0
    current_node = None
    outage_start = None
    outages = []
    conn = None

    log(f"Sending one INSERT every {INTERVAL}s to {HOST}:{PORT} (Ctrl+C to stop)")
    try:
        while True:
            sent += 1
            try:
                if conn is None or not conn.is_connected():
                    conn = connect()
                cur = conn.cursor()
                cur.execute("INSERT INTO failover_test (seq, node, sent_at) VALUES (%s, @@hostname, NOW(6))", (sent,))
                cur.execute("SELECT @@hostname")
                node = cur.fetchone()[0]
                ok += 1
                if outage_start is not None:
                    duration = time.time() - outage_start
                    outages.append(duration)
                    log(f"BACK after {duration:.1f}s, now writing to {node}")
                    outage_start = None
                if node != current_node:
                    log(f"PRIMARY is {node}")
                    current_node = node
                if sent % 25 == 0:
                    log(f"sent={sent} ok={ok} lost={lost}")
            except mysql.connector.Error as e:
                lost += 1
                conn = None
                if outage_start is None:
                    outage_start = time.time()
                    log(f"WRITE FAILED (seq {sent}): {e.msg if hasattr(e, 'msg') else e}")
            time.sleep(INTERVAL)
    except KeyboardInterrupt:
        pass

    print()
    log("===== SUMMARY =====")
    log(f"INSERTs sent      : {sent}")
    log(f"accepted          : {ok}")
    log(f"lost (failed)     : {lost}")
    for i, d in enumerate(outages, 1):
        log(f"outage {i}          : {d:.1f}s without writes")


if __name__ == "__main__":
    main()
