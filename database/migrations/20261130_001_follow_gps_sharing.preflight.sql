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
