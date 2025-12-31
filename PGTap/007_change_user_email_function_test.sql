BEGIN;
SELECT plan(23);

-- Test function existence
SELECT has_function('request_email_change', ARRAY['uuid', 'varchar'], 'request_email_change function should exist');
SELECT has_function('verify_email_change', ARRAY['varchar'], 'verify_email_change function should exist');

-- Setup test data
INSERT INTO users (id, username, email, password_hash)
VALUES ('22222222-2222-2222-2222-222222222222', 'testuser', 'oldmail@example.com',
        crypt('password123', gen_salt('bf', 10)));

INSERT INTO users (id, username, email, password_hash)
VALUES ('33333333-3333-3333-3333-333333333333', 'anotheruser', 'existing@example.com',
        crypt('password456', gen_salt('bf', 10)));

-- Test 1: request_email_change returns token and code for valid user
SELECT results_eq(
           'SELECT (change_token IS NOT NULL AND change_code IS NOT NULL) AS valid_result FROM request_email_change(''22222222-2222-2222-2222-222222222222'', ''newmail@example.com'')',
           'SELECT true AS valid_result',
           'request_email_change should return valid token and code for existing user'
       );

-- Test 2: request_email_change creates verification token record
SELECT ok(
               (SELECT COUNT(*) FROM verification_tokens WHERE user_id = '22222222-2222-2222-2222-222222222222' AND type = 'email_change' AND used_at IS NULL) > 0,
               'request_email_change should create a verification token'
       );

-- Test 3: request_email_change creates audit log entry
SELECT ok(
               (SELECT COUNT(*) FROM audit_logs WHERE user_id = '22222222-2222-2222-2222-222222222222' AND action = 'email_change_requested') > 0,
               'request_email_change should create an audit log entry'
       );

-- Test 4: request_email_change returns null for non-existent user
SELECT results_eq(
           'SELECT change_token FROM request_email_change(''99999999-9999-9999-9999-999999999999'', ''newmail@example.com'')',
           'SELECT NULL::VARCHAR(255)',
           'request_email_change should return NULL token for non-existent user'
       );

-- Test 5: request_email_change raises exception for email already in use
SELECT throws_ok(
           'SELECT * FROM request_email_change(''22222222-2222-2222-2222-222222222222'', ''existing@example.com'')',
           'Email already in use',
           'request_email_change should raise exception when email is already in use'
       );

-- Test 6: request_email_change invalidates old tokens
INSERT INTO verification_tokens (user_id, token, code, type, new_email, expires_at)
VALUES ('22222222-2222-2222-2222-222222222222', 'oldtoken', '123456', 'email_change', 'temp@example.com',
        CURRENT_TIMESTAMP + INTERVAL '1 hour');

SELECT * FROM request_email_change('22222222-2222-2222-2222-222222222222', 'newmail2@example.com');

SELECT ok(
               (SELECT COUNT(*) FROM verification_tokens WHERE user_id = '22222222-2222-2222-2222-222222222222' AND type = 'email_change' AND token = 'oldtoken' AND used_at IS NOT NULL) > 0,
               'request_email_change should invalidate old email change tokens'
       );

-- Test 7: request_email_change sets correct expiration
SELECT ok(
               (SELECT COUNT(*) FROM verification_tokens WHERE user_id = '22222222-2222-2222-2222-222222222222' AND type = 'email_change' AND used_at IS NULL AND expires_at > CURRENT_TIMESTAMP + INTERVAL '23 hours' AND expires_at < CURRENT_TIMESTAMP + INTERVAL '25 hours') > 0,
               'request_email_change should set token expiration to 24 hours'
       );

-- Test 8: request_email_change stores new_email in verification token
SELECT ok(
               (SELECT COUNT(*) FROM verification_tokens WHERE user_id = '22222222-2222-2222-2222-222222222222' AND type = 'email_change' AND used_at IS NULL AND new_email = 'newmail2@example.com') > 0,
               'request_email_change should store new_email in verification token'
       );

-- Get a valid token for verify_email_change tests
CREATE TEMPORARY TABLE temp_change_token AS
SELECT change_token, change_code FROM request_email_change('22222222-2222-2222-2222-222222222222', 'verified@example.com');

-- Test 9: verify_email_change succeeds with valid token
SELECT ok(
               verify_email_change((SELECT change_token FROM temp_change_token)),
               'verify_email_change should return TRUE with valid token'
       );

-- Test 10: verify_email_change updates user email
SELECT results_eq(
           'SELECT email FROM users WHERE id = ''22222222-2222-2222-2222-222222222222''',
           'SELECT ''verified@example.com''::VARCHAR(255)',
           'verify_email_change should update the user email'
       );

