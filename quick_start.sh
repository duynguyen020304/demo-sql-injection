#!/bin/bash
# Quick start script for brute force attacks
set -e

DB_PASSWORD="${DB_PASSWORD:-CHANGE_ME_SECURE_PASSWORD}"

echo "=========================================="
echo "  Distributed Brute Force Quick Start"
echo "=========================================="
echo ""

# Check if PostgreSQL is running
if ! docker ps | grep -q brute_force_coord; then
    echo "[*] Starting PostgreSQL..."
    docker compose up -d
    sleep 10
fi

# Check if users are imported
USER_COUNT=$(docker exec brute_force_coord psql -U bf_admin -d brute_force_db -t -c "SELECT COUNT(*) FROM users;" 2>/dev/null | xargs || echo "0")
if [ "$USER_COUNT" -lt 30 ]; then
    echo "[*] Importing users..."
    python3 import_users_only.py
fi

echo "[+] System ready!"
echo ""
echo "Choose attack method:"
echo "  1) John the Ripper (CPU-only, single user)"
echo "  2) API Worker (HTTP requests, continuous)"
echo "  3) Monitor Dashboard"
echo "  4) Test Setup"
echo ""
read -p "Enter choice [1-4]: " choice

case $choice in
    1)
        echo "[*] Starting John the Ripper..."
        ./run_john.sh
        ;;
    2)
        read -p "Concurrent requests [50]: " concurrent
        concurrent=${concurrent:-50}
        read -p "Batch size [10000]: " batch_size
        batch_size=${batch_size:-10000}

        echo "[*] Starting API Worker..."
        python3 api_bruteforce_worker_optimized.py \
            --db-host localhost \
            --db-password "$DB_PASSWORD" \
            --concurrent "$concurrent" \
            --batch-size "$batch_size"
        ;;
    3)
        echo "[*] Starting dashboard (Ctrl+C to exit)..."
        watch -n 5 python3 monitor.py
        ;;
    4)
        python3 test_setup.py
        ;;
    *)
        echo "Invalid choice"
        exit 1
        ;;
esac
