-- Function: Verify email with token or code
CREATE OR REPLACE FUNCTION verify_email(
    p_token VARCHAR(255) DEFAULT NULL,
    p_code VARCHAR(10) DEFAULT NULL
) RETURNS BOOLEAN AS
$$
DECLARE
    v_user_id  UUID;
    v_token_id UUID;
BEGIN
    -- Find valid verification token
    SELECT vt.id, vt.user_id
    INTO v_token_id, v_user_id
    FROM verification_tokens vt
    WHERE vt.type = 'email_verification'
      AND vt.used_at IS NULL
      AND vt.expires_at > CURRENT_TIMESTAMP
      AND (vt.token = p_token OR vt.code = p_code)
    LIMIT 1;

    IF v_user_id IS NULL THEN
        RETURN FALSE;
    END IF;

    -- Mark token as used
    UPDATE verification_tokens
    SET used_at = CURRENT_TIMESTAMP
    WHERE id = v_token_id;

    -- Update user status
    UPDATE users
    SET email_verified = TRUE,
        status         = 'active',
        updated_at     = CURRENT_TIMESTAMP
    WHERE id = v_user_id;

    -- Log the action
    INSERT INTO audit_logs (user_id, action, resource_type, resource_id)
    VALUES (v_user_id, 'email_verified', 'user', v_user_id);

    RETURN TRUE;
END;
$$ LANGUAGE plpgsql;
