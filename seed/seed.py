"""
Fills the Kanban database with realistic fake data (Faker), then measures performance.

  1. Seeding    users, boards, columns, cards and ledger rows, in batches, timing each table
  2. Checks     the 3 cluster nodes hold the same number of rows (replication)
  3. Queries    times the queries the app really runs, with their EXPLAIN plan
  4. Report     printed, and saved to /results/seed-report.md

Every fake user can log in with the password "password123".

Size is set with environment variables (defaults in parentheses):
  USERS (1000), BOARDS_PER_USER (3), CARDS_PER_BOARD (20), EVENTS_PER_CARD (3)

MODE=measure skips the seeding and only measures (to compare before/after an optimization).
REPORT sets the report file name (default seed-report.md).
"""
import json
import os
import random
import statistics
import time
from datetime import datetime, timedelta

import bcrypt
import mysql.connector
from faker import Faker

# ---------------------------------------------------------------- settings
HOST = os.getenv("DB_HOST", "router")
PORT = int(os.getenv("DB_PORT", "6446"))            # router read-write port = primary
USER = os.getenv("DB_USER", "kanban_app")
PASSWORD = os.getenv("DB_PASSWORD", "KanbanApp123!")
ROOT_PASSWORD = os.getenv("ROOT_PASSWORD", "Root123!")
NODES = os.getenv("NODES", "mysql1,mysql2,mysql3").split(",")

USERS = int(os.getenv("USERS", "1000"))
BOARDS_PER_USER = int(os.getenv("BOARDS_PER_USER", "3"))
CARDS_PER_BOARD = int(os.getenv("CARDS_PER_BOARD", "20"))
EVENTS_PER_CARD = int(os.getenv("EVENTS_PER_CARD", "3"))   # MOVE / ASSIGN / UPDATE rows after each CREATE
MODE = os.getenv("MODE", "seed")                     # seed | measure
REPORT = os.getenv("REPORT", "seed-report.md")
BATCH = 1000
COLUMNS = ["To Do", "In Progress", "Done"]

fake = Faker("fr_FR")
Faker.seed(42)                                       # same data every run
random.seed(42)

report = []                                          # lines of the markdown report


def out(line=""):
    print(line, flush=True)
    report.append(line)


def connect(host=HOST, port=PORT, user=USER, password=PASSWORD):
    return mysql.connector.connect(host=host, port=port, user=user, password=password,
                                   database="kanban", autocommit=False)


def insert_batches(cur, conn, sql, rows):
    """Inserts rows in batches of BATCH (one multi-row INSERT per batch). Returns seconds."""
    start = time.perf_counter()
    for i in range(0, len(rows), BATCH):
        cur.executemany(sql, rows[i:i + BATCH])
        conn.commit()
    return time.perf_counter() - start


def ids_after(cur, table, first_id):
    cur.execute(f"SELECT id FROM {table} WHERE id > %s ORDER BY id", (first_id,))
    return [r[0] for r in cur.fetchall()]


def max_id(cur, table):
    cur.execute(f"SELECT COALESCE(MAX(id), 0) FROM {table}")
    return cur.fetchone()[0]


def as_json(**fields):
    """Details column, same format as the backend: {"title":"...","from":"...","to":"..."}"""
    return json.dumps(fields, ensure_ascii=False, separators=(",", ":"))


def timing_row(name, rows, seconds):
    rate = rows / seconds if seconds else 0
    out(f"| {name} | {rows:,} | {seconds:.1f} s | {rate:,.0f} lignes/s |")


