-- Run with FPW explicitly selected.
SELECT COUNT(*) INTO @fpw_delay_base FROM information_schema.columns
WHERE BINARY DATABASE() IN ('FPW','fpw') AND table_schema=BINARY DATABASE()
  AND table_name='floatplans' AND column_name='floatPlanId';
SELECT COUNT(*), COALESCE(SUM(is_nullable='YES' AND (data_type='json' OR
  (LOCATE('MariaDB',VERSION())>0 AND data_type='longtext' AND EXISTS (
    SELECT 1 FROM information_schema.check_constraints c
    WHERE c.constraint_schema=BINARY DATABASE() AND c.constraint_name='planned_leg_delays_json'
      AND LOWER(c.check_clause) LIKE '%json_valid%planned_leg_delays_json%')))),0)
INTO @fpw_delay_exists,@fpw_delay_valid FROM information_schema.columns
WHERE table_schema=BINARY DATABASE() AND table_name='floatplans' AND column_name='planned_leg_delays_json';

SELECT DATABASE() AS selected_database,
  IF(@fpw_delay_base=1 AND @fpw_delay_valid=1,'PASS','FAIL') AS verify_status;
