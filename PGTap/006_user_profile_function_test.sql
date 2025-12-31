BEGIN;

SELECT plan(23);

-- Test 1: Function existence
SELECT has_function('update_user_profile', ARRAY ['uuid', 'varchar', 'varchar', 'varchar', 'text']);
SELECT has_function('get_user_profile', ARRAY ['uuid']);

-- Setup test data
INSERT INTO users (id, email, username, first_name, last_name, password_hash, status, email_verified)
VALUES ('11111111-1111-1111-1111-111111111111', 'test@example.com', 'testuser', 'John', 'Doe',
        'hash123', 'active', TRUE);

INSERT INTO users (id, email, username, first_name, last_name, password_hash, status, email_verified, deleted_at)
VALUES ('22222222-2222-2222-2222-222222222222', 'deleted@example.com', 'deleteduser', 'Jane', 'Smith',
        'hash456', 'active', TRUE, CURRENT_TIMESTAMP);

-- Test 3: update_user_profile returns TRUE for valid user
SELECT ok(
               update_user_profile('11111111-1111-1111-1111-111111111111', 'Jane', NULL, NULL, NULL),
               'update_user_profile should return TRUE for valid user'
       );

-- Test 4: Verify first_name was updated
SELECT is(
               (SELECT first_name FROM users WHERE id = '11111111-1111-1111-1111-111111111111'),
               'Jane',
               'First name should be updated'
       );

-- Test 5: update_user_profile returns FALSE for non-existent user
SELECT ok(
               NOT update_user_profile('99999999-9999-9999-9999-999999999999', 'Test', NULL, NULL, NULL),
               'update_user_profile should return FALSE for non-existent user'
       );

-- Test 6: update_user_profile returns FALSE for deleted user
SELECT ok(
               NOT update_user_profile('22222222-2222-2222-2222-222222222222', 'Test', NULL, NULL, NULL),
               'update_user_profile should return FALSE for deleted user'
       );

-- Test 7: Update last_name
SELECT ok(
               update_user_profile('11111111-1111-1111-1111-111111111111', NULL, 'Johnson', NULL, NULL),
               'Should update last_name'
       );

SELECT is(
               (SELECT last_name FROM users WHERE id = '11111111-1111-1111-1111-111111111111'),
               'Johnson',
               'Last name should be updated'
       );

-- Test 8: Update username
SELECT ok(
               update_user_profile('11111111-1111-1111-1111-111111111111', NULL, NULL, 'newusername', NULL),
               'Should update username'
       );

SELECT is(
               (SELECT username FROM users WHERE id = '11111111-1111-1111-1111-111111111111'),
               'newusername',
               'Username should be updated'
       );

-- Test 9: Update profile_image_url
SELECT ok(
               update_user_profile('11111111-1111-1111-1111-111111111111', NULL, NULL, NULL,
                                   'https://example.com/image.jpg'),
               'Should update profile_image_url'
       );

SELECT is(
               (SELECT profile_image_url FROM users WHERE id = '11111111-1111-1111-1111-111111111111'),
               'https://example.com/image.jpg',
               'Profile image URL should be updated'
       );

-- Test 10: Verify audit log was created
SELECT ok(
               EXISTS(SELECT 1
                      FROM audit_logs
                      WHERE user_id = '11111111-1111-1111-1111-111111111111'
                        AND action = 'profile_updated'
                        AND resource_type = 'user'
                        AND resource_id = '11111111-1111-1111-1111-111111111111'),
               'Audit log should be created for profile update'
       );

-- Test 11: Verify audit log metadata contains changes
SELECT ok(
               EXISTS (SELECT 1
                       FROM audit_logs
                       WHERE user_id = '11111111-1111-1111-1111-111111111111'
                         AND action = 'profile_updated'
                         AND metadata ->> 'profile_image_url' IS NOT NULL),
               'Audit log metadata should contain profile_image_url change'
       );

-- Test 12: Update multiple fields at once
SELECT ok(
               update_user_profile('11111111-1111-1111-1111-111111111111', 'Alice', 'Brown', 'alicebrown',
                                   'https://example.com/alice.jpg'),
               'Should update multiple fields at once'
       );

SELECT is(
               (SELECT first_name FROM users WHERE id = '11111111-1111-1111-1111-111111111111'),
               'Alice',
               'First name should be updated in batch update'
       );

SELECT is(
               (SELECT last_name FROM users WHERE id = '11111111-1111-1111-1111-111111111111'),
               'Brown',
               'Last name should be updated in batch update'
       );

-- Test get_user_profile function

-- Test 13: get_user_profile returns data for valid user
SELECT ok(
               EXISTS(SELECT 1 FROM get_user_profile('11111111-1111-1111-1111-111111111111')),
               'get_user_profile should return data for valid user'
       );

-- Test 14: get_user_profile returns correct email
SELECT is(
               (SELECT email FROM get_user_profile('11111111-1111-1111-1111-111111111111')),
               'test@example.com',
               'get_user_profile should return correct email'
       );

-- Test 15: get_user_profile returns no data for deleted user
SELECT is(
               (SELECT COUNT(*) FROM get_user_profile('22222222-2222-2222-2222-222222222222'))::INTEGER,
               0,
               'get_user_profile should return no data for deleted user'
       );

-- Test 16: get_user_profile returns no data for non-existent user
SELECT is(
               (SELECT COUNT(*) FROM get_user_profile('99999999-9999-9999-9999-999999999999'))::INTEGER,
               0,
               'get_user_profile should return no data for non-existent user'
       );

-- Test with OAuth providers
INSERT INTO oauth_providers (user_id, provider, provider_user_id, provider_email)
VALUES ('11111111-1111-1111-1111-111111111111', 'google', 'google123', 'test@example.com'),
       ('11111111-1111-1111-1111-111111111111', 'microsoft', 'ms456', 'test@example.com');

-- Test 17: get_user_profile includes OAuth providers
SELECT ok(
               'google' = ANY (SELECT UNNEST(oauth_providers) FROM get_user_profile('11111111-1111-1111-1111-111111111111')),
               'get_user_profile should include google OAuth provider'
       );

SELECT ok(
               'microsoft' = ANY (SELECT UNNEST(oauth_providers) FROM get_user_profile('11111111-1111-1111-1111-111111111111')),
               'get_user_profile should include microsoft OAuth provider'
       );

-- Cleanup
DELETE FROM oauth_providers WHERE user_id = '11111111-1111-1111-1111-111111111111';
DELETE FROM audit_logs WHERE user_id = '11111111-1111-1111-1111-111111111111';
DELETE FROM users WHERE id IN ('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222');

SELECT *
FROM finish();

ROLLBACK;
