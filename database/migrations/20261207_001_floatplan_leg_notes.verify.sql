SELECT CASE WHEN
    (SELECT COUNT(*) FROM information_schema.tables
     WHERE table_schema=DATABASE() AND table_name='floatplan_leg_notes'
       AND engine='InnoDB' AND table_collation='utf8mb4_unicode_ci')=1
    AND (SELECT COUNT(*) FROM information_schema.columns
         WHERE table_schema=DATABASE() AND table_name='floatplan_leg_notes')=4
    AND (SELECT COUNT(*) FROM information_schema.columns
         WHERE table_schema=DATABASE() AND table_name='floatplan_leg_notes'
           AND ((column_name='id' AND column_key='PRI' AND extra='auto_increment')
             OR (column_name='floatplan_id' AND data_type='int' AND is_nullable='NO')
             OR (column_name='route_instance_leg_id' AND data_type='int' AND is_nullable='YES')
             OR (column_name='note_text' AND data_type='varchar' AND character_maximum_length=1000
                 AND character_set_name='utf8mb4' AND is_nullable='NO')))=4
    AND (SELECT GROUP_CONCAT(column_name ORDER BY seq_in_index)
         FROM information_schema.statistics WHERE table_schema=DATABASE()
           AND table_name='floatplan_leg_notes' AND index_name='uq_floatplan_leg_notes_plan_leg'
           AND non_unique=0)='floatplan_id,route_instance_leg_id'
    AND (SELECT COUNT(*) FROM information_schema.referential_constraints
         WHERE constraint_schema=DATABASE() AND table_name='floatplan_leg_notes'
           AND ((constraint_name='fk_floatplan_leg_notes_plan' AND referenced_table_name='floatplans' AND delete_rule='CASCADE')
             OR (constraint_name='fk_floatplan_leg_notes_leg' AND referenced_table_name='route_instance_legs' AND delete_rule='SET NULL')))=2
    THEN 'PASS' ELSE 'FAIL' END AS leg_notes_schema;
