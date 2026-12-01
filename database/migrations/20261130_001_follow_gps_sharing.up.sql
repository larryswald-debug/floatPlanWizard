-- Run on the selected FPW database with a client that stops on the first error.
SET @gps_ready = LOWER(DATABASE())='fpw' AND @@SESSION.foreign_key_checks=1
  AND (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=DATABASE() AND engine='InnoDB'
       AND table_name IN ('users','floatplans','route_instances','voyage_streams','companion_devices',
       'companion_tracking_sessions','companion_location_samples','floatplan_companion_events','floatplan_events'))=9
  AND (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=DATABASE() AND table_name IN ('follow_gps_trip_preferences','follow_gps_sharing_periods','follow_gps_consent_receipts','follow_gps_position_sources'))=0;
SELECT IF(@gps_ready,'PASS','FAIL') AS gps_preflight;
SET @gps_guard=IF(@gps_ready,'SELECT 1 AS prerequisites_ok','SELECT GPS_01_PREFLIGHT_FAILED');
PREPARE gps_guard FROM @gps_guard;
EXECUTE gps_guard;
DEALLOCATE PREPARE gps_guard;

CREATE TABLE follow_gps_trip_preferences (
  floatplan_id INT NOT NULL PRIMARY KEY,
  user_id INT NOT NULL,
  enabled BOOLEAN NOT NULL DEFAULT TRUE,
  revision BIGINT UNSIGNED NOT NULL DEFAULT 0,
  FOREIGN KEY (floatplan_id) REFERENCES floatplans(floatPlanId) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(userId) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE follow_gps_sharing_periods (
  id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
  floatplan_id INT NOT NULL,
  stream_id INT NULL,
  route_instance_id INT NULL,
  opened_at_utc DATETIME(3) NOT NULL,
  closed_at_utc DATETIME(3) NULL,
  last_checked_at_utc DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  open_trip_id INT GENERATED ALWAYS AS (IF(closed_at_utc IS NULL,floatplan_id,NULL)) VIRTUAL,
  UNIQUE KEY uq_fg_open_trip (open_trip_id),
  KEY ix_fg_period_expiry (closed_at_utc,id),
  FOREIGN KEY (floatplan_id) REFERENCES follow_gps_trip_preferences(floatplan_id) ON DELETE CASCADE,
  FOREIGN KEY (stream_id) REFERENCES voyage_streams(id) ON DELETE SET NULL,
  FOREIGN KEY (route_instance_id) REFERENCES route_instances(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE follow_gps_consent_receipts (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  floatplan_id INT NOT NULL,
  operation_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  period_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
  decision ENUM('ON','OFF','PUBLISH') NOT NULL,
  channel ENUM('WEB','COMPANION') NOT NULL,
  device_id BIGINT UNSIGNED NULL,
  purpose ENUM('PREFERENCE','MANUAL','AUTOMATIC') NOT NULL,
  disclosure_version VARCHAR(64) NOT NULL,
  expected_revision BIGINT UNSIGNED NOT NULL,
  decided_at_utc DATETIME(3) NOT NULL,
  UNIQUE KEY uq_fg_operation (floatplan_id,operation_id),
  KEY ix_fg_receipt_scope (period_id,purpose,channel,device_id,decided_at_utc),
  KEY ix_fg_receipt_expiry (period_id,decided_at_utc),
  FOREIGN KEY (floatplan_id) REFERENCES follow_gps_trip_preferences(floatplan_id) ON DELETE CASCADE,
  FOREIGN KEY (period_id) REFERENCES follow_gps_sharing_periods(id) ON DELETE CASCADE,
  FOREIGN KEY (device_id) REFERENCES companion_devices(id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- IDs reference original records. No coordinates or invitation credentials are copied.
CREATE TABLE follow_gps_position_sources (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  period_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  source_kind ENUM('AUTOMATIC','MANUAL_COMPANION','MANUAL_WEB') NOT NULL,
  captured_at_utc DATETIME(3) NOT NULL,
  sample_id BIGINT UNSIGNED NULL,
  mobile_event_id BIGINT UNSIGNED NULL,
  canonical_event_id BIGINT UNSIGNED NULL,
  UNIQUE KEY uq_fg_sample (sample_id),
  UNIQUE KEY uq_fg_mobile (mobile_event_id),
  UNIQUE KEY uq_fg_canonical (canonical_event_id),
  KEY ix_fg_latest (period_id,captured_at_utc,source_kind,id),
  FOREIGN KEY (period_id) REFERENCES follow_gps_sharing_periods(id) ON DELETE CASCADE,
  FOREIGN KEY (sample_id) REFERENCES companion_location_samples(id) ON DELETE CASCADE,
  FOREIGN KEY (mobile_event_id) REFERENCES floatplan_companion_events(id) ON DELETE CASCADE,
  FOREIGN KEY (canonical_event_id) REFERENCES floatplan_events(id) ON DELETE CASCADE
) ENGINE=InnoDB;
