#!/usr/bin/env python3
import csv
import psycopg2
from psycopg2.extras import execute_batch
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
    conn.commit()

    cur.execute("SELECT COUNT(*) FROM users")
    user_count = cur.fetchone()[0]

    print(f"[+] Imported {user_count} users")
    return user_count

if __name__ == "__main__":
    csv_path = "/root/demo_sql_injection/45.32.120.75/dump/sql_45_32_120_75/users.csv"
    if len(sys.argv) > 1:
        csv_path = sys.argv[1]
    import_users(csv_path)
