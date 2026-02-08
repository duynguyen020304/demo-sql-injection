#!/usr/bin/env python3
import psycopg2
import sys

DB_CONFIG = {
    'host': 'localhost',
    'port': 5432,
    'database': 'brute_force_db',
    'user': 'bf_admin',
    'password': 'CHANGE_ME_SECURE_PASSWORD'
}

def import_results(cracked_file, worker_id, user_id):
    conn = psycopg2.connect(**DB_CONFIG)
    cur = conn.cursor()

    with open(cracked_file, 'r') as f:
        for line in f:
            if ':' not in line:
                continue
            # Format: hash:password
            password_hash, password = line.strip().split(':', 1)
            # Record the successful crack
            cur.execute("SELECT record_attempt(%s, %s, %s, 'hashcat', true, NULL, NULL)",
                       (int(user_id), password, worker_id))
            conn.commit()
            print(f"[*] Imported crack for user {user_id}: {password}")

if __name__ == "__main__":
    if len(sys.argv) < 4:
        print("Usage: import_hashcat_results.py <cracked_file> <worker_id> <user_id>")
        sys.exit(1)
    import_results(sys.argv[1], sys.argv[2], sys.argv[3])
