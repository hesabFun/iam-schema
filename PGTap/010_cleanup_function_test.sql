BEGIN;
SELECT plan(13);

-- Test 1: Function exists
SELECT has_function(
    'cleanup_expired_data',
    ARRAY[]::TEXT[],
    'Function cleanup_expired_data() should exist'
);

-- Test 2: Function returns INTEGER
SELECT function_returns(
    'cleanup_expired_data',
    'integer',
    'Function cleanup_expired_data() should return INTEGER'
);

-- Test 3: Function language is plpgsql
SELECT function_lang_is(
    'cleanup_expired_data',
    ARRAY[]::TEXT[],
    'plpgsql',
    'Function cleanup_expired_data() should be written in plpgsql'
);

-- Test 4: Initial execution returns 0 when no data exists
SELECT is(
    cleanup_expired_data(),
    0,
    'cleanup_expired_data() should return 0 when no expired data exists'
);

-- Test 5: Insert expired verification tokens and verify cleanup
INSERT INTO users (email, password_hash)
VALUES
    ('test1@example.com', 'hash1'),
    ('test2@example.com', 'hash2'),
    ('test3@example.com', 'hash3');

INSERT INTO verification_tokens (user_id, token, code, type, expires_at)
VALUES
    ((SELECT id FROM users WHERE email = 'test1@example.com'), 'expired_token_1', '123456', 'email_verification', CURRENT_TIMESTAMP - INTERVAL '8 days'),
    ((SELECT id FROM users WHERE email = 'test2@example.com'), 'expired_token_2', '789012', 'email_verification', CURRENT_TIMESTAMP - INTERVAL '10 days');

SELECT is(
    cleanup_expired_data(),
    2,
    'cleanup_expired_data() should delete 2 expired verification tokens'
);

-- Test 6: Verify expired tokens were deleted
SELECT is(
    (SELECT COUNT(*)::INTEGER FROM verification_tokens WHERE token IN ('expired_token_1', 'expired_token_2')),
    0,
    'Expired verification tokens should be deleted'
);

-- Test 7: Insert non-expired verification token and verify it's not deleted
INSERT INTO verification_tokens (user_id, token, code, type, expires_at)
VALUES ((SELECT id FROM users WHERE email = 'test3@example.com'), 'valid_token', '345678', 'email_verification', CURRENT_TIMESTAMP + INTERVAL '1 day');

SELECT is(
    cleanup_expired_data(),
    0,
    'cleanup_expired_data() should not delete non-expired verification tokens'
);

SELECT is(
    (SELECT COUNT(*)::INTEGER FROM verification_tokens WHERE token = 'valid_token'),
    1,
    'Non-expired verification token should remain'
);

-- Test 8: Insert expired JWT blacklist entries and verify cleanup
INSERT INTO jwt_blacklist (user_id, jti, expires_at)
VALUES
    ((SELECT id FROM users WHERE email = 'test1@example.com'), 'expired_jwt_1', CURRENT_TIMESTAMP - INTERVAL '1 hour'),
    ((SELECT id FROM users WHERE email = 'test2@example.com'), 'expired_jwt_2', CURRENT_TIMESTAMP - INTERVAL '1 day');

SELECT is(
    cleanup_expired_data(),
    2,
    'cleanup_expired_data() should delete 2 expired JWT blacklist entries'
);

-- Test 9: Verify expired JWT entries were deleted
SELECT is(
    (SELECT COUNT(*)::INTEGER FROM jwt_blacklist WHERE jti IN ('expired_jwt_1', 'expired_jwt_2')),
    0,
    'Expired JWT blacklist entries should be deleted'
);

-- Test 10: Insert old audit logs and verify cleanup
INSERT INTO audit_logs (user_id, action, created_at)
VALUES
    ((SELECT id FROM users WHERE email = 'test1@example.com'), 'old_action_1', CURRENT_TIMESTAMP - INTERVAL '2 years'),
    ((SELECT id FROM users WHERE email = 'test2@example.com'), 'old_action_2', CURRENT_TIMESTAMP - INTERVAL '13 months');

SELECT is(
    cleanup_expired_data(),
    2,
    'cleanup_expired_data() should delete 2 old audit logs'
);

-- Test 11: Verify old audit logs were deleted
SELECT is(
    (SELECT COUNT(*)::INTEGER FROM audit_logs WHERE action IN ('old_action_1', 'old_action_2')),
    0,
    'Old audit logs should be deleted'
);

-- Test 12: Insert recent audit log and verify it's not deleted
INSERT INTO audit_logs (user_id, action, created_at)
VALUES ((SELECT id FROM users WHERE email = 'test3@example.com'), 'recent_action', CURRENT_TIMESTAMP - INTERVAL '6 months');

SELECT is(
    cleanup_expired_data(),
    0,
    'cleanup_expired_data() should not delete recent audit logs'
);

SELECT finish();
ROLLBACK;
