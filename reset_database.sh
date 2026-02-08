#!/bin/bash

# SQL Injection Demo - Database Reset Script
# Clears all brute force progress while preserving user accounts

set -e

DB_CONTAINER="brute_force_coord"
DB_USER="bf_admin"
DB_NAME="brute_force_db"

echo "=== Database Reset Script ==="
echo "Container: $DB_CONTAINER"
echo "Database: $DB_NAME"
echo ""

# Check if container is running
if ! docker ps | grep -q "$DB_CONTAINER"; then
    echo "ERROR: Database container not running!"
    echo "Start it with: docker compose up -d"
    exit 1
fi

echo "Clearing all progress..."
docker exec "$DB_CONTAINER" psql -U "$DB_USER" -d "$DB_NAME" -c "
-- Reset user cracked status and work claims
UPDATE users
SET cracked = false,
    unhashed_password = NULL,
    crack_method = NULL,
    cracked_at = NULL,
    is_working_on = NULL,
    work_started = NULL,
    work_heartbeat = NULL;

-- Clear all progress tables
TRUNCATE TABLE attempted_passwords;
TRUNCATE TABLE work_ranges;
TRUNCATE TABLE successful_cracks;
TRUNCATE TABLE worker_status;
"

echo ""
echo "Summary:"
docker exec "$DB_CONTAINER" psql -U "$DB_USER" -d "$DB_NAME" -t -c "
SELECT
    '  Total users: ' || COUNT(*) as stat FROM users
UNION ALL
SELECT '  Cracked: ' || COUNT(*) FROM users WHERE cracked
UNION ALL
SELECT '  Attempted passwords: ' || COUNT(*) FROM attempted_passwords
UNION ALL
SELECT '  Active workers: ' || COUNT(*) FROM worker_status;
"

echo ""
echo "✓ Database reset complete"
