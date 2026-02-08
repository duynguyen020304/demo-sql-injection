#!/usr/bin/env python3
"""
Quick test script to verify database and API connectivity
"""
import psycopg2
import requests

DB_CONFIG = {
    'host': 'localhost',
    'port': 5432,
    'database': 'brute_force_db',
    'user': 'bf_admin',
    'password': 'CHANGE_ME_SECURE_PASSWORD'
}

def test_database():
    print("[*] Testing database connection...")
    conn = psycopg2.connect(**DB_CONFIG)
    cur = conn.cursor()

    # Test claim function
    print("[*] Testing claim_user_for_work function...")
    cur.execute("SELECT * FROM claim_user_for_work('test_worker', 'api')")
    result = cur.fetchone()
    if result:
        user_id, username, password_hash = result
        print(f"[+] Claimed user: {username} (ID: {user_id})")
        print(f"    Hash: {password_hash[:20]}...")

    # Check users table
    cur.execute("SELECT COUNT(*) FROM users WHERE NOT cracked")
    uncracked = cur.fetchone()[0]
    print(f"[+] {uncracked} users remaining to crack")

    conn.commit()
    conn.close()
    print("[+] Database test passed\n")

def test_api():
    print("[*] Testing API connectivity...")

    url = "http://45.32.120.75/index.php"
    data = {
        'email_signin': 'user51@sgu.com',
        'password_signin': '0900000000',
        'login': ''
    }

    try:
        response = requests.post(url, data=data, timeout=10)
        print(f"[+] API Response: {response.status_code}")

        if 'Invalid' in response.text or 'incorrect' in response.text.lower():
            print("[+] Login endpoint responding correctly (invalid credentials)")
        else:
            print(f"[!] Response text preview: {response.text[:200]}")

        print("[+] API test passed\n")
    except Exception as e:
        print(f"[!] API test failed: {e}\n")

if __name__ == "__main__":
    test_database()
    test_api()
    print("[*] Setup verification complete!")
