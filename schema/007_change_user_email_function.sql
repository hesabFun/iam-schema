-- Function: Request email change
CREATE OR REPLACE FUNCTION request_email_change(
    p_user_id UUID,
    p_new_email VARCHAR(255)
)
    RETURNS TABLE
            (
                change_token VARCHAR(255),
                change_code  VARCHAR(10)
            )
AS
$$
DECLARE
    v_token VARCHAR(255);
    v_code  VARCHAR(10);
BEGIN
    -- Check if user exists
    IF NOT EXISTS(SELECT 1 FROM users WHERE id = p_user_id AND deleted_at IS NULL) THEN
        RETURN QUERY SELECT NULL::VARCHAR(255), NULL::VARCHAR(10);
        RETURN;
    END IF;

    -- Check if new email is already in use
    IF EXISTS(SELECT 1 FROM users WHERE email = p_new_email AND deleted_at IS NULL) THEN
        RAISE EXCEPTION 'Email already in use';
    END IF;

    -- Invalidate old email change tokens
    UPDATE verification_tokens
    SET used_at = CURRENT_TIMESTAMP
    WHERE user_id = p_user_id
      AND type = 'email_change'
      AND used_at IS NULL;

    -- Generate token and code
    v_token := encode(gen_random_bytes(32), 'hex');
    v_code := LPAD(FLOOR(random() * 1000000)::TEXT, 6, '0');

    -- Insert verification token
    INSERT INTO verification_tokens (user_id, token, code, type, new_email, expires_at)
    VALUES (p_user_id, v_token, v_code, 'email_change', p_new_email, CURRENT_TIMESTAMP + INTERVAL '24 hours');

    -- Log the action
    INSERT INTO audit_logs (user_id, action, resource_type, resource_id, metadata)
    VALUES (p_user_id, 'email_change_requested', 'user', p_user_id, jsonb_build_object('new_email', p_new_email));

    RETURN QUERY SELECT v_token, v_code;
END;
$$ LANGUAGE plpgsql;

-- Function: Verify email change
CREATE OR REPLACE FUNCTION verify_email_change(
    p_token VARCHAR(255)
) RETURNS BOOLEAN AS
$$
DECLARE
    v_user_id   UUID;
    v_new_email VARCHAR(255);
    v_token_id  UUID;
    v_old_email VARCHAR(255);
BEGIN
    -- Find valid email change token
    SELECT vt.id, vt.user_id, vt.new_email
    INTO v_token_id, v_user_id, v_new_email
    FROM verification_tokens vt
    WHERE vt.type = 'email_change'
      AND vt.token = p_token
      AND vt.used_at IS NULL
      AND vt.expires_at > CURRENT_TIMESTAMP
    LIMIT 1;

    IF v_user_id IS NULL THEN
        RETURN FALSE;
    END IF;

    -- Check if new email is already in use
    IF EXISTS(SELECT 1 FROM users WHERE email = v_new_email AND id != v_user_id AND deleted_at IS NULL) THEN
        RETURN FALSE;
    END IF;

    -- Get old email for logging
    SELECT email INTO v_old_email FROM users WHERE id = v_user_id;

    -- Update email
    UPDATE users
    SET email      = v_new_email,
        updated_at = CURRENT_TIMESTAMP
    WHERE id = v_user_id;

    -- Mark token as used
    UPDATE verification_tokens
    SET used_at = CURRENT_TIMESTAMP
    WHERE id = v_token_id;

    -- Log the action
    INSERT INTO audit_logs (user_id, action, resource_type, resource_id, metadata)
    VALUES (v_user_id, 'email_changed', 'user', v_user_id,
            jsonb_build_object('old_email', v_old_email, 'new_email', v_new_email));

    RETURN TRUE;
END;
$$ LANGUAGE plpgsql;