# ---------------------------------------------------------------- 1. seeding
def seed():
    conn = connect()
    cur = conn.cursor()
    start_all = time.perf_counter()

    out("## 1. Remplissage")
    out()
    out(f"Objectif : {USERS:,} utilisateurs, {BOARDS_PER_USER} tableaux chacun, {CARDS_PER_BOARD} cartes par tableau, "
        f"{EVENTS_PER_CARD} événements d'historique en plus par carte. Lots de {BATCH} lignes, via MySQL Router.")
    out()
    out("| Table | Lignes | Temps | Vitesse |")
    out("|---|---|---|---|")

    # Users: one real BCrypt hash shared by all, so every fake user can log in with "password123"
    pw_hash = bcrypt.hashpw(b"password123", bcrypt.gensalt(10)).decode()
    names = set()
    while len(names) < USERS:
        names.add(f"{fake.user_name()}{random.randint(1, 999)}"[:50])
    names = sorted(names)
    first = max_id(cur, "users")
    t = insert_batches(cur, conn, "INSERT INTO users (username, password_hash) VALUES (%s, %s)",
                       [(n, pw_hash) for n in names])
    timing_row("users", USERS, t)
    user_ids = ids_after(cur, "users", first)
    username_of = dict(zip(user_ids, names))

    # Boards
    first = max_id(cur, "boards")
    board_rows = [(fake.catch_phrase()[:100], uid) for uid in user_ids for _ in range(BOARDS_PER_USER)]
    t = insert_batches(cur, conn, "INSERT INTO boards (name, owner_id) VALUES (%s, %s)", board_rows)
    timing_row("boards", len(board_rows), t)
    board_ids = ids_after(cur, "boards", first)
    owner_of = {bid: row[1] for bid, row in zip(board_ids, board_rows)}

    # Columns: To Do / In Progress / Done for every board
    first = max_id(cur, "board_columns")
    column_rows = [(bid, name, i + 1) for bid in board_ids for i, name in enumerate(COLUMNS)]
    t = insert_batches(cur, conn, "INSERT INTO board_columns (board_id, name, sort_order) VALUES (%s, %s, %s)",
                       column_rows)
    timing_row("board_columns", len(column_rows), t)
    column_ids = ids_after(cur, "board_columns", first)
    columns_of = {}                                  # board id -> [(column id, name)]
    for cid, (bid, name, _) in zip(column_ids, column_rows):
        columns_of.setdefault(bid, []).append((cid, name))

    # Cards
    first = max_id(cur, "cards")
    card_rows, card_meta = [], []
    for bid in board_ids:
        positions = {cid: 0 for cid, _ in columns_of[bid]}
        for _ in range(CARDS_PER_BOARD):
            cid, cname = random.choice(columns_of[bid])
            positions[cid] += 1
            assignee = random.choice(user_ids) if random.random() < 0.7 else None
            title = fake.sentence(nb_words=random.randint(3, 7)).rstrip(".")[:200]
            card_rows.append((cid, title, fake.paragraph(nb_sentences=2)[:2000], positions[cid], assignee))
            card_meta.append((bid, cname, title, assignee))
    t = insert_batches(cur, conn, "INSERT INTO cards (column_id, title, description, sort_order, assignee_id) "
                                  "VALUES (%s, %s, %s, %s, %s)", card_rows)
    timing_row("cards", len(card_rows), t)
    card_ids = ids_after(cur, "cards", first)

    # Ledger: CREATE + a few MOVE / ASSIGN / UPDATE per card, in time order.
    # Each row goes through the trigger that computes its SHA-256 hash and chains it.
    events = []
    base = datetime.now() - timedelta(days=180)
    for card_id, (bid, cname, title, assignee) in zip(card_ids, card_meta):
        actor = username_of[owner_of[bid]]
        when = base + timedelta(minutes=random.randint(0, 180 * 24 * 60))
        events.append((when, card_id, bid, "CREATE", actor, as_json(title=title, column="To Do")))
        for _ in range(EVENTS_PER_CARD):
            when += timedelta(minutes=random.randint(5, 3000))
            kind = random.choice(["MOVE", "ASSIGN", "UPDATE"])
            if kind == "MOVE":
                details = as_json(title=title, **{"from": "To Do", "to": cname})
            elif kind == "ASSIGN":
                details = as_json(title=title, to=username_of.get(assignee))
            else:
                details = as_json(title=title, descriptionChanged=True)
            events.append((when, card_id, bid, kind, actor, details))
    events.sort(key=lambda e: e[0])
    ledger_rows = [(c, b, a, who, d, w) for (w, c, b, a, who, d) in events]
    t = insert_batches(cur, conn, "INSERT INTO card_ledger (card_id, board_id, action, actor, details, created_at) "
                                  "VALUES (%s, %s, %s, %s, %s, %s)", ledger_rows)
    timing_row("card_ledger (hachée par le trigger)", len(ledger_rows), t)

    total = time.perf_counter() - start_all
    out()
    out(f"Durée totale du remplissage : **{total:.1f} s**")
    out()
    cur.close()
    conn.close()


# ---------------------------------------------------------------- 2. replication check
def check_nodes():
    out("## 2. Mêmes données sur les 3 nœuds ?")
    out()
    out("| Nœud | users | boards | cards | card_ledger | taille (Mo) |")
    out("|---|---|---|---|---|---|")
    time.sleep(3)                                    # let the secondaries apply the last batches
    for node in NODES:
        conn = connect(host=node, port=3306, user="root", password=ROOT_PASSWORD)
        cur = conn.cursor()
        counts = []
        for table in ["users", "boards", "cards", "card_ledger"]:
            cur.execute(f"SELECT COUNT(*) FROM {table}")
            counts.append(cur.fetchone()[0])
        cur.execute("SELECT ROUND(SUM(data_length + index_length) / 1024 / 1024, 1) "
                    "FROM information_schema.tables WHERE table_schema = 'kanban'")
        size = cur.fetchone()[0]
        out(f"| {node} | " + " | ".join(f"{c:,}" for c in counts) + f" | {size} |")
        conn.close()
    out()


