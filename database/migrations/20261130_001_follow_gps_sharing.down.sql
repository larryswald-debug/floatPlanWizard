-- Empty schema rollback only. Opt-outs and consent receipts must survive application rollback.
SET @gps_empty = LOWER(DATABASE())='fpw' AND @@SESSION.foreign_key_checks=1
 AND NOT EXISTS (SELECT 1 FROM follow_gps_trip_preferences) AND NOT EXISTS (SELECT 1 FROM follow_gps_sharing_periods)
 AND NOT EXISTS (SELECT 1 FROM follow_gps_consent_receipts) AND NOT EXISTS (SELECT 1 FROM follow_gps_position_sources);
SET @gps_guard=IF(@gps_empty,'SELECT 1 AS empty_schema_ok','SELECT GPS_01_ROLLBACK_REFUSED');
PREPARE gps_guard FROM @gps_guard;
EXECUTE gps_guard;
DEALLOCATE PREPARE gps_guard;
DROP TABLE follow_gps_position_sources;
DROP TABLE follow_gps_consent_receipts;
DROP TABLE follow_gps_sharing_periods;
DROP TABLE follow_gps_trip_preferences;
