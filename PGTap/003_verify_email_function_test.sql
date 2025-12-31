-- Email Verification Tests
-- Testing email verification with token and code

BEGIN;

SELECT plan(8);

-- Test 1: Successful verification with token
SELECT user_id AS v1_user_id FROM register_user_with_email(
        'verify_token@example.com',
        'Password123'
    ) \gset

SELECT token AS v1_token FROM verification_tokens WHERE user_id = :'v1_user_id' AND type = 'email_verification' LIMIT 1 \gset

SELECT is(verify_email(:'v1_token', NULL), TRUE, 'Email verification with valid token should succeed');

-- Check user is active and verified
SELECT is(email_verified, TRUE, 'User email should be verified') FROM users WHERE id = :'v1_user_id';
SELECT is(status, 'active'::user_status, 'User status should be active') FROM users WHERE id = :'v1_user_id';

-- Test 2: Successful verification with code
SELECT user_id AS v2_user_id FROM register_user_with_email(
        'verify_code@example.com',
        'Password123'
    ) \gset

SELECT code AS v2_code FROM verification_tokens WHERE user_id = :'v2_user_id' AND type = 'email_verification' LIMIT 1 \gset

SELECT is(verify_email(NULL, :'v2_code'), TRUE, 'Email verification with valid code should succeed');

-- Test 3: Verification with invalid token should fail
SELECT is(verify_email('invalid-token', NULL), FALSE, 'Verification with invalid token should fail');

-- Test 4: Verification with expired token
SELECT user_id AS v4_user_id FROM register_user_with_email(
        'expired@example.com',
        'Password123'
    ) \gset

UPDATE verification_tokens SET expires_at = CURRENT_TIMESTAMP - INTERVAL '1 hour' WHERE user_id = :'v4_user_id';
SELECT token AS v4_token FROM verification_tokens WHERE user_id = :'v4_user_id' LIMIT 1 \gset

SELECT is(verify_email(:'v4_token', NULL), FALSE, 'Expired token should not work');

-- Test 5: Token cannot be used twice
SELECT user_id AS v5_user_id FROM register_user_with_email(
        'twice@example.com',
        'Password123'
    ) \gset

SELECT token AS v5_token FROM verification_tokens WHERE user_id = :'v5_user_id' LIMIT 1 \gset

SELECT ok(verify_email(:'v5_token', NULL), 'First use of token should succeed');
SELECT is(verify_email(:'v5_token', NULL), FALSE, 'Second use of token should fail');

SELECT * FROM finish();
ROLLBACK;
