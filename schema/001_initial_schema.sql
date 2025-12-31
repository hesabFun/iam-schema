-- IAM Core Database Schema
-- Version: 001
-- Description: Initial schema for Identity & Access Management system

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- Create custom types
CREATE TYPE auth_provider AS ENUM ('email', 'google', 'microsoft');
CREATE TYPE verification_type AS ENUM ('email_verification', 'password_reset', 'email_change');
CREATE TYPE user_status AS ENUM ('pending', 'active', 'suspended', 'deleted');

-- Users table: Core user information
CREATE TABLE users
(
    id                UUID PRIMARY KEY      DEFAULT gen_random_uuid(),
    email             VARCHAR(255) NOT NULL UNIQUE,
    username          VARCHAR(20) UNIQUE,
    password_hash     VARCHAR(255),
    first_name        VARCHAR(30),
    last_name         VARCHAR(30),
    profile_image_url TEXT,
    status            user_status  NOT NULL DEFAULT 'pending',
    email_verified    BOOLEAN      NOT NULL DEFAULT FALSE,
    created_at        TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at        TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    deleted_at        TIMESTAMPTZ,
    last_login_at     TIMESTAMPTZ,
    CONSTRAINT username_length CHECK (username IS NULL OR length(username) >= 5),
    CONSTRAINT email_format CHECK (email ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$')
);

-- OAuth providers table: Store OAuth authentication data
CREATE TABLE oauth_providers
(
    id               UUID PRIMARY KEY       DEFAULT gen_random_uuid(),
    user_id          UUID          NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    provider         auth_provider NOT NULL,
    provider_user_id VARCHAR(255)  NOT NULL,
    provider_email   VARCHAR(255),
    access_token     TEXT,
    refresh_token    TEXT,
    token_expires_at TIMESTAMPTZ,
    created_at       TIMESTAMPTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at       TIMESTAMPTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (provider, provider_user_id),
    UNIQUE (user_id, provider)
);

-- Verification tokens table: Handle email verification, password reset, email change
CREATE TABLE verification_tokens
(
    id         UUID PRIMARY KEY           DEFAULT gen_random_uuid(),
    user_id    UUID              NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    token      VARCHAR(255)      NOT NULL UNIQUE,
    code       VARCHAR(10)       NOT NULL,
    type       verification_type NOT NULL,
    new_email  VARCHAR(255),
    expires_at TIMESTAMPTZ       NOT NULL,
    used_at    TIMESTAMPTZ,
    created_at TIMESTAMPTZ       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT new_email_format CHECK (new_email IS NULL OR
                                       new_email ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$')
);

-- JWT token blacklist table: Track invalidated JWT tokens (for logout, password reset, etc.)
CREATE TABLE jwt_blacklist
(
    id         UUID PRIMARY KEY      DEFAULT gen_random_uuid(),
    user_id    UUID         NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    jti        VARCHAR(255) NOT NULL UNIQUE,
    token_type VARCHAR(50)  NOT NULL DEFAULT 'access',
    reason     VARCHAR(100),
    expires_at TIMESTAMPTZ  NOT NULL,
    created_at TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Audit log table: Track all important user actions
CREATE TABLE audit_logs
(
    id            UUID PRIMARY KEY      DEFAULT gen_random_uuid(),
    user_id       UUID         REFERENCES users (id) ON DELETE SET NULL,
    action        VARCHAR(100) NOT NULL,
    resource_type VARCHAR(50),
    resource_id   UUID,
    ip_address    INET,
    user_agent    TEXT,
    metadata      JSONB,
    created_at    TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Password history table: Prevent password reuse
CREATE TABLE password_history
(
    id            UUID PRIMARY KEY      DEFAULT gen_random_uuid(),
    user_id       UUID         NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    password_hash VARCHAR(255) NOT NULL,
    created_at    TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Create indexes for performance
CREATE INDEX idx_users_email ON users(email) WHERE deleted_at IS NULL;
CREATE INDEX idx_users_username ON users(username) WHERE deleted_at IS NULL;
CREATE INDEX idx_users_status ON users(status);
CREATE INDEX idx_users_created_at ON users(created_at);

CREATE INDEX idx_oauth_providers_user_id ON oauth_providers(user_id);
CREATE INDEX idx_oauth_providers_provider ON oauth_providers(provider, provider_user_id);

CREATE INDEX idx_verification_tokens_token ON verification_tokens(token);
CREATE INDEX idx_verification_tokens_user_id ON verification_tokens(user_id);
CREATE INDEX idx_verification_tokens_expires_at ON verification_tokens(expires_at);
CREATE INDEX idx_verification_tokens_type ON verification_tokens(type);

CREATE INDEX idx_jwt_blacklist_user_id ON jwt_blacklist(user_id);
CREATE INDEX idx_jwt_blacklist_jti ON jwt_blacklist(jti);
CREATE INDEX idx_jwt_blacklist_expires_at ON jwt_blacklist(expires_at);

CREATE INDEX idx_audit_logs_user_id ON audit_logs(user_id);
CREATE INDEX idx_audit_logs_created_at ON audit_logs(created_at);
CREATE INDEX idx_audit_logs_action ON audit_logs(action);

CREATE INDEX idx_password_history_user_id ON password_history(user_id);

-- Create updated_at trigger function
CREATE OR REPLACE FUNCTION update_updated_at_column()
    RETURNS TRIGGER AS
$$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Apply updated_at triggers
CREATE TRIGGER update_users_updated_at BEFORE UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_oauth_providers_updated_at BEFORE UPDATE ON oauth_providers
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Comment on tables and columns for documentation
COMMENT ON TABLE users IS 'Core user accounts and profiles';
COMMENT ON TABLE oauth_providers IS 'OAuth provider authentication data';
COMMENT ON TABLE verification_tokens IS 'Tokens for email verification, password reset, and email changes';
COMMENT ON TABLE jwt_blacklist IS 'Blacklist for invalidated JWT tokens (logout, password reset, account deletion)';
COMMENT ON TABLE audit_logs IS 'Audit trail of user actions and system events';
COMMENT ON TABLE password_history IS 'Historical password hashes to prevent reuse';

COMMENT ON COLUMN users.status IS 'User account status: pending (unverified), active, suspended, or deleted';
COMMENT ON COLUMN users.email_verified IS 'Whether the user has verified their email address';
COMMENT ON COLUMN users.deleted_at IS 'Soft delete timestamp for user accounts';
