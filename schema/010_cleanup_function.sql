-- Function: Cleanup expired data
CREATE OR REPLACE FUNCTION cleanup_expired_data()
    RETURNS INTEGER AS
$$
DECLARE
    v_deleted_count INTEGER := 0;
    v_row_count     INTEGER;
BEGIN
    -- Delete expired verification tokens
    DELETE
    FROM verification_tokens
    WHERE expires_at < CURRENT_TIMESTAMP - INTERVAL '7 days';

    GET DIAGNOSTICS v_row_count := ROW_COUNT;
    v_deleted_count := v_deleted_count + v_row_count;

    -- Delete expired JWT blacklist entries
    DELETE
    FROM jwt_blacklist
    WHERE expires_at < CURRENT_TIMESTAMP;

    GET DIAGNOSTICS v_row_count := ROW_COUNT;
    v_deleted_count := v_deleted_count + v_row_count;

    -- Delete old audit logs (keep for 1 year)
    DELETE
    FROM audit_logs
    WHERE created_at < CURRENT_TIMESTAMP - INTERVAL '1 year';

    GET DIAGNOSTICS v_row_count := ROW_COUNT;
    v_deleted_count := v_deleted_count + v_row_count;

    RETURN v_deleted_count;
END;
$$ LANGUAGE plpgsql;
