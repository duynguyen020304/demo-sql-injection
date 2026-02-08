#!/bin/bash
# Launch API worker on remote machine
# Usage: ./launch_worker.sh --db-host 43.255.120.70 --db-password CHANGE_ME

DB_HOST="${DB_HOST:-localhost}"
DB_PORT="${DB_PORT:-5432}"
DB_NAME="${DB_NAME:-brute_force_db}"
DB_USER="${DB_USER:-bf_admin}"
DB_PASSWORD="${DB_PASSWORD:-CHANGE_ME_SECURE_PASSWORD}"
WORKER_ID="${WORKER_ID:-worker_$(hostname)_$$}"
CONCURRENT="${CONCURRENT:-50}"
BATCH_SIZE="${BATCH_SIZE:-5000}"

python3 /root/demo_sql_injection/api_bruteforce_worker.py \
    --db-host "$DB_HOST" \
    --db-port "$DB_PORT" \
    --db-name "$DB_NAME" \
    --db-user "$DB_USER" \
    --db-password "$DB_PASSWORD" \
    --worker-id "$WORKER_ID" \
    --concurrent "$CONCURRENT" \
    --batch-size "$BATCH_SIZE"
