BEGIN;

SELECT plan(14);

-- Test 1: Function exists
SELECT has_function(
               'authenticate_user',
               ARRAY ['varchar', 'varchar'],
               'authenticate_user function should exist'
       );

-- Test 2: Function returns SETOF record
SELECT function_returns(
               'authenticate_user',
               ARRAY ['varchar', 'varchar'],
               'setof record',
               'authenticate_user should return setof record'
       );

-- Setup test data
INSERT INTO users (id, email, password_hash, status, email_verified)
VALUES ('00000000-0000-0000-0000-000000000001'::UUID, 'test@example.com',
        crypt('correct_password', gen_salt('bf')), 'active', TRUE),
       ('00000000-0000-0000-0000-000000000002'::UUID, 'oauth@example.com', NULL, 'active', TRUE),
       ('00000000-0000-0000-0000-000000000003'::UUID, 'suspended@example.com',
        crypt('password', gen_salt('bf')), 'suspended', TRUE),
       ('00000000-0000-0000-0000-000000000004'::UUID, 'deleted@example.com',
        crypt('password', gen_salt('bf')), 'deleted', TRUE),
       ('00000000-0000-0000-0000-000000000005'::UUID, 'unverified@example.com',
        crypt('password', gen_salt('bf')), 'active', FALSE);

-- Test 3: Successful authentication
SELECT results_eq(
               'SELECT success, message FROM authenticate_user(''test@example.com'', ''correct_password'')',
               $$VALUES (TRUE, 'Authentication successful')$$,
               'Should authenticate successfully with correct credentials'
       );

-- Test 4: Check user_id is returned on success
SELECT is(
               (SELECT user_id FROM authenticate_user('test@example.com', 'correct_password')),
               '00000000-0000-0000-0000-000000000001'::UUID,
               'Should return correct user_id on successful authentication'
       );

-- Test 5: Invalid email
SELECT results_eq(
               'SELECT success, message FROM authenticate_user(''nonexistent@example.com'', ''password'')',
               $$VALUES (FALSE, 'Invalid email or password')$$,
               'Should fail with non-existent email'
       );

-- Test 6: Invalid password
SELECT results_eq(
               'SELECT success, message FROM authenticate_user(''test@example.com'', ''wrong_password'')',
               $$VALUES (FALSE, 'Invalid email or password')$$,
               'Should fail with incorrect password'
       );

-- Test 7: OAuth-only user (no password)
SELECT results_eq(
               'SELECT success, message FROM authenticate_user(''oauth@example.com'', ''any_password'')',
               $$VALUES (FALSE, 'Please use OAuth to login')$$,
               'Should fail for OAuth-only users'
       );

-- Test 8: Suspended account
SELECT results_eq(
               'SELECT success, message FROM authenticate_user(''suspended@example.com'', ''password'')',
               $$VALUES (FALSE, 'Account is suspended')$$,
               'Should fail for suspended accounts'
       );

-- Test 9: Deleted account
SELECT results_eq(
               'SELECT success, message FROM authenticate_user(''deleted@example.com'', ''password'')',
               $$VALUES (FALSE, 'Account not found')$$,
               'Should fail for deleted accounts'
       );

-- Test 10: Unverified email
SELECT results_eq(
               'SELECT success, message FROM authenticate_user(''unverified@example.com'', ''password'')',
               $$VALUES (FALSE, 'Email not verified')$$,
               'Should fail for unverified email'
       );

-- Test 11: Check last_login_at is updated on success
SELECT ok(
               (SELECT last_login_at IS NOT NULL
                FROM users
                WHERE id = '00000000-0000-0000-0000-000000000001'::UUID),
               'Should update last_login_at on successful authentication'
       );

-- Test 12: Check audit log for successful login
SELECT ok(
               EXISTS(SELECT 1
                      FROM audit_logs
                      WHERE user_id = '00000000-0000-0000-0000-000000000001'::UUID
                        AND action = 'login_success'
                        AND resource_type = 'user'),
               'Should log successful authentication'
       );

-- Test 13: Check audit log for failed login attempt
SELECT ok(
               EXISTS(SELECT 1
                      FROM audit_logs
                      WHERE user_id = '00000000-0000-0000-0000-000000000001'::UUID
                        AND action = 'login_failed'
                        AND resource_type = 'user'
                        AND metadata ->> 'reason' = 'invalid_password'),
               'Should log failed authentication attempt with wrong password'
       );

-- Test 14: Check deleted_at is respected (soft delete)
UPDATE users
SET deleted_at = CURRENT_TIMESTAMP
WHERE email = 'test@example.com';

SELECT results_eq(
               'SELECT success, message FROM authenticate_user(''test@example.com'', ''correct_password'')',
               $$VALUES (FALSE, 'Invalid email or password')$$,
               'Should fail for soft-deleted users'
       );

-- Cleanup
DELETE FROM audit_logs WHERE user_id IN (
    '00000000-0000-0000-0000-000000000001'::UUID,
    '00000000-0000-0000-0000-000000000002'::UUID,
    '00000000-0000-0000-0000-000000000003'::UUID,
    '00000000-0000-0000-0000-000000000004'::UUID,
    '00000000-0000-0000-0000-000000000005'::UUID
);

DELETE FROM users WHERE id IN (
    '00000000-0000-0000-0000-000000000001'::UUID,
    '00000000-0000-0000-0000-000000000002'::UUID,
    '00000000-0000-0000-0000-000000000003'::UUID,
    '00000000-0000-0000-0000-000000000004'::UUID,
    '00000000-0000-0000-0000-000000000005'::UUID
);

SELECT *
FROM finish();

ROLLBACK;
