-- Function: Blacklist a JWT token
CREATE OR REPLACE FUNCTION blacklist_jwt_token(
    p_user_id UUID,
    p_jti VARCHAR(255),
    p_expires_at TIMESTAMP WITH TIME ZONE,
    p_token_type VARCHAR(50) DEFAULT 'access',
    p_reason VARCHAR(100) DEFAULT NULL
) RETURNS BOOLEAN AS
$$
BEGIN
    -- Insert token into blacklist
    INSERT INTO jwt_blacklist (user_id, jti, token_type, reason, expires_at)
    VALUES (p_user_id, p_jti, p_token_type, p_reason, p_expires_at)
    ON CONFLICT (jti) DO NOTHING;

    RETURN TRUE;
END;
$$ LANGUAGE plpgsql;

-- Function: Check if JWT token is blacklisted
CREATE OR REPLACE FUNCTION is_jwt_blacklisted(
    p_jti VARCHAR(255)
) RETURNS BOOLEAN AS
$$
BEGIN
    RETURN EXISTS(SELECT 1
                  FROM jwt_blacklist
                  WHERE jti = p_jti
                    AND expires_at > CURRENT_TIMESTAMP);
END;
$$ LANGUAGE plpgsql;

-- Function: Blacklist all user tokens (for logout all devices)
CREATE OR REPLACE FUNCTION blacklist_all_user_tokens(
    p_user_id UUID,
    p_reason VARCHAR(100) DEFAULT 'logout_all'
) RETURNS INTEGER AS
$$
BEGIN
    -- This function marks a timestamp for when all tokens should be invalidated
    -- Application should check user's updated_at or a dedicated field against JWT iat claim
    UPDATE users
    SET updated_at = CURRENT_TIMESTAMP
    WHERE id = p_user_id;

    -- Log the action
    INSERT INTO audit_logs (user_id, action, metadata)
    VALUES (p_user_id, 'logout_all_devices', jsonb_build_object('reason', p_reason));

    RETURN 1;
END;
$$ LANGUAGE plpgsql;
