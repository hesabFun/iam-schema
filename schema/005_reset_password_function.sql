-- Function: Request password reset
CREATE OR REPLACE FUNCTION request_password_reset(
    p_email VARCHAR(255)
)
    RETURNS TABLE
            (
                user_id     UUID,
                reset_token VARCHAR(255),
                reset_code  VARCHAR(10)
            )
AS
$$
DECLARE
    v_user_id UUID;
    v_token   VARCHAR(255);
    v_code    VARCHAR(10);
BEGIN
    -- Get user ID
    SELECT id INTO v_user_id FROM users WHERE email = p_email AND deleted_at IS NULL;

    IF v_user_id IS NULL THEN
        -- Don't reveal if email exists
        RETURN QUERY SELECT NULL::UUID, NULL::VARCHAR(255), NULL::VARCHAR(10);
        RETURN;
    END IF;

    -- Invalidate old password reset tokens
    UPDATE verification_tokens
    SET used_at = CURRENT_TIMESTAMP
    WHERE verification_tokens.user_id = v_user_id
      AND type = 'password_reset'
      AND used_at IS NULL;

    -- Generate reset token and code
    v_token := encode(gen_random_bytes(32), 'hex');
    v_code := LPAD(FLOOR(random() * 1000000)::TEXT, 6, '0');

    -- Insert reset token
    INSERT INTO verification_tokens (user_id, token, code, type, expires_at)
    VALUES (v_user_id, v_token, v_code, 'password_reset', CURRENT_TIMESTAMP + INTERVAL '1 hour');

    -- Log the action
    INSERT INTO audit_logs (user_id, action, resource_type, resource_id)
    VALUES (v_user_id, 'password_reset_requested', 'user', v_user_id);

    RETURN QUERY SELECT v_user_id, v_token, v_code;
END;
$$ LANGUAGE plpgsql;

-- Function: Reset password with token
CREATE OR REPLACE FUNCTION reset_password(
    p_token VARCHAR(255),
    p_new_password VARCHAR(255)
) RETURNS BOOLEAN AS
$$
DECLARE
    v_user_id           UUID;
    v_token_id          UUID;
    v_new_password_hash VARCHAR(255);
BEGIN
    -- Find valid reset token
    SELECT vt.id, vt.user_id
    INTO v_token_id, v_user_id
    FROM verification_tokens vt
    WHERE vt.type = 'password_reset'
      AND vt.token = p_token
      AND vt.used_at IS NULL
      AND vt.expires_at > CURRENT_TIMESTAMP
    LIMIT 1;

    IF v_user_id IS NULL THEN
        RETURN FALSE;
    END IF;

    -- Hash new password
    v_new_password_hash := crypt(p_new_password, gen_salt('bf', 10));

    -- Save old password to history
    INSERT INTO password_history (user_id, password_hash)
    SELECT id, password_hash
    FROM users
    WHERE id = v_user_id
      AND password_hash IS NOT NULL;

    -- Update user password
    UPDATE users
    SET password_hash = v_new_password_hash,
        updated_at    = CURRENT_TIMESTAMP
    WHERE id = v_user_id;

    -- Mark token as used
    UPDATE verification_tokens
    SET used_at = CURRENT_TIMESTAMP
    WHERE id = v_token_id;

    -- Log the action (application should invalidate all JWTs for this user)
    INSERT INTO audit_logs (user_id, action, resource_type, resource_id, metadata)
    VALUES (v_user_id, 'password_reset_completed', 'user', v_user_id,
            jsonb_build_object('invalidate_tokens', true));

    RETURN TRUE;
END;
$$ LANGUAGE plpgsql;
