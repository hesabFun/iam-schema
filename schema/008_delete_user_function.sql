-- Function: Delete user account (soft delete)
CREATE OR REPLACE FUNCTION delete_user_account(
    p_user_id UUID
) RETURNS BOOLEAN AS
$$
BEGIN
    -- Check if user exists
    IF NOT EXISTS(SELECT 1 FROM users WHERE id = p_user_id AND deleted_at IS NULL) THEN
        RETURN FALSE;
    END IF;

    -- Soft delete user
    UPDATE users
    SET status     = 'deleted',
        deleted_at = CURRENT_TIMESTAMP,
        updated_at = CURRENT_TIMESTAMP
    WHERE id = p_user_id;

    -- Invalidate all tokens
    UPDATE verification_tokens
    SET used_at = CURRENT_TIMESTAMP
    WHERE user_id = p_user_id
      AND used_at IS NULL;

    -- Log the action (application should invalidate all JWTs for this user)
    INSERT INTO audit_logs (user_id, action, resource_type, resource_id, metadata)
    VALUES (p_user_id, 'account_deleted', 'user', p_user_id,
            jsonb_build_object('invalidate_tokens', true));

    RETURN TRUE;
END;
$$ LANGUAGE plpgsql;
