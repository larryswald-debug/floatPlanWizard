SELECT IF(LOWER(DATABASE())='fpw' AND
 (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=DATABASE() AND engine='InnoDB' AND table_name IN ('follow_gps_trip_preferences','follow_gps_sharing_periods','follow_gps_consent_receipts','follow_gps_position_sources'))=4 AND
 (SELECT COUNT(*) FROM information_schema.referential_constraints WHERE constraint_schema=DATABASE() AND table_name IN ('follow_gps_trip_preferences','follow_gps_sharing_periods','follow_gps_consent_receipts','follow_gps_position_sources'))=12 AND
 (SELECT COUNT(DISTINCT index_name) FROM information_schema.statistics WHERE table_schema=DATABASE() AND table_name IN ('follow_gps_trip_preferences','follow_gps_sharing_periods','follow_gps_consent_receipts','follow_gps_position_sources') AND non_unique=0 AND index_name IN ('uq_fg_open_trip','uq_fg_operation','uq_fg_sample','uq_fg_mobile','uq_fg_canonical'))=5,
 'PASS','FAIL') AS gps_schema_verified;
