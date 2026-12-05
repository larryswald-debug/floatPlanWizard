SELECT DATABASE() AS selected_database, VERSION() AS server_version,
  CASE WHEN EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema=DATABASE() AND table_name='users' AND engine='InnoDB')
    AND EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema=DATABASE() AND table_name='users'
      AND column_name='userId' AND column_type='int' AND column_key='PRI')
    AND NOT EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema=DATABASE() AND table_name IN ('tracking_audit_requests','tracking_audit_items'))
  THEN 'PASS' ELSE 'STOP' END AS preflight;
