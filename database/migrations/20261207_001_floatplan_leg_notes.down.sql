-- Revert the application first. Refuse to discard any recorded notes.
SET @fpw_leg_notes_exists = (SELECT COUNT(*) FROM information_schema.tables
    WHERE table_schema=DATABASE() AND table_name='floatplan_leg_notes');
SET @fpw_leg_notes_used = 0;
SET @fpw_leg_notes_sql = IF(@fpw_leg_notes_exists=1,
    'SELECT EXISTS(SELECT 1 FROM floatplan_leg_notes) INTO @fpw_leg_notes_used','DO 0');
PREPARE fpw_leg_notes_stmt FROM @fpw_leg_notes_sql;
EXECUTE fpw_leg_notes_stmt;
DEALLOCATE PREPARE fpw_leg_notes_stmt;
SET @fpw_leg_notes_sql = IF(@fpw_leg_notes_exists=1 AND @fpw_leg_notes_used=0,
    'DROP TABLE floatplan_leg_notes','DO 0');
PREPARE fpw_leg_notes_stmt FROM @fpw_leg_notes_sql;
EXECUTE fpw_leg_notes_stmt;
DEALLOCATE PREPARE fpw_leg_notes_stmt;
SELECT IF(@fpw_leg_notes_used=0,'PASS','STOP: notes exist') AS rollback_status;
