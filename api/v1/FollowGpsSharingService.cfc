component output="false" {
  public any function init(string datasource="fpw") {
    variables.datasource=arguments.datasource;
    return this;
  }

  // GPS has the existing invitation-only, active-trip and operational-access boundary.
  private struct function inviteTrip(required numeric streamId,required string token) {
    if (!len(arguments.token)) return {};
    var params={stream={value=arguments.streamId,cfsqltype="cf_sql_integer"},token={value=arguments.token,cfsqltype="cf_sql_varchar"}};
    var trip=queryExecute("SELECT v.floatplan_id,v.owner_user_id,t.route_instance_id
      FROM voyage_streams v JOIN floatplans t ON t.floatPlanId=v.floatplan_id AND t.userId=CAST(v.owner_user_id AS CHAR)
      JOIN route_instances r ON r.id=t.route_instance_id AND r.user_id=t.userId
      WHERE v.id=:stream AND v.privacy_mode='invite' AND BINARY v.share_token=BINARY :token AND UPPER(TRIM(t.status))='ACTIVE'
        AND NOT EXISTS (SELECT 1 FROM voyage_streams s WHERE s.floatplan_id=t.floatPlanId AND s.owner_user_id=v.owner_user_id
          AND s.id<>v.id AND s.privacy_mode='invite' AND CHAR_LENGTH(s.share_token)>0)
        AND NOT EXISTS (SELECT 1 FROM floatplans f JOIN route_instances ri ON ri.id=f.route_instance_id AND ri.user_id=f.userId
          WHERE f.userId=t.userId AND f.floatPlanId<>t.floatPlanId AND UPPER(TRIM(f.status))='ACTIVE')",params,{datasource=variables.datasource});
    if (!trip.recordCount) return {};
    var access=new fpw.api.v1.PremiumTripAccessService().init(variables.datasource)
      .getTripOperationalAccess(trip.owner_user_id[1],trip.floatplan_id[1],false);
    if (!access.allowed) return {};
    params.owner={value=trip.owner_user_id[1],cfsqltype="cf_sql_integer"};
    params.trip={value=trip.floatplan_id[1],cfsqltype="cf_sql_integer"};
    params.route={value=trip.route_instance_id[1],cfsqltype="cf_sql_integer"};
    return params;
  }

  // A Companion receipt is associated only by the server-written ID on its canonical check-in.
  // Website coordinates come from that event's validated location payload.
  private query function readPositions(required struct params,boolean latestOnly=false) {
    var eventOrder=" ORDER BY e.occurred_at_utc DESC,e.id DESC LIMIT 25";
    var tail=" ORDER BY occurred_at_utc DESC,id DESC";
    if (arguments.latestOnly) {
      eventOrder=" AND COALESCE(JSON_UNQUOTE(JSON_EXTRACT(e.payload_json,'$.history_only')),'false') <> 'true'";
      tail=" ORDER BY CAST(REPLACE(REPLACE(captured,'T',' '),'Z','') AS DATETIME(6)) DESC,id DESC LIMIT 1";
    }
    return queryExecute("SELECT id,latitude,longitude,accuracy,captured,source_kind FROM (
      SELECT q.*,
        COALESCE(mob_lat,CASE WHEN JSON_TYPE(JSON_EXTRACT(fix,'$.latitude')) IN ('INTEGER','DOUBLE','DECIMAL')
          THEN CAST(JSON_UNQUOTE(JSON_EXTRACT(fix,'$.latitude')) AS DECIMAL(18,12)) END) latitude,
        COALESCE(mob_lon,CASE WHEN JSON_TYPE(JSON_EXTRACT(fix,'$.longitude')) IN ('INTEGER','DOUBLE','DECIMAL')
          THEN CAST(JSON_UNQUOTE(JSON_EXTRACT(fix,'$.longitude')) AS DECIMAL(18,12)) END) longitude,
        COALESCE(mob_accuracy,JSON_UNQUOTE(JSON_EXTRACT(fix,'$.accuracyMeters')),JSON_UNQUOTE(JSON_EXTRACT(fix,'$.ACCURACYMETERS'))) accuracy,
        COALESCE(mob_capture,JSON_UNQUOTE(JSON_EXTRACT(fix,'$.capturedAtUtc'))) captured
      FROM (
        SELECT e.id,e.occurred_at_utc,
          CASE WHEN m.id IS NULL THEN COALESCE(JSON_EXTRACT(e.payload_json,'$.location'),JSON_EXTRACT(e.payload_json,'$.LOCATION')) END fix,
          m.latitude mob_lat,m.longitude mob_lon,m.gps_accuracy_meters mob_accuracy,
          COALESCE(JSON_UNQUOTE(JSON_EXTRACT(e.payload_json,'$.gps_captured_at_utc')),
                   DATE_FORMAT(m.location_captured_at_utc,'%Y-%m-%dT%H:%i:%sZ')) mob_capture,
          CASE WHEN m.id IS NULL THEN 'MANUAL_WEB' ELSE 'MANUAL_COMPANION' END source_kind
        FROM floatplan_events e
        JOIN voyage_streams v ON v.id=:stream AND v.floatplan_id=e.floatplan_id AND v.owner_user_id=e.user_id
          AND v.privacy_mode='invite' AND BINARY v.share_token=BINARY :token
        JOIN floatplans f ON f.floatPlanId=e.floatplan_id AND f.route_instance_id=e.route_instance_id AND UPPER(TRIM(f.status))='ACTIVE'
        LEFT JOIN floatplan_companion_events m ON m.id=CAST(JSON_UNQUOTE(JSON_EXTRACT(e.payload_json,'$.companion_event_id')) AS UNSIGNED)
          AND m.user_id=e.user_id AND m.floatplan_id=e.floatplan_id AND m.route_instance_id=e.route_instance_id
          AND m.event_type='CHECKIN' AND m.process_status IN ('PROCESSED','HISTORICAL')
        WHERE e.floatplan_id=:trip AND e.user_id=:owner AND e.route_instance_id=:route AND e.event_type='CHECKIN_RECEIVED'
          AND e.source='active_cruise_checkin' AND e.voided_at_utc IS NULL" & eventOrder & "
      ) q
    ) points WHERE latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180" & tail,arguments.params,{datasource=variables.datasource});
  }

  public struct function forInvite(required numeric streamId,required string shareToken,boolean includeEntries=false,boolean includeLatest=true) {
    var out={"hasLocation"=false};
    if (arguments.includeEntries) out["entries"]={};
    var params=inviteTrip(arguments.streamId,arguments.shareToken);
    if (structIsEmpty(params)) return out;
    if (arguments.includeEntries) {
      for (var entry in readPositions(params)) {
        out.entries["checkin-" & toString(entry.id)]={"latitude"=val(entry.latitude),"longitude"=val(entry.longitude)};
      }
    }
    if (arguments.includeLatest) {
      var rows=readPositions(params,true);
      if (rows.recordCount) {
        out["hasLocation"]=true;
        out["latitude"]=val(rows.latitude[1]); out["longitude"]=val(rows.longitude[1]);
        out["source"]=rows.source_kind[1]; out["capturedAtUtc"]=rows.captured[1];
        if (isNumeric(rows.accuracy[1])) out["accuracyMeters"]=val(rows.accuracy[1]);
      }
    }
    return out;
  }
}
