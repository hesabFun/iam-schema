BEGIN;
SELECT plan(21);

-- Test function existence
SELECT has_function('request_password_reset', ARRAY['varchar'], 'request_password_reset function should exist');
SELECT has_function('reset_password', ARRAY['varchar', 'varchar'], 'reset_password function should exist');

-- Setup test data
INSERT INTO users (id, username, email, password_hash)
VALUES ('11111111-1111-1111-1111-111111111111', 'testuser', 'test@example.com',
        crypt('oldpassword', gen_salt('bf', 10)));

-- Test 1: request_password_reset returns token for valid email
SELECT results_eq(
           'SELECT (user_id IS NOT NULL AND reset_token IS NOT NULL AND reset_code IS NOT NULL) AS valid_result FROM request_password_reset(''test@example.com'')',
           'SELECT true AS valid_result',
           'request_password_reset should return valid token for existing email'
       );

-- Test 2: request_password_reset creates verification token record
SELECT ok(
               (SELECT COUNT(*) FROM verification_tokens WHERE user_id = '11111111-1111-1111-1111-111111111111' AND type = 'password_reset' AND used_at IS NULL) > 0,
               'request_password_reset should create a verification token'
       );

-- Test 3: request_password_reset creates audit log entry
SELECT ok(
               (SELECT COUNT(*) FROM audit_logs WHERE user_id = '11111111-1111-1111-1111-111111111111' AND action = 'password_reset_requested') > 0,
               'request_password_reset should create an audit log entry'
       );

-- Test 4: request_password_reset returns null for non-existent email
SELECT results_eq(
           'SELECT user_id FROM request_password_reset(''nonexistent@example.com'')',
           'SELECT NULL::UUID',
           'request_password_reset should return NULL user_id for non-existent email'
       );

-- Test 5: request_password_reset invalidates old tokens
INSERT INTO verification_tokens (user_id, token, code, type, expires_at)
VALUES ('11111111-1111-1111-1111-111111111111', 'oldtoken', '123456', 'password_reset',
        CURRENT_TIMESTAMP + INTERVAL '1 hour');

SELECT * FROM request_password_reset('test@example.com');

SELECT ok(
               (SELECT COUNT(*) FROM verification_tokens WHERE user_id = '11111111-1111-1111-1111-111111111111' AND type = 'password_reset' AND token = 'oldtoken' AND used_at IS NOT NULL) > 0,
               'request_password_reset should invalidate old password reset tokens'
       );

-- Test 6: request_password_reset sets correct expiration
SELECT ok(
               (SELECT COUNT(*) FROM verification_tokens WHERE user_id = '11111111-1111-1111-1111-111111111111' AND type = 'password_reset' AND used_at IS NULL AND expires_at > CURRENT_TIMESTAMP AND expires_at < CURRENT_TIMESTAMP + INTERVAL '2 hours') > 0,
               'request_password_reset should set token expiration to 1 hour'
       );

-- Get a valid token for reset_password tests
CREATE TEMPORARY TABLE temp_reset_token AS
SELECT reset_token, reset_code FROM request_password_reset('test@example.com');

-- Test 7: reset_password succeeds with valid token
SELECT ok(
               reset_password((SELECT reset_token FROM temp_reset_token), 'newpassword123'),
               'reset_password should return TRUE with valid token'
       );

-- Test 8: reset_password updates user password
SELECT ok(
               (SELECT password_hash FROM users WHERE id = '11111111-1111-1111-1111-111111111111') != crypt('oldpassword', (SELECT password_hash FROM users WHERE id = '11111111-1111-1111-1111-111111111111')),
               'reset_password should update the user password hash'
       );

-- Test 9: reset_password creates password history entry
SELECT ok(
               (SELECT COUNT(*) FROM password_history WHERE user_id = '11111111-1111-1111-1111-111111111111') > 0,
               'reset_password should create a password history entry'
       );

-- Test 10: reset_password marks token as used
SELECT ok(
               (SELECT COUNT(*) FROM verification_tokens WHERE token = (SELECT reset_token FROM temp_reset_token) AND used_at IS NOT NULL) > 0,
               'reset_password should mark the token as used'
       );

-- Test 11: reset_password creates audit log entry
SELECT ok(
               (SELECT COUNT(*) FROM audit_logs WHERE user_id = '11111111-1111-1111-1111-111111111111' AND action = 'password_reset_completed') > 0,
               'reset_password should create an audit log entry'
       );

-- Test 12: reset_password fails with invalid token
SELECT ok(
               NOT reset_password('invalidtoken', 'newpassword456'),
               'reset_password should return FALSE with invalid token'
       );

-- Test 13: reset_password fails with already used token
CREATE TEMPORARY TABLE temp_used_token AS
SELECT reset_token FROM request_password_reset('test@example.com');

SELECT reset_password((SELECT reset_token FROM temp_used_token), 'password1');

SELECT ok(
               NOT reset_password((SELECT reset_token FROM temp_used_token), 'password2'),
               'reset_password should return FALSE with already used token'
       );

-- Test 14: reset_password fails with expired token
INSERT INTO verification_tokens (user_id, token, code, type, expires_at)
VALUES ('11111111-1111-1111-1111-111111111111', 'expiredtoken', '654321', 'password_reset',
        CURRENT_TIMESTAMP - INTERVAL '1 hour');

SELECT ok(
               NOT reset_password('expiredtoken', 'newpassword789'),
               'reset_password should return FALSE with expired token'
       );

-- Test 15: request_password_reset ignores deleted users
UPDATE users SET deleted_at = CURRENT_TIMESTAMP WHERE id = '11111111-1111-1111-1111-111111111111';

SELECT results_eq(
           'SELECT user_id FROM request_password_reset(''test@example.com'')',
           'SELECT NULL::UUID',
           'request_password_reset should return NULL for deleted users'
       );

-- Test 16: reset_password new password can be verified
UPDATE users SET deleted_at = NULL WHERE id = '11111111-1111-1111-1111-111111111111';

CREATE TEMPORARY TABLE temp_final_token AS
SELECT reset_token FROM request_password_reset('test@example.com');

SELECT reset_password((SELECT reset_token FROM temp_final_token), 'finalpassword');

SELECT ok(
               (SELECT password_hash FROM users WHERE id = '11111111-1111-1111-1111-111111111111') = crypt('finalpassword', (SELECT password_hash FROM users WHERE id = '11111111-1111-1111-1111-111111111111')),
               'reset_password should set a verifiable new password'
       );

-- Test 17: reset_password audit log includes metadata
SELECT ok(
               (SELECT COUNT(*) FROM audit_logs WHERE user_id = '11111111-1111-1111-1111-111111111111' AND action = 'password_reset_completed' AND metadata ? 'invalidate_tokens') > 0,
               'reset_password audit log should include invalidate_tokens metadata'
       );

-- Test 18: request_password_reset generates 6-digit code
CREATE TEMPORARY TABLE temp_code_test AS
SELECT reset_code FROM request_password_reset('test@example.com');

SELECT ok(
               (SELECT LENGTH(reset_code) = 6 FROM temp_code_test),
               'request_password_reset should generate a 6-digit reset code'
       );

-- Test 19: request_password_reset generates unique tokens
CREATE TEMPORARY TABLE temp_unique_tokens AS
SELECT reset_token AS token1 FROM request_password_reset('test@example.com')
UNION ALL
SELECT reset_token AS token1 FROM request_password_reset('test@example.com');

SELECT ok(
               (SELECT COUNT(DISTINCT token1) FROM temp_unique_tokens) = 2,
               'request_password_reset should generate unique tokens'
       );

SELECT finish();
ROLLBACK;
