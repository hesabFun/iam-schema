-- Function: Update user profile
CREATE OR REPLACE FUNCTION update_user_profile(
    p_user_id UUID,
    p_first_name VARCHAR(100) DEFAULT NULL,
    p_last_name VARCHAR(100) DEFAULT NULL,
    p_username VARCHAR(50) DEFAULT NULL,
    p_profile_image_url TEXT DEFAULT NULL
) RETURNS BOOLEAN AS
$$
DECLARE
    v_changes JSONB := '{}'::JSONB;
BEGIN
    -- Check if user exists
    IF NOT EXISTS(SELECT 1 FROM users WHERE id = p_user_id AND deleted_at IS NULL) THEN
        RETURN FALSE;
    END IF;

    -- Build update dynamically and track changes
    IF p_first_name IS NOT NULL THEN
        UPDATE users SET first_name = p_first_name WHERE id = p_user_id;
        v_changes := v_changes || jsonb_build_object('first_name', p_first_name);
    END IF;

    IF p_last_name IS NOT NULL THEN
        UPDATE users SET last_name = p_last_name WHERE id = p_user_id;
        v_changes := v_changes || jsonb_build_object('last_name', p_last_name);
    END IF;

    IF p_username IS NOT NULL THEN
        UPDATE users SET username = p_username WHERE id = p_user_id;
        v_changes := v_changes || jsonb_build_object('username', p_username);
    END IF;

    IF p_profile_image_url IS NOT NULL THEN
        UPDATE users SET profile_image_url = p_profile_image_url WHERE id = p_user_id;
        v_changes := v_changes || jsonb_build_object('profile_image_url', p_profile_image_url);
    END IF;

    -- Update timestamp
    UPDATE users SET updated_at = CURRENT_TIMESTAMP WHERE id = p_user_id;

    -- Log the action
    INSERT INTO audit_logs (user_id, action, resource_type, resource_id, metadata)
    VALUES (p_user_id, 'profile_updated', 'user', p_user_id, v_changes);

    RETURN TRUE;
END;
$$ LANGUAGE plpgsql;

-- Function: Get user profile
CREATE OR REPLACE FUNCTION get_user_profile(
    p_user_id UUID
)
    RETURNS TABLE
            (
                id                UUID,
                email             VARCHAR(255),
                username          VARCHAR(50),
                first_name        VARCHAR(100),
                last_name         VARCHAR(100),
                profile_image_url TEXT,
                status            user_status,
                email_verified    BOOLEAN,
                created_at        TIMESTAMP WITH TIME ZONE,
                last_login_at     TIMESTAMP WITH TIME ZONE,
                oauth_providers   TEXT[]
            )
AS
$$
BEGIN
    RETURN QUERY
        SELECT u.id,
               u.email,
               u.username,
               u.first_name,
               u.last_name,
               u.profile_image_url,
               u.status,
               u.email_verified,
               u.created_at,
               u.last_login_at,
               ARRAY_AGG(DISTINCT op.provider::TEXT) FILTER (WHERE op.provider IS NOT NULL) AS oauth_providers
        FROM users u
                 LEFT JOIN oauth_providers op ON u.id = op.user_id
        WHERE u.id = p_user_id
          AND u.deleted_at IS NULL
        GROUP BY u.id;
END;
$$ LANGUAGE plpgsql;