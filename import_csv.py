#!/usr/bin/env python3
import csv
import psycopg2
from psycopg2.extras import execute_batch
from datetime import datetime
import sys

DB_CONFIG = {
    'host': 'localhost',
    'port': 5432,
    'database': 'brute_force_db',
    'user': 'bf_admin',
    'password': 'CHANGE_ME_SECURE_PASSWORD'
}

def import_users(csv_path):
    conn = psycopg2.connect(**DB_CONFIG)
    cur = conn.cursor()

    with open(csv_path, 'r') as f:
        reader = csv.DictReader(f)
        users = [
            (row['email'], row['password'], row['firstname'], row['lastname'], int(row['is_active']))
            for row in reader if row['email']
        ]

    execute_batch(
        cur,
        "INSERT INTO users (username, password_hashed, firstname, lastname, is_active) VALUES (%s, %s, %s, %s, %s) ON CONFLICT (username) DO NOTHING",
        users
    )

    print(f"[*] Imported {len(users)} users")

    # Generate password pool in chunks (09xxxxxxxx pattern)
    print("[*] Generating password pool (100M passwords)...")

    batch_size = 50000
    total = 100_000_000
    password_batch = []

    for i in range(total):
        password = f"09{i:08d}"
        password_batch.append((password,))

        if len(password_batch) >= batch_size:
            execute_batch(
                cur,
                "INSERT INTO password_pool (password) VALUES (%s) ON CONFLICT (password) DO NOTHING",
                password_batch,
                page_size=10000
            )
            conn.commit()
            print(f"  Generated {i+1:,}/{total:,} passwords ({(i+1)/total*100:.1f}%)")
            password_batch = []

    # Insert remaining
    if password_batch:
        execute_batch(
            cur,
            "INSERT INTO password_pool (password) VALUES (%s) ON CONFLICT (password) DO NOTHING",
            password_batch,
            page_size=10000
        )
        conn.commit()

    print(f"[+] Generated {total:,} passwords")

    # Verify counts
    cur.execute("SELECT COUNT(*) FROM users")
    user_count = cur.fetchone()[0]
    cur.execute("SELECT COUNT(*) FROM password_pool")
    pass_count = cur.fetchone()[0]

    print(f"[+] Final counts: {user_count} users, {pass_count:,} passwords")

if __name__ == "__main__":
    csv_path = "/root/demo_sql_injection/45.32.120.75/dump/sql_45_32_120_75/users.csv"
    if len(sys.argv) > 1:
        csv_path = sys.argv[1]
    import_users(csv_path)
