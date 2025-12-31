-- Function: Register user with email and password
CREATE OR REPLACE FUNCTION register_user_with_email(
    p_email VARCHAR(255),
    p_password VARCHAR(255),
    p_first_name VARCHAR(100) DEFAULT NULL,
    p_last_name VARCHAR(100) DEFAULT NULL,
    p_username VARCHAR(50) DEFAULT NULL
)
    RETURNS TABLE
            (
                user_id            UUID,
                verification_token VARCHAR(255),
                verification_code  VARCHAR(10)
            )
AS
$$
DECLARE
    v_user_id       UUID;
    v_password_hash VARCHAR(255);
    v_token         VARCHAR(255);
    v_code          VARCHAR(10);
BEGIN
    -- Hash the password
    v_password_hash := crypt(p_password, gen_salt('bf', 10));

    -- Insert user
    INSERT INTO users (email, password_hash, first_name, last_name, username, status, email_verified)
    VALUES (p_email, v_password_hash, p_first_name, p_last_name, p_username, 'pending', FALSE)
    RETURNING id INTO v_user_id;

    -- Generate verification token and code
    v_token := encode(gen_random_bytes(32), 'hex');
    v_code := LPAD(FLOOR(random() * 1000000)::TEXT, 6, '0');

    -- Insert verification token
    INSERT INTO verification_tokens (user_id, token, code, type, expires_at)
    VALUES (v_user_id, v_token, v_code, 'email_verification', CURRENT_TIMESTAMP + INTERVAL '24 hours');

    -- Log the action
    INSERT INTO audit_logs (user_id, action, resource_type, resource_id)
    VALUES (v_user_id, 'user_registered', 'user', v_user_id);

    RETURN QUERY SELECT v_user_id, v_token, v_code;
END;
$$ LANGUAGE plpgsql;

-- Function: Register user with OAuth
CREATE OR REPLACE FUNCTION register_user_with_oauth(
    p_provider auth_provider,
    p_provider_user_id VARCHAR(255),
    p_email VARCHAR(255),
    p_first_name VARCHAR(100) DEFAULT NULL,
    p_last_name VARCHAR(100) DEFAULT NULL,
    p_access_token TEXT DEFAULT NULL,
    p_refresh_token TEXT DEFAULT NULL,
    p_token_expires_at TIMESTAMP WITH TIME ZONE DEFAULT NULL
) RETURNS UUID AS
$$
DECLARE
    v_user_id UUID;
BEGIN
    -- Check if OAuth provider already exists
    SELECT user_id
    INTO v_user_id
    FROM oauth_providers
    WHERE provider = p_provider
      AND provider_user_id = p_provider_user_id;

    IF v_user_id IS NOT NULL THEN
        -- Update existing OAuth record
        UPDATE oauth_providers
        SET access_token     = COALESCE(p_access_token, access_token),
            refresh_token    = COALESCE(p_refresh_token, refresh_token),
            token_expires_at = COALESCE(p_token_expires_at, token_expires_at),
            updated_at       = CURRENT_TIMESTAMP
        WHERE provider = p_provider
          AND provider_user_id = p_provider_user_id;

        -- Update last login
        UPDATE users SET last_login_at = CURRENT_TIMESTAMP WHERE id = v_user_id;

        RETURN v_user_id;
    END IF;

    -- Check if user exists with this email
    SELECT id INTO v_user_id FROM users WHERE email = p_email AND deleted_at IS NULL;

    IF v_user_id IS NULL THEN
        -- Create new user (OAuth users are automatically verified)
        INSERT INTO users (email, first_name, last_name, status, email_verified)
        VALUES (p_email, p_first_name, p_last_name, 'active', TRUE)
        RETURNING id INTO v_user_id;

        -- Log user registration
        INSERT INTO audit_logs (user_id, action, resource_type, resource_id, metadata)
        VALUES (v_user_id, 'user_registered_oauth', 'user', v_user_id, jsonb_build_object('provider', p_provider));
    END IF;

    -- Insert OAuth provider
    INSERT INTO oauth_providers (user_id, provider, provider_user_id, provider_email, access_token, refresh_token,
                                 token_expires_at)
    VALUES (v_user_id, p_provider, p_provider_user_id, p_email, p_access_token, p_refresh_token, p_token_expires_at);

    -- Update last login
    UPDATE users SET last_login_at = CURRENT_TIMESTAMP WHERE id = v_user_id;

    RETURN v_user_id;
END;
$$ LANGUAGE plpgsql;
