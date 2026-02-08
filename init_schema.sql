-- Users from CSV (30 accounts)
CREATE TABLE users (
    id SERIAL PRIMARY KEY,
    username VARCHAR(255) UNIQUE NOT NULL,
    password_hashed TEXT NOT NULL,
    firstname VARCHAR(100),
    lastname VARCHAR(100),
    is_active INTEGER DEFAULT 1,
    cracked BOOLEAN DEFAULT FALSE,
    unhashed_password VARCHAR(20),
    cracked_at TIMESTAMP,
    crack_method VARCHAR(50),
    is_working_on VARCHAR(100),
    work_started TIMESTAMP,
    work_heartbeat TIMESTAMP
);

-- Password pool (100M combinations - generated in chunks)
CREATE TABLE password_pool (
    id SERIAL PRIMARY KEY,
    password VARCHAR(10) UNIQUE NOT NULL,
    status VARCHAR(20) DEFAULT 'pending',
    created_at TIMESTAMP DEFAULT NOW()
);

-- Track all attempts with deduplication per user
CREATE TABLE attempted_passwords (
    id SERIAL PRIMARY KEY,
    user_id INTEGER REFERENCES users(id),
    password VARCHAR(10) NOT NULL,
    attempt_time TIMESTAMP DEFAULT NOW(),
    worker_id VARCHAR(100),
    method VARCHAR(50),
    success BOOLEAN DEFAULT FALSE,
    http_status INTEGER,
    response_text TEXT,
    UNIQUE(user_id, password)
);

-- Successful cracks
CREATE TABLE successful_cracks (
    id SERIAL PRIMARY KEY,
    user_id INTEGER REFERENCES users(id),
    username VARCHAR(255),
    unhashed_password VARCHAR(10),
    discovered_at TIMESTAMP DEFAULT NOW(),
    method VARCHAR(50),
    worker_id VARCHAR(100)
);

-- Worker heartbeat for distributed coordination
CREATE TABLE worker_status (
    worker_id VARCHAR(100) PRIMARY KEY,
    last_heartbeat TIMESTAMP DEFAULT NOW(),
    worker_type VARCHAR(50),
    ip_address VARCHAR(45),
    active_threads INTEGER DEFAULT 0,
    passwords_per_second NUMERIC(10,2),
    total_attempts INTEGER DEFAULT 0,
    current_user_id INTEGER
);

-- Track password ranges being processed (for resumable work)
CREATE TABLE work_ranges (
    id SERIAL PRIMARY KEY,
    user_id INTEGER REFERENCES users(id),
    worker_id VARCHAR(100),
    start_password VARCHAR(10),
    end_password VARCHAR(10),
    status VARCHAR(20) DEFAULT 'in_progress',
    started_at TIMESTAMP DEFAULT NOW(),
    completed_at TIMESTAMP,
    total_passwords INTEGER DEFAULT 0,
    attempted_passwords INTEGER DEFAULT 0
);

-- Indexes for performance
CREATE INDEX idx_password_pool_status ON password_pool(status);
CREATE INDEX idx_attempted_user_pass ON attempted_passwords(user_id, password);
CREATE INDEX idx_successful_cracks_username ON successful_cracks(username);
CREATE INDEX idx_worker_heartbeat ON worker_status(last_heartbeat);
CREATE INDEX idx_users_working_on ON users(is_working_on) WHERE is_working_on IS NOT NULL;
CREATE INDEX idx_work_ranges_user ON work_ranges(user_id, status);

-- Function to claim a user for work (with heartbeat and timeout)
CREATE OR REPLACE FUNCTION claim_user_for_work(
    p_worker_id VARCHAR(100),
    p_worker_type VARCHAR(50)
)
RETURNS TABLE(user_id INTEGER, username VARCHAR(255), password_hashed TEXT) AS $$
DECLARE
    v_user_id INTEGER;
    v_username VARCHAR(255);
    v_password_hashed TEXT;
    v_timeout INTERVAL = INTERVAL '5 minutes';
BEGIN
    -- First, timeout stale work assignments
    UPDATE users
    SET is_working_on = NULL, work_started = NULL, work_heartbeat = NULL
    WHERE is_working_on IS NOT NULL
    AND work_heartbeat < NOW() - v_timeout;

    -- Then, claim an available user
    UPDATE users
    SET is_working_on = p_worker_id,
        work_started = NOW(),
        work_heartbeat = NOW()
    WHERE id = (
        SELECT id FROM users
        WHERE NOT cracked
        AND (is_working_on IS NULL OR is_working_on = p_worker_id)
        ORDER BY
            CASE WHEN is_working_on = p_worker_id THEN 0 ELSE 1 END,
            work_started NULLS LAST,
            id ASC
        LIMIT 1
        FOR UPDATE SKIP LOCKED
    )
    RETURNING users.id, users.username, users.password_hashed
    INTO v_user_id, v_username, v_password_hashed;

    -- Update worker status
    INSERT INTO worker_status (worker_id, worker_type, ip_address, current_user_id, last_heartbeat)
    VALUES (p_worker_id, p_worker_type, NULL, v_user_id, NOW())
    ON CONFLICT (worker_id) DO UPDATE SET
        last_heartbeat = NOW(),
        current_user_id = v_user_id;

    RETURN QUERY SELECT v_user_id, v_username, v_password_hashed;
