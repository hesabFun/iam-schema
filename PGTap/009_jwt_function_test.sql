-- Test suite for JWT functions (009_jwt_function.sql)
BEGIN;

SELECT plan(15);

-- Test 1: Check blacklist_jwt_token function exists
SELECT has_function(
    'blacklist_jwt_token',
    ARRAY['uuid', 'varchar', 'timestamp with time zone', 'varchar', 'varchar'],
    'Function blacklist_jwt_token should exist'
);

-- Test 2: Check is_jwt_blacklisted function exists
SELECT has_function(
    'is_jwt_blacklisted',
    ARRAY['varchar'],
    'Function is_jwt_blacklisted should exist'
);

-- Test 3: Check blacklist_all_user_tokens function exists
SELECT has_function(
    'blacklist_all_user_tokens',
    ARRAY['uuid', 'varchar'],
    'Function blacklist_all_user_tokens should exist'
);

-- Setup test data
INSERT INTO users (id, username, email, password_hash)
VALUES ('11111111-1111-1111-1111-111111111111', 'jwt_test_user', 'jwt@test.com', 'hash123');

-- Test 4: blacklist_jwt_token returns TRUE on successful insert
SELECT is(
    blacklist_jwt_token(
        '11111111-1111-1111-1111-111111111111'::uuid,
        'test-jti-001',
        CURRENT_TIMESTAMP + INTERVAL '1 hour',
        'access',
        'test reason'
    ),
    TRUE,
    'blacklist_jwt_token should return TRUE on successful insert'
);

-- Test 5: Token should be inserted into jwt_blacklist table
SELECT is(
    (SELECT COUNT(*)::int FROM jwt_blacklist WHERE jti = 'test-jti-001'),
    1,
    'Token should be inserted into jwt_blacklist table'
);

-- Test 6: is_jwt_blacklisted returns TRUE for blacklisted token
SELECT is(
    is_jwt_blacklisted('test-jti-001'),
    TRUE,
    'is_jwt_blacklisted should return TRUE for blacklisted token'
);

-- Test 7: is_jwt_blacklisted returns FALSE for non-blacklisted token
SELECT is(
    is_jwt_blacklisted('non-existent-jti'),
    FALSE,
    'is_jwt_blacklisted should return FALSE for non-blacklisted token'
);

-- Test 8: blacklist_jwt_token with default parameters
SELECT is(
    blacklist_jwt_token(
        '11111111-1111-1111-1111-111111111111'::uuid,
        'test-jti-002',
        CURRENT_TIMESTAMP + INTERVAL '1 hour'
    ),
    TRUE,
    'blacklist_jwt_token should work with default parameters'
);

-- Test 9: Default token_type should be access
SELECT is(
    (SELECT token_type FROM jwt_blacklist WHERE jti = 'test-jti-002'),
    'access',
    'Default token_type should be access'
);

-- Test 10: Duplicate JTI should not cause error (ON CONFLICT DO NOTHING)
SELECT is(
    blacklist_jwt_token(
        '11111111-1111-1111-1111-111111111111'::uuid,
        'test-jti-001',
        CURRENT_TIMESTAMP + INTERVAL '2 hours',
        'refresh',
        'duplicate test'
    ),
    TRUE,
    'blacklist_jwt_token should handle duplicate JTI gracefully'
);

-- Test 11: Expired token should not be considered blacklisted
INSERT INTO jwt_blacklist (user_id, jti, token_type, expires_at)
VALUES ('11111111-1111-1111-1111-111111111111', 'expired-jti', 'access', CURRENT_TIMESTAMP - INTERVAL '1 hour');

SELECT is(
    is_jwt_blacklisted('expired-jti'),
    FALSE,
    'is_jwt_blacklisted should return FALSE for expired token'
);

-- Test 12: blacklist_all_user_tokens should return 1
SELECT is(
    blacklist_all_user_tokens(
        '11111111-1111-1111-1111-111111111111'::uuid,
        'security_breach'
    ),
    1,
    'blacklist_all_user_tokens should return 1'
);

-- Test 13: blacklist_all_user_tokens should update user updated_at
SELECT ok(
    (SELECT updated_at FROM users WHERE id = '11111111-1111-1111-1111-111111111111') >
    CURRENT_TIMESTAMP - INTERVAL '5 seconds',
    'blacklist_all_user_tokens should update user updated_at timestamp'
);

-- Test 14: blacklist_all_user_tokens should create audit log entry
SELECT is(
    (SELECT COUNT(*)::int FROM audit_logs
     WHERE user_id = '11111111-1111-1111-1111-111111111111'
     AND action = 'logout_all_devices'),
    1,
    'blacklist_all_user_tokens should create audit log entry'
);

-- Test 15: Audit log should contain correct metadata
SELECT is(
    (SELECT metadata->>'reason' FROM audit_logs
     WHERE user_id = '11111111-1111-1111-1111-111111111111'
     AND action = 'logout_all_devices'),
    'security_breach',
    'Audit log should contain correct reason in metadata'
);

-- Cleanup
DELETE FROM audit_logs WHERE user_id = '11111111-1111-1111-1111-111111111111';
DELETE FROM jwt_blacklist WHERE user_id = '11111111-1111-1111-1111-111111111111';
DELETE FROM users WHERE id = '11111111-1111-1111-1111-111111111111';

SELECT * FROM finish();
ROLLBACK;
