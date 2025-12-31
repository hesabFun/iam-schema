BEGIN;

SELECT plan(10);

-- Test 1: Function exists
SELECT has_function(
    'delete_user_account',
    ARRAY['uuid'],
    'Function delete_user_account(uuid) should exist'
);

-- Test 2: Function returns boolean
SELECT function_returns(
    'delete_user_account',
    ARRAY['uuid'],
    'boolean',
    'Function should return boolean'
);

-- Setup test data
INSERT INTO users (id, email, username, password_hash, status)
VALUES
    ('11111111-1111-1111-1111-111111111111', 'delete1@test.com', 'deleteuser1', 'hash1', 'active'),
    ('22222222-2222-2222-2222-222222222222', 'delete2@test.com', 'deleteuser2', 'hash2', 'active');

INSERT INTO verification_tokens (id, user_id, token, code, type, expires_at)
VALUES
    ('33333333-3333-3333-3333-333333333333', '11111111-1111-1111-1111-111111111111', 'token1', '123456', 'email_verification', CURRENT_TIMESTAMP + INTERVAL '1 hour'),
    ('44444444-4444-4444-4444-444444444444', '11111111-1111-1111-1111-111111111111', 'token2', '654321', 'password_reset', CURRENT_TIMESTAMP + INTERVAL '1 hour');

-- Test 3: Successfully delete existing user
SELECT is(
    delete_user_account('11111111-1111-1111-1111-111111111111'),
    true,
    'Should return true when deleting existing user'
);

-- Test 4: User status is set to deleted
SELECT is(
    (SELECT status FROM users WHERE id = '11111111-1111-1111-1111-111111111111'),
    'deleted'::user_status,
    'User status should be set to deleted'
);

-- Test 5: User deleted_at is set
SELECT isnt(
    (SELECT deleted_at FROM users WHERE id = '11111111-1111-1111-1111-111111111111'),
    NULL,
    'User deleted_at should be set'
);

-- Test 6: User updated_at is set
SELECT isnt(
    (SELECT updated_at FROM users WHERE id = '11111111-1111-1111-1111-111111111111'),
    NULL,
    'User updated_at should be set'
);

-- Test 7: All verification tokens are invalidated
SELECT is(
    (SELECT COUNT(*) FROM verification_tokens
     WHERE user_id = '11111111-1111-1111-1111-111111111111'
     AND used_at IS NULL),
    0::bigint,
    'All verification tokens should be invalidated'
);

-- Test 8: Audit log entry is created
SELECT is(
    (SELECT COUNT(*) FROM audit_logs
     WHERE user_id = '11111111-1111-1111-1111-111111111111'
     AND action = 'account_deleted'
     AND resource_type = 'user'
     AND resource_id = '11111111-1111-1111-1111-111111111111'),
    1::bigint,
    'Audit log entry should be created'
);

-- Test 9: Audit log metadata contains invalidate_tokens flag
SELECT is(
    (SELECT metadata->>'invalidate_tokens' FROM audit_logs
     WHERE user_id = '11111111-1111-1111-1111-111111111111'
     AND action = 'account_deleted'),
    'true',
    'Audit log metadata should contain invalidate_tokens flag'
);

-- Test 10: Return false for non-existent user
SELECT is(
    delete_user_account('99999999-9999-9999-9999-999999999999'),
    false,
    'Should return false when user does not exist'
);

-- Cleanup
DELETE FROM audit_logs WHERE user_id IN ('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222');
DELETE FROM verification_tokens WHERE user_id IN ('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222');
DELETE FROM users WHERE id IN ('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222');

SELECT * FROM finish();

ROLLBACK;
