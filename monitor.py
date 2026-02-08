#!/usr/bin/env python3
import psycopg2
from datetime import datetime, timedelta

DB_CONFIG = {
    'host': 'localhost',
    'port': 5432,
    'database': 'brute_force_db',
    'user': 'bf_admin',
    'password': 'CHANGE_ME_SECURE_PASSWORD'
}

def print_dashboard():
    conn = psycopg2.connect(**DB_CONFIG)
    cur = conn.cursor()

    print("=" * 80)
    print(f" BRUTE FORCE ATTACK DASHBOARD - {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    print("=" * 80)

    # User stats
    cur.execute("SELECT COUNT(*), SUM(CASE WHEN cracked THEN 1 ELSE 0 END) FROM users")
    total, cracked = cur.fetchone()
    print(f"\n[Users] {cracked}/{total} cracked ({cracked/total*100:.1f}%)")

    # User work status (who's working on what)
    cur.execute("""
        SELECT u.username, u.is_working_on,
               EXTRACT(EPOCH FROM (NOW() - u.work_heartbeat)) as seconds_ago
        FROM users u
        WHERE u.is_working_on IS NOT NULL
        AND NOT u.cracked
        ORDER BY u.work_started DESC
        LIMIT 10
    """)
    print("\n[Users Currently Being Attacked]")
    for username, worker_id, seconds_ago in cur.fetchall():
        age = int(seconds_ago) if seconds_ago else 0
        print(f"  {username} <- {worker_id} (last heartbeat: {age}s ago)")

    # Password pool stats
    cur.execute("SELECT status, COUNT(*) FROM password_pool GROUP BY status")
    print("\n[Password Pool]")
    for status, count in cur.fetchall():
        print(f"  {status}: {count:,}")

    # Successful cracks
    cur.execute("""
        SELECT username, unhashed_password, method, discovered_at
        FROM successful_cracks
        ORDER BY discovered_at DESC
        LIMIT 10
    """)
    print("\n[Recent Cracks]")
    for username, password, method, discovered in cur.fetchall():
        print(f"  {username}:{password} ({method}) at {discovered}")

    # Worker status
    cur.execute("""
        SELECT worker_id, worker_type, last_heartbeat, current_user_id,
               EXTRACT(EPOCH FROM (NOW() - last_heartbeat)) as seconds_ago
        FROM worker_status
        ORDER BY last_heartbeat DESC
    """)
    print("\n[Workers]")
    for worker_id, wtype, last_heartbeat, current_user_id, seconds_ago in cur.fetchall():
        status = "✓ ACTIVE" if seconds_ago < 60 else f"✗ STALE ({int(seconds_ago)}s ago)"
        user_info = f" -> user {current_user_id}" if current_user_id else ""
        print(f"  {worker_id} ({wtype}){user_info}: {status}")

    # Abandoned work (stale assignments)
    cur.execute("""
        SELECT u.username, u.is_working_on,
               EXTRACT(EPOCH FROM (NOW() - u.work_heartbeat)) as seconds_ago
        FROM users u
        WHERE u.is_working_on IS NOT NULL
        AND u.work_heartbeat < NOW() - INTERVAL '5 minutes'
        AND NOT u.cracked
    """)
    abandoned = cur.fetchall()
    if abandoned:
        print("\n[Abandoned Work (timeout - available to reclaim)]")
        for username, worker_id, seconds_ago in abandoned:
            print(f"  {username} <- {worker_id} (stale {int(seconds_ago)}s)")

    # Performance metrics
    cur.execute("""
        SELECT method, COUNT(*),
               COUNT(*) / NULLIF(EXTRACT(EPOCH FROM (MAX(attempt_time) - MIN(attempt_time))), 0) as per_second
        FROM attempted_passwords
        WHERE attempt_time > NOW() - INTERVAL '5 minutes'
        GROUP BY method
    """)
    print("\n[Performance (last 5 min)]")
    for method, count, rate in cur.fetchall():
        print(f"  {method}: {count:,} attempts ({rate:.1f}/sec)")

    print("\n" + "=" * 80)

if __name__ == "__main__":
    print_dashboard()
