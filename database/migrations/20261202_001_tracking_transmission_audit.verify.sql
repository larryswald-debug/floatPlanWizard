SELECT CASE WHEN
  (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=DATABASE() AND table_name IN ('tracking_audit_requests','tracking_audit_items') AND engine='InnoDB')=2
  AND (SELECT COUNT(*) FROM information_schema.referential_constraints WHERE constraint_schema=DATABASE() AND constraint_name IN ('fk_taudit_member','fk_taudit_item_request') AND delete_rule='CASCADE')=2
  AND (SELECT COUNT(DISTINCT index_name) FROM information_schema.statistics WHERE table_schema=DATABASE() AND table_name='tracking_audit_requests')=9
  AND (SELECT GROUP_CONCAT(column_name ORDER BY seq_in_index) FROM information_schema.statistics WHERE table_schema=DATABASE() AND table_name='tracking_audit_items' AND index_name='uq_taudit_ordinal' AND non_unique=0)='request_id,item_ordinal'
  THEN 'PASS' ELSE 'STOP' END AS audit_schema;