END;
$$ LANGUAGE plpgsql;

-- Function to release a user from work (when done or switching)
CREATE OR REPLACE FUNCTION release_user_work(
    p_user_id INTEGER,
    p_worker_id VARCHAR(100)
)
RETURNS VOID AS $$
BEGIN
    UPDATE users
    SET is_working_on = NULL,
        work_started = NULL,
        work_heartbeat = NULL
    WHERE id = p_user_id
    AND is_working_on = p_worker_id;
END;
$$ LANGUAGE plpgsql;

-- Function to update work heartbeat (keep claim alive)
CREATE OR REPLACE FUNCTION update_work_heartbeat(
    p_user_id INTEGER,
    p_worker_id VARCHAR(100)
)
RETURNS VOID AS $$
BEGIN
    UPDATE users
    SET work_heartbeat = NOW()
    WHERE id = p_user_id
    AND is_working_on = p_worker_id;

    UPDATE worker_status
    SET last_heartbeat = NOW()
    WHERE worker_id = p_worker_id;
END;
$$ LANGUAGE plpgsql;

-- Function to get next batch of unattempted passwords for a specific user
CREATE OR REPLACE FUNCTION get_next_password_batch(
    p_user_id INTEGER,
    batch_size INTEGER DEFAULT 1000
)
RETURNS TABLE(password VARCHAR(10)) AS $$
BEGIN
    RETURN QUERY
    SELECT p.password
    FROM password_pool p
    WHERE p.status = 'pending'
    AND NOT EXISTS (
        SELECT 1 FROM attempted_passwords a
        WHERE a.user_id = p_user_id AND a.password = p.password
    )
    ORDER BY p.id
    LIMIT batch_size
    FOR UPDATE SKIP LOCKED;

    -- Mark as attempted
    UPDATE password_pool
    SET status = 'attempted'
    WHERE id IN (
        SELECT id FROM password_pool
        WHERE status = 'pending'
        AND NOT EXISTS (
            SELECT 1 FROM attempted_passwords a
            WHERE a.user_id = p_user_id AND a.password = password_pool.password
        )
        ORDER BY id
        LIMIT batch_size
    );
END;
$$ LANGUAGE plpgsql;

-- Function to record attempt (atomic)
CREATE OR REPLACE FUNCTION record_attempt(
    p_user_id INTEGER,
    p_password VARCHAR(10),
    p_worker_id VARCHAR(100),
    p_method VARCHAR(50),
    p_success BOOLEAN,
    p_http_status INTEGER DEFAULT NULL,
    p_response_text TEXT DEFAULT NULL
)
RETURNS BOOLEAN AS $$
BEGIN
    INSERT INTO attempted_passwords
    (user_id, password, worker_id, method, success, http_status, response_text)
    VALUES (p_user_id, p_password, p_worker_id, p_method, p_success, p_http_status, p_response_text)
    ON CONFLICT (user_id, password) DO NOTHING;

    IF p_success THEN
        UPDATE users SET
            cracked = TRUE,
            unhashed_password = p_password,
            cracked_at = NOW(),
            crack_method = p_method,
            is_working_on = NULL,
            work_started = NULL,
            work_heartbeat = NULL
        WHERE id = p_user_id;

        INSERT INTO successful_cracks (user_id, username, unhashed_password, method, worker_id)
        SELECT p_user_id, username, p_password, p_method, p_worker_id
        FROM users WHERE id = p_user_id;

        UPDATE password_pool SET status = 'successful' WHERE password = p_password;
    END IF;

    RETURN p_success;
END;
$$ LANGUAGE plpgsql;

-- Function to get abandoned work (resume from timeout)
CREATE OR REPLACE FUNCTION get_abandoned_work()
RETURNS TABLE(user_id INTEGER, username VARCHAR(255), abandoned_by VARCHAR(100)) AS $$
BEGIN
    RETURN QUERY
    SELECT u.id, u.username, u.is_working_on
    FROM users u
    WHERE u.is_working_on IS NOT NULL
    AND u.work_heartbeat < NOW() - INTERVAL '5 minutes'
    AND NOT u.cracked;
END;
$$ LANGUAGE plpgsql;