-- Test 11: verify_email_change marks token as used
SELECT ok(
               (SELECT COUNT(*) FROM verification_tokens WHERE token = (SELECT change_token FROM temp_change_token) AND used_at IS NOT NULL) > 0,
               'verify_email_change should mark the token as used'
       );

-- Test 12: verify_email_change creates audit log entry
SELECT ok(
               (SELECT COUNT(*) FROM audit_logs WHERE user_id = '22222222-2222-2222-2222-222222222222' AND action = 'email_changed') > 0,
               'verify_email_change should create an audit log entry'
       );

-- Test 13: verify_email_change fails with invalid token
SELECT ok(
               NOT verify_email_change('invalidtoken'),
               'verify_email_change should return FALSE with invalid token'
       );

-- Test 14: verify_email_change fails with already used token
CREATE TEMPORARY TABLE temp_used_token AS
SELECT change_token FROM request_email_change('22222222-2222-2222-2222-222222222222', 'another@example.com');

SELECT verify_email_change((SELECT change_token FROM temp_used_token));

SELECT ok(
               NOT verify_email_change((SELECT change_token FROM temp_used_token)),
               'verify_email_change should return FALSE with already used token'
       );

-- Test 15: verify_email_change fails with expired token
INSERT INTO verification_tokens (user_id, token, code, type, new_email, expires_at)
VALUES ('22222222-2222-2222-2222-222222222222', 'expiredtoken', '654321', 'email_change', 'expired@example.com',
        CURRENT_TIMESTAMP - INTERVAL '1 hour');

SELECT ok(
               NOT verify_email_change('expiredtoken'),
               'verify_email_change should return FALSE with expired token'
       );

-- Test 16: verify_email_change fails if new email becomes unavailable
CREATE TEMPORARY TABLE temp_conflict_token AS
SELECT change_token FROM request_email_change('22222222-2222-2222-2222-222222222222', 'conflict@example.com');

-- Another user takes the email before verification
UPDATE users SET email = 'conflict@example.com' WHERE id = '33333333-3333-3333-3333-333333333333';

SELECT ok(
               NOT verify_email_change((SELECT change_token FROM temp_conflict_token)),
               'verify_email_change should return FALSE if new email is taken by another user'
       );

-- Test 17: request_email_change ignores deleted users
UPDATE users SET deleted_at = CURRENT_TIMESTAMP WHERE id = '22222222-2222-2222-2222-222222222222';

SELECT results_eq(
           'SELECT change_token FROM request_email_change(''22222222-2222-2222-2222-222222222222'', ''fordeleted@example.com'')',
           'SELECT NULL::VARCHAR(255)',
           'request_email_change should return NULL for deleted users'
       );

-- Test 18: verify_email_change audit log includes old and new email
UPDATE users SET deleted_at = NULL, email = 'current@example.com' WHERE id = '22222222-2222-2222-2222-222222222222';

CREATE TEMPORARY TABLE temp_audit_token AS
SELECT change_token FROM request_email_change('22222222-2222-2222-2222-222222222222', 'final@example.com');

SELECT verify_email_change((SELECT change_token FROM temp_audit_token));

SELECT ok(
               (SELECT COUNT(*) FROM audit_logs WHERE user_id = '22222222-2222-2222-2222-222222222222' AND action = 'email_changed' AND metadata ? 'old_email' AND metadata ? 'new_email') > 0,
               'verify_email_change audit log should include old_email and new_email in metadata'
       );

-- Test 19: request_email_change generates 6-digit code
CREATE TEMPORARY TABLE temp_code_test AS
SELECT change_code FROM request_email_change('22222222-2222-2222-2222-222222222222', 'codetest@example.com');

SELECT ok(
               (SELECT LENGTH(change_code) = 6 FROM temp_code_test),
               'request_email_change should generate a 6-digit code'
       );

-- Test 20: request_email_change generates unique tokens
CREATE TEMPORARY TABLE temp_unique_tokens AS
SELECT change_token AS token1 FROM request_email_change('22222222-2222-2222-2222-222222222222', 'unique1@example.com')
UNION ALL
SELECT change_token AS token1 FROM request_email_change('22222222-2222-2222-2222-222222222222', 'unique2@example.com');

SELECT ok(
               (SELECT COUNT(DISTINCT token1) FROM temp_unique_tokens) = 2,
               'request_email_change should generate unique tokens'
       );

-- Test 21: request_email_change audit log includes new_email metadata
SELECT ok(
               (SELECT COUNT(*) FROM audit_logs WHERE user_id = '22222222-2222-2222-2222-222222222222' AND action = 'email_change_requested' AND metadata->>'new_email' = 'unique2@example.com') > 0,
               'request_email_change audit log should include new_email in metadata'
       );

SELECT finish();
ROLLBACK;
