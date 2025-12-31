-- Function: Authenticate user with email and password
CREATE OR REPLACE FUNCTION authenticate_user(
    p_email VARCHAR(255),
    p_password VARCHAR(255)
)
    RETURNS TABLE
            (
                user_id UUID,
                success BOOLEAN,
                message TEXT
            )
AS
$$
DECLARE
    v_user_id        UUID;
    v_password_hash  VARCHAR(255);
    v_status         user_status;
    v_email_verified BOOLEAN;
BEGIN
    -- Get user data
    SELECT id, password_hash, status, email_verified
    INTO v_user_id, v_password_hash, v_status, v_email_verified
    FROM users
    WHERE email = p_email
      AND deleted_at IS NULL;

    -- Check if user exists
    IF v_user_id IS NULL THEN
        RETURN QUERY SELECT NULL::UUID, FALSE, 'Invalid email or password';
        RETURN;
    END IF;

    -- Check if user has password (might be OAuth-only)
    IF v_password_hash IS NULL THEN
        RETURN QUERY SELECT NULL::UUID, FALSE, 'Please use OAuth to login';
        RETURN;
    END IF;

    -- Verify password
    IF v_password_hash != crypt(p_password, v_password_hash) THEN
        -- Log failed login attempt
        INSERT INTO audit_logs (user_id, action, resource_type, resource_id, metadata)
        VALUES (v_user_id, 'login_failed', 'user', v_user_id, jsonb_build_object('reason', 'invalid_password'));

        RETURN QUERY SELECT NULL::UUID, FALSE, 'Invalid email or password';
        RETURN;
    END IF;

    -- Check account status
    IF v_status = 'suspended' THEN
        RETURN QUERY SELECT NULL::UUID, FALSE, 'Account is suspended';
        RETURN;
    END IF;

    IF v_status = 'deleted' THEN
        RETURN QUERY SELECT NULL::UUID, FALSE, 'Account not found';
        RETURN;
    END IF;

    IF NOT v_email_verified THEN
        RETURN QUERY SELECT v_user_id, FALSE, 'Email not verified';
        RETURN;
    END IF;

    -- Update last login
    UPDATE users SET last_login_at = CURRENT_TIMESTAMP WHERE id = v_user_id;

    -- Log successful login
    INSERT INTO audit_logs (user_id, action, resource_type, resource_id)
    VALUES (v_user_id, 'login_success', 'user', v_user_id);

    RETURN QUERY SELECT v_user_id, TRUE, 'Authentication successful';
END;
$$ LANGUAGE plpgsql;