# ---------------------------------------------------------------- 3. query timings
def time_query(cur, sql, params, runs=30):
    times = []
    for _ in range(runs):
        start = time.perf_counter()
        cur.execute(sql, params)
        cur.fetchall()
        times.append((time.perf_counter() - start) * 1000)
    return statistics.median(times)


def explain(cur, sql, params):
    cur.execute("EXPLAIN " + sql, params)
    cols = [d[0] for d in cur.description]
    plans = [dict(zip(cols, r)) for r in cur.fetchall()]
    return "; ".join(f"{p['table']}: {p['type']}, key={p['key'] or 'none'}, rows≈{p['rows']}" for p in plans)


def measure_queries():
    conn = connect()
    cur = conn.cursor()
    cur.execute("SELECT id, owner_id FROM boards ORDER BY RAND() LIMIT 1")
    board_id, owner_id = cur.fetchone()
    cur.execute("SELECT username FROM users WHERE id = %s", (owner_id,))
    username = cur.fetchone()[0]
    cur.execute("SELECT card_id FROM card_ledger ORDER BY RAND() LIMIT 1")
    card_id = cur.fetchone()[0]
    cur.execute("SELECT id FROM board_columns WHERE board_id = %s ORDER BY sort_order LIMIT 1", (board_id,))
    column_id = cur.fetchone()[0]

    queries = [
        ("Connexion : utilisateur par nom", "SELECT * FROM users WHERE username = %s", (username,)),
        ("Mes tableaux", "SELECT * FROM boards WHERE owner_id = %s", (owner_id,)),
        ("Colonnes d'un tableau", "SELECT * FROM board_columns WHERE board_id = %s ORDER BY sort_order", (board_id,)),
        ("Cartes d'un tableau (jointure 2 tables)",
         "SELECT c.* FROM cards c JOIN board_columns bc ON bc.id = c.column_id "
         "WHERE bc.board_id = %s ORDER BY c.sort_order", (board_id,)),
        ("Cartes d'une colonne", "SELECT * FROM cards WHERE column_id = %s ORDER BY sort_order", (column_id,)),
        ("Historique d'une carte", "SELECT * FROM card_ledger WHERE card_id = %s ORDER BY id", (card_id,)),
        ("Historique d'un tableau", "SELECT * FROM card_ledger WHERE board_id = %s ORDER BY id DESC", (board_id,)),
        ("Charge par utilisateur (jointure 3 tables)",
         "SELECT u.username, COUNT(c.id) AS cards FROM users u "
         "JOIN cards c ON c.assignee_id = u.id JOIN board_columns bc ON bc.id = c.column_id "
         "WHERE bc.name = 'In Progress' GROUP BY u.id ORDER BY cards DESC LIMIT 10", ()),
        ("Actions par type (tout l'historique)",
         "SELECT action, COUNT(*) FROM card_ledger GROUP BY action", ()),
    ]

    out("## 3. Temps des requêtes (médiane sur 30 exécutions)")
    out()
    out("| Requête | Temps | Plan (EXPLAIN) |")
    out("|---|---|---|")
    for name, sql, params in queries:
        ms = time_query(cur, sql, params)
        out(f"| {name} | {ms:.2f} ms | {explain(cur, sql, params)} |")

    start = time.perf_counter()
    cur.execute("CALL verify_card_ledger(TRUE, @v, @bad)")   # full check
    cur.execute("SELECT @v, @bad")
    verified, bad = cur.fetchone()
    seconds = time.perf_counter() - start
    out(f"| Vérification complète de l'historique (procédure stockée) | {seconds * 1000:.0f} ms | "
        f"{verified:,} lignes vérifiées, première falsifiée : {bad or 'aucune'} |")
    out()
    conn.close()


if __name__ == "__main__":
    title = "Rapport de remplissage et de performances" if MODE == "seed" else "Rapport de performances"
    out(f"# {title} ({datetime.now():%Y-%m-%d %H:%M})")
    out()
    if MODE == "seed":
        seed()
    check_nodes()
    measure_queries()
    os.makedirs("/results", exist_ok=True)
    with open(f"/results/{REPORT}", "w", encoding="utf-8") as f:
        f.write("\n".join(report) + "\n")
    print(f"Report saved to seed/results/{REPORT}")
