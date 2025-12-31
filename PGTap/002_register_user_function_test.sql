-- User Registration Tests
-- Testing user registration with email and OAuth

BEGIN;

SELECT plan(30);

-- Test 1: Register user with email and password
-- Register new user
SELECT * FROM register_user_with_email(
        'test@example.com',
        'SecurePass123!',
        'John',
        'Doe',
        'johndoe'
    ) \gset v_

-- Check if user was created
SELECT ok(COUNT(*) = 1, 'User should be created')
FROM users WHERE email = 'test@example.com';

-- Check if verification token was created
SELECT ok(COUNT(*) = 1, 'Verification token should be created')
FROM verification_tokens WHERE user_id = :'v_user_id';

-- Check user defaults
SELECT is(
        status,
        'pending'::user_status,
        'New user status should be pending'
    ) FROM users WHERE id = :'v_user_id';

SELECT is(
        email_verified,
        FALSE,
        'New user email should not be verified'
    ) FROM users WHERE id = :'v_user_id';

-- Check audit log
SELECT ok(
        EXISTS(SELECT 1 FROM audit_logs WHERE user_id = :'v_user_id' AND action = 'user_registered'),
        'Registration should be logged in audit_logs'
    );

-- Test 2: Duplicate email registration should fail
SELECT lives_ok(
        $test$
INSERT INTO users (email, password_hash) VALUES ('duplicate@example.com', 'hash123');
$test$,
        'First user with email should succeed'
    );

SELECT throws_ok(
        $test$
INSERT INTO users (email, password_hash) VALUES ('duplicate@example.com', 'hash456');
$test$,
        '23505',
        'duplicate key value violates unique constraint "users_email_key"',
        'Duplicate email should fail'
    );

-- Test 3: Register user with OAuth (Google)
-- Register with Google OAuth
SELECT register_user_with_oauth(
               'google'::auth_provider,
               'google_user_123',
               'google@example.com',
               'Jane',
               'Smith',
               'access_token_xyz',
               'refresh_token_abc',
               CURRENT_TIMESTAMP + INTERVAL '1 hour'
       ) AS oauth_user_id \gset

-- Check if user was created
SELECT ok(:'oauth_user_id' IS NOT NULL, 'OAuth user should be created');

-- Check if OAuth provider was linked
SELECT ok(COUNT(*) = 1, 'OAuth provider should be linked')
FROM oauth_providers WHERE user_id = :'oauth_user_id';

-- Check user is auto-verified
SELECT is(
        email_verified,
        TRUE,
        'OAuth user should be auto-verified'
    ) FROM users WHERE id = :'oauth_user_id';

SELECT is(
        status,
        'active'::user_status,
        'OAuth user should be active'
    ) FROM users WHERE id = :'oauth_user_id';

-- Check no password hash
SELECT is(
        password_hash,
        NULL,
        'OAuth user should not have password hash'
    ) FROM users WHERE id = :'oauth_user_id';

-- Test 4: Register OAuth user with existing email
-- Create user with email
SELECT user_id AS first_user_id FROM register_user_with_email(
        'existing@example.com',
        'password123',
        'Bob',
        'Jones'
    ) \gset

-- Try to register with OAuth using same email
SELECT register_user_with_oauth(
               'microsoft'::auth_provider,
               'ms_user_456',
               'existing@example.com',
               'Bob',
               'Jones',
               'access_token',
               NULL,
               NULL
       ) AS second_user_id \gset

-- Should link to existing user
SELECT is(:'second_user_id'::uuid, :'first_user_id'::uuid, 'OAuth should link to existing user with same email');

-- Check OAuth provider was added
SELECT ok(COUNT(*) = 1, 'OAuth provider should be added to existing user')
FROM oauth_providers WHERE user_id = :'second_user_id';

-- Test 5: Username constraints
-- Username too short
SELECT throws_ok(
        $test$
INSERT INTO users (email, username, password_hash) VALUES ('short@example.com', 'ab', 'hash');
$test$,
        '23514',
        NULL,
        'Username shorter than 3 characters should fail'
    );

