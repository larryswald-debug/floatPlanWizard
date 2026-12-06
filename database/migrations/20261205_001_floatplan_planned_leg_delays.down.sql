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

-- Only remove an unused column; never discard recorded captain delays.
SET @fpw_delay_used=1;
SET @fpw_delay_probe=IF(@fpw_delay_base=1 AND @fpw_delay_valid=1,
  'SELECT EXISTS(SELECT 1 FROM floatplans WHERE planned_leg_delays_json IS NOT NULL) INTO @fpw_delay_used','DO 0');
PREPARE fpw_delay_stmt FROM @fpw_delay_probe;
EXECUTE fpw_delay_stmt;
DEALLOCATE PREPARE fpw_delay_stmt;
SET @fpw_delay_ddl=IF(@fpw_delay_base=1 AND @fpw_delay_valid=1 AND @fpw_delay_used=0,
  'ALTER TABLE floatplans DROP COLUMN planned_leg_delays_json','DO 0');
PREPARE fpw_delay_stmt FROM @fpw_delay_ddl;
EXECUTE fpw_delay_stmt;
DEALLOCATE PREPARE fpw_delay_stmt;
SELECT DATABASE() AS selected_database,
  IF(@fpw_delay_base=1 AND (@fpw_delay_exists=0 OR (@fpw_delay_valid=1 AND @fpw_delay_used=0)),'PASS','FAIL') AS rollback_status;
