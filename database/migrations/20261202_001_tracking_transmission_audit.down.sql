-- Disable observation first. This removes only the diagnostic history.
DROP TABLE IF EXISTS tracking_audit_items;
DROP TABLE IF EXISTS tracking_audit_requests;