-- Valid username
SELECT lives_ok(
        $test$
INSERT INTO users (email, username, password_hash) VALUES ('valid@example.com', 'validuser', 'hash');
$test$,
        'Valid username should succeed'
    );

-- Duplicate username
SELECT throws_ok(
        $test$
INSERT INTO users (email, username, password_hash) VALUES ('another@example.com', 'validuser', 'hash');
$test$,
        '23505',
        NULL,
        'Duplicate username should fail'
    );

-- Test 6: Email format validation
-- Invalid email format
SELECT throws_ok(
        $test$
INSERT INTO users (email, password_hash) VALUES ('invalid-email', 'hash');
$test$,
        '23514',
        NULL,
        'Invalid email format should fail'
    );

-- Valid email formats
SELECT lives_ok(
        $test$
INSERT INTO users (email, password_hash) VALUES ('valid.email+tag@example.co.uk', 'hash');
$test$,
        'Valid email with plus and dots should succeed'
    );

-- Test 7: Password hash is stored
SELECT * FROM register_user_with_email(
        'hashtest@example.com',
        'MyPassword123'
    ) \gset hash_test_

SELECT ok(
        password_hash IS NOT NULL,
        'Password hash should be stored'
    ) FROM users WHERE id = :'hash_test_user_id';

SELECT ok(
        password_hash != 'MyPassword123',
        'Password should be hashed, not stored as plaintext'
    ) FROM users WHERE id = :'hash_test_user_id';

-- Test 8: Verification token and code generation
SELECT * FROM register_user_with_email(
        'tokentest@example.com',
        'password'
    ) \gset token_test_

SELECT ok(token IS NOT NULL, 'Verification token should be generated')
FROM verification_tokens WHERE user_id = :'token_test_user_id';

SELECT ok(code IS NOT NULL, 'Verification code should be generated')
FROM verification_tokens WHERE user_id = :'token_test_user_id';

SELECT ok(LENGTH(code) = 6, 'Verification code should be 6 digits')
FROM verification_tokens WHERE user_id = :'token_test_user_id';

SELECT is(type, 'email_verification'::verification_type, 'Token type should be email_verification')
FROM verification_tokens WHERE user_id = :'token_test_user_id';

SELECT ok(expires_at > CURRENT_TIMESTAMP, 'Token should not be expired')
FROM verification_tokens WHERE user_id = :'token_test_user_id';

SELECT ok(used_at IS NULL, 'Token should not be used yet')
FROM verification_tokens WHERE user_id = :'token_test_user_id';

-- Test 9: OAuth duplicate provider registration
-- First registration
SELECT register_user_with_oauth(
               'google'::auth_provider,
               'same_google_id',
               'first@example.com'
       ) AS oauth_v1 \gset

-- Second registration with same provider ID (should return same user)
SELECT register_user_with_oauth(
               'google'::auth_provider,
               'same_google_id',
               'second@example.com'
       ) AS oauth_v2 \gset

SELECT is(:'oauth_v1'::uuid, :'oauth_v2'::uuid, 'Same OAuth provider ID should return same user');

-- Check last_login_at was updated
SELECT ok(
        last_login_at IS NOT NULL,
        'Last login should be updated on OAuth re-authentication'
    ) FROM users WHERE id = :'oauth_v2';

-- Test 10: User can have multiple OAuth providers
-- Register with Google
SELECT register_user_with_oauth(
               'google'::auth_provider,
               'multi_provider_google',
               'multi@example.com',
               'Multi',
               'Provider'
       ) AS multi_user_id \gset

-- Add Microsoft OAuth to same user
SELECT register_user_with_oauth(
        'microsoft'::auth_provider,
        'multi_provider_ms',
        'multi@example.com',
        'Multi',
        'Provider'
        );

-- Count OAuth providers for this user
SELECT is(COUNT(*)::integer, 2, 'User should have 2 OAuth providers')
FROM oauth_providers WHERE user_id = :'multi_user_id';

SELECT * FROM finish();
ROLLBACK;
