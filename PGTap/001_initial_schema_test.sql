-- IAM Schema Tests
-- Testing database schema structure

BEGIN;

SELECT plan(54);

-- Test extensions
SELECT has_extension('pgcrypto', 'pgcrypto extension should exist');

-- Test custom types
SELECT has_type('auth_provider', 'auth_provider type should exist');
SELECT has_type('verification_type', 'verification_type type should exist');
SELECT has_type('user_status', 'user_status type should exist');

-- Test tables existence
SELECT has_table('users', 'users table should exist');
SELECT has_table('oauth_providers', 'oauth_providers table should exist');
SELECT has_table('verification_tokens', 'verification_tokens table should exist');
SELECT has_table('jwt_blacklist', 'jwt_blacklist table should exist');
SELECT has_table('audit_logs', 'audit_logs table should exist');
SELECT has_table('password_history', 'password_history table should exist');

-- Test users table columns
SELECT has_column('users', 'id', 'users should have id column');
SELECT has_column('users', 'email', 'users should have email column');
SELECT has_column('users', 'username', 'users should have username column');
SELECT has_column('users', 'password_hash', 'users should have password_hash column');
SELECT has_column('users', 'first_name', 'users should have first_name column');
SELECT has_column('users', 'last_name', 'users should have last_name column');
SELECT has_column('users', 'profile_image_url', 'users should have profile_image_url column');
SELECT has_column('users', 'status', 'users should have status column');
SELECT has_column('users', 'email_verified', 'users should have email_verified column');
SELECT has_column('users', 'created_at', 'users should have created_at column');
SELECT has_column('users', 'updated_at', 'users should have updated_at column');
SELECT has_column('users', 'deleted_at', 'users should have deleted_at column');
SELECT has_column('users', 'last_login_at', 'users should have last_login_at column');

-- Test users table constraints
SELECT col_is_pk('users', 'id', 'users.id should be primary key');
SELECT col_is_unique('users', 'email', 'users.email should be unique');
SELECT col_not_null('users', 'email', 'users.email should not be null');
SELECT col_not_null('users', 'status', 'users.status should not be null');
SELECT col_not_null('users', 'email_verified', 'users.email_verified should not be null');

-- Test oauth_providers table columns
SELECT has_column('oauth_providers', 'id', 'oauth_providers should have id column');
SELECT has_column('oauth_providers', 'user_id', 'oauth_providers should have user_id column');
SELECT has_column('oauth_providers', 'provider', 'oauth_providers should have provider column');
SELECT has_column('oauth_providers', 'provider_user_id', 'oauth_providers should have provider_user_id column');
SELECT col_is_fk('oauth_providers', 'user_id', 'oauth_providers.user_id should be foreign key');

-- Test verification_tokens table columns
SELECT has_column('verification_tokens', 'id', 'verification_tokens should have id column');
SELECT has_column('verification_tokens', 'user_id', 'verification_tokens should have user_id column');
SELECT has_column('verification_tokens', 'token', 'verification_tokens should have token column');
SELECT has_column('verification_tokens', 'code', 'verification_tokens should have code column');
SELECT has_column('verification_tokens', 'type', 'verification_tokens should have type column');
SELECT has_column('verification_tokens', 'new_email', 'verification_tokens should have new_email column');
SELECT has_column('verification_tokens', 'expires_at', 'verification_tokens should have expires_at column');
SELECT has_column('verification_tokens', 'used_at', 'verification_tokens should have used_at column');
SELECT col_is_unique('verification_tokens', 'token', 'verification_tokens.token should be unique');

-- Test jwt_blacklist table columns
SELECT has_column('jwt_blacklist', 'id', 'jwt_blacklist should have id column');
SELECT has_column('jwt_blacklist', 'user_id', 'jwt_blacklist should have user_id column');
SELECT has_column('jwt_blacklist', 'jti', 'jwt_blacklist should have jti column');
SELECT has_column('jwt_blacklist', 'token_type', 'jwt_blacklist should have token_type column');
SELECT has_column('jwt_blacklist', 'expires_at', 'jwt_blacklist should have expires_at column');
SELECT col_is_unique('jwt_blacklist', 'jti', 'jwt_blacklist.jti should be unique');

-- Test indexes
SELECT has_index('users', 'idx_users_email', 'users should have email index');
SELECT has_index('users', 'idx_users_username', 'users should have username index');
SELECT has_index('oauth_providers', 'idx_oauth_providers_user_id', 'oauth_providers should have user_id index');
SELECT has_index('verification_tokens', 'idx_verification_tokens_token', 'verification_tokens should have token index');
SELECT has_index('jwt_blacklist', 'idx_jwt_blacklist_jti', 'jwt_blacklist should have jti index');

-- Test triggers
SELECT has_trigger('users', 'update_users_updated_at', 'users should have updated_at trigger');

SELECT * FROM finish();
ROLLBACK;
