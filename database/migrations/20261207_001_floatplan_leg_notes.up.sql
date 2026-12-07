-- Select the FPW database before running. Existing float plans need no backfill.
CREATE TABLE IF NOT EXISTS floatplan_leg_notes (
    id INT NOT NULL AUTO_INCREMENT,
    floatplan_id INT NOT NULL,
    route_instance_leg_id INT NULL,
    note_text VARCHAR(1000) NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_floatplan_leg_notes_plan_leg (floatplan_id, route_instance_leg_id),
    KEY ix_floatplan_leg_notes_leg (route_instance_leg_id),
    CONSTRAINT fk_floatplan_leg_notes_plan FOREIGN KEY (floatplan_id)
        REFERENCES floatplans (floatPlanId) ON DELETE CASCADE,
    CONSTRAINT fk_floatplan_leg_notes_leg FOREIGN KEY (route_instance_leg_id)
        REFERENCES route_instance_legs (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
