component output="false" {
  variables.disclosure = "follow-gps-v1";

  public any function init(string datasource="fpw") {
    variables.ds = arguments.datasource;
    return this;
  }

  private any function db(required string sql, struct params={}) {
    return queryExecute(arguments.sql,arguments.params,{datasource=variables.ds});
  }

  private struct function param(required any value, string type="varchar") {
    return {value=arguments.value,cfsqltype="cf_sql_" & arguments.type};
  }

  private struct function failure(required string code, numeric status=409) {
    return {"SUCCESS"=false,"error"=arguments.code,"httpStatus"=arguments.status};
  }

  private any function api(required string name) {
    return createObject("component",listDeleteAt(getMetadata(this).name,listLen(getMetadata(this).name,"."),".") & "." & arguments.name);
  }

  private boolean function uuidValue(required any value) {
    return isSimpleValue(arguments.value) && reFindNoCase("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",toString(arguments.value))>0;
  }

  public boolean function publicationEnabled() {
    var key = "FPW_FOLLOW_GPS_PUBLICATION_ENABLED";
    if (structKeyExists(application,"settings") && isStruct(application.settings) && structKeyExists(application.settings,key)) {
      return application.settings[key];
    }
    var system = createObject("java","java.lang.System");
    var flag = system.getenv(key);
    if (!isNull(flag)) return compareNoCase(trim(flag),"true")==0;
    return isDevelopmentSite();
  }

  private boolean function isDevelopmentSite() {
    return structKeyExists(application,"env") && listFindNoCase("dev,development,local",trim(toString(application.env)))>0;
  }

  public boolean function developmentMapsEnabled() {
    return publicationEnabled();
  }

  private struct function ids(required numeric userId,required numeric tripId) {
    return {uid=param(arguments.userId,"integer"),uidText=param(toString(arguments.userId)),fid=param(arguments.tripId,"integer")};
  }

  // Serializes captain decisions and all GPS-bearing inserts in the same order as tracking.
  public void function lockCaptain(required numeric userId) {
    db("SELECT userId FROM users WHERE userId=:uid FOR UPDATE",{uid=param(arguments.userId,"integer")});
  }

  private struct function tripContext(required numeric userId,required numeric tripId,boolean locking=false) {
    var params=ids(arguments.userId,arguments.tripId);
    var suffix=arguments.locking ? " FOR UPDATE" : "";
    var trip=db("SELECT f.floatPlanId,f.route_instance_id FROM floatplans f
      JOIN route_instances r ON r.id=f.route_instance_id AND r.user_id=:uidText
      WHERE f.userId=:uidText AND UPPER(TRIM(f.status))='ACTIVE' ORDER BY f.floatPlanId LIMIT 2" & suffix,params);
    if (trip.recordCount!=1 || trip.floatPlanId[1]!=arguments.tripId) return failure("TRIP_UNAVAILABLE",403);
    var gate=api("PremiumTripAccessService").init(variables.ds).getTripOperationalAccess(arguments.userId,arguments.tripId,false);
    if (!gate.allowed) return failure("TRIP_ACCESS_DENIED",403);
    var streams=db("SELECT id FROM voyage_streams WHERE floatplan_id=:fid AND owner_user_id=:uid
      AND privacy_mode='invite' AND CHAR_LENGTH(share_token)>0 ORDER BY id LIMIT 2" & suffix,params);
    return {SUCCESS=true,routeId=trip.route_instance_id[1],streamId=streams.recordCount==1 ? streams.id[1] : 0};
  }

  private struct function state(required struct params, required struct trip) {
    var p=db("SELECT f.enabled,f.revision,s.id AS period_id,s.route_instance_id,s.stream_id FROM follow_gps_trip_preferences f
      LEFT JOIN follow_gps_sharing_periods s ON s.open_trip_id=f.floatplan_id
      WHERE f.floatplan_id=:fid AND f.user_id=:uid",arguments.params);
    var enabled=!p.recordCount || p.enabled[1]==1;
    var period=p.recordCount && !isNull(p.period_id[1]) ? p.period_id[1] : "";
    var eligible=arguments.trip.streamId>0;
    return {"SUCCESS"=true,"enabled"=enabled,"revision"=p.recordCount ? val(p.revision[1]) : 0,
      "publicationAvailable"=publicationEnabled() && eligible,"eligible"=eligible,"confirmed"=enabled && eligible && publicationEnabled() && len(period)>0 && p.route_instance_id[1]==arguments.trip.routeId && p.stream_id[1]==arguments.trip.streamId,
      "disclosureVersion"=variables.disclosure};
  }

  public struct function getState(required numeric userId,required numeric tripId) {
    var trip=tripContext(arguments.userId,arguments.tripId);
    if (!trip.SUCCESS) return trip;
    return state(ids(arguments.userId,arguments.tripId),trip);
  }

  // Nonremote. Identity and channel come exclusively from the authenticated caller.
  public struct function decide(required numeric userId,required numeric tripId,required numeric deviceId,required string action,required struct body,boolean prepareWeb=false,string serverDecision="",boolean prepareMobile=false) {
    var b=arguments.body;
    if (arguments.action=="confirmPublication" && !publicationEnabled()) return failure("PUBLICATION_DISABLED");
    if (!structKeyExists(b,"operationId") || !uuidValue(b.operationId) || !structKeyExists(b,"expectedRevision") ||
        !isSimpleValue(b.expectedRevision) || !reFind("^(0|[1-9][0-9]{0,14})$",toString(b.expectedRevision))) return failure("INVALID_REVISION_OR_OPERATION",400);
    var decision="";
    var purpose="PREFERENCE";
    var version="";
    if (arguments.action=="setPreference") {
      if (!structKeyExists(b,"enabled") || !listFindNoCase("true,false",serializeJSON(b.enabled))) return failure("BOOLEAN_PREFERENCE_REQUIRED",400);
      decision=b.enabled ? "ON" : "OFF";
    } else if (arguments.action=="confirmPublication") {
      if (!structKeyExists(b,"publishAccepted") || serializeJSON(b.publishAccepted)!="true" ||
          !structKeyExists(b,"disclosureVersion") || !isSimpleValue(b.disclosureVersion) || compare(b.disclosureVersion,variables.disclosure) ||
          !structKeyExists(b,"purpose") || !isSimpleValue(b.purpose) || !listFindNoCase("manual,automatic",b.purpose)) return failure("PUBLICATION_CONSENT_REQUIRED",400);
      decision="PUBLISH";purpose=uCase(b.purpose);version=variables.disclosure;
      if (purpose=="AUTOMATIC" && !arguments.deviceId) return failure("PAIRED_DEVICE_REQUIRED",403);
    } else return failure("INVALID_ACTION",400);
    var params=ids(arguments.userId,arguments.tripId);
    params.op=param(lCase(b.operationId));params.rev=param(b.expectedRevision,"bigint");
    params.decision=param(decision);params.purpose=param(purpose);params.version=param(version);
    params.channel=param(arguments.deviceId ? "COMPANION" : "WEB");
    params.did={value=arguments.deviceId,cfsqltype="cf_sql_bigint",null=arguments.deviceId==0};
    params.decided={value=replace(left(arguments.serverDecision,23),"T"," "),cfsqltype="cf_sql_varchar",null=!len(arguments.serverDecision)};
    var answer={};
    transaction isolation="read_committed" {
      lockCaptain(arguments.userId);
      if (arguments.deviceId) {
        var scope=purpose=="AUTOMATIC" ? "companion:tracking" : "companion:checkin";
        if (!activeDevice(arguments.userId,arguments.deviceId,scope,true)) return failure("DEVICE_UNAVAILABLE",403);
      }
      // An owner can always withdraw from their own trip, including after entitlement expiry.
      var owned=db("SELECT floatPlanId FROM floatplans WHERE floatPlanId=:fid AND userId=:uidText FOR UPDATE",params);
      if (!owned.recordCount) return failure("TRIP_UNAVAILABLE",403);
      var trip=tripContext(arguments.userId,arguments.tripId,true);
      if (!trip.SUCCESS) {
        if (decision!="OFF") return trip;
        trip={routeId=0,streamId=0};
      }
      var current=state(params,trip);
      var previous=db("SELECT decision,expected_revision,channel,device_id,purpose,disclosure_version,period_id FROM follow_gps_consent_receipts
        WHERE floatplan_id=:fid AND operation_id=:op",params);
      if (previous.recordCount) {
        if (arguments.prepareWeb || arguments.prepareMobile || len(arguments.serverDecision)) return failure("OPERATION_CONFLICT");
        if (previous.decision[1]!=decision || previous.expected_revision[1]!=b.expectedRevision ||
            previous.channel[1]!=params.channel.value || val(previous.device_id[1])!=arguments.deviceId ||
            previous.purpose[1]!=purpose || compare(previous.disclosure_version[1],version)) return failure("OPERATION_CONFLICT");
        if (decision=="PUBLISH") {
          var stillOpen=db("SELECT id FROM follow_gps_sharing_periods WHERE open_trip_id=:fid AND id=:period",
            {fid=params.fid,period=param(previous.period_id[1])});
          if (!stillOpen.recordCount || !current.confirmed) return failure("SHARING_PERIOD_INVALID");
          current["sharingPeriodId"]=stillOpen.id[1];
        }
        return current;
      }
      if (current.revision!=b.expectedRevision) return failure("STALE_PREFERENCE_REVISION");
      if (decision=="PUBLISH" && (!current.enabled || !current.eligible)) return failure("SHARING_UNAVAILABLE");
      if (arguments.prepareMobile) return mobileIntent(b,arguments.userId,arguments.deviceId,arguments.tripId,trip,current.revision);
      if (arguments.prepareWeb) return webIntent(b,arguments.userId,arguments.tripId,trip,current.revision);
      db("INSERT INTO follow_gps_trip_preferences(floatplan_id,user_id) VALUES(:fid,:uid) ON DUPLICATE KEY UPDATE user_id=user_id",params);
      var open=db("SELECT id,stream_id,route_instance_id FROM follow_gps_sharing_periods WHERE open_trip_id=:fid FOR UPDATE",params);
      var period=open.recordCount ? open.id[1] : "";
      if (len(period) && (decision=="OFF" || open.stream_id[1]!=trip.streamId || open.route_instance_id[1]!=trip.routeId)) {
        db("UPDATE follow_gps_sharing_periods SET closed_at_utc=UTC_TIMESTAMP(3) WHERE open_trip_id=:fid",params);
        if (decision!="OFF") period="";
      }
      if (decision=="PUBLISH" && !len(period)) {
        period=lCase(createObject("java","java.util.UUID").randomUUID().toString());
        params.period=param(period);params.stream=param(trip.streamId,"integer");params.route=param(trip.routeId,"integer");
        db("INSERT INTO follow_gps_sharing_periods(id,floatplan_id,stream_id,route_instance_id,opened_at_utc)
            VALUES(:period,:fid,:stream,:route,COALESCE(:decided,UTC_TIMESTAMP(3)))",params);
      }
      params.enabled=param(decision=="OFF" ? 0 : 1,"bit");
      db("UPDATE follow_gps_trip_preferences SET enabled=:enabled,revision=revision+1 WHERE floatplan_id=:fid",params);
      params.period={value=period,cfsqltype="cf_sql_varchar",null=!len(period)};
      db("INSERT INTO follow_gps_consent_receipts(floatplan_id,operation_id,period_id,decision,channel,device_id,purpose,disclosure_version,expected_revision,decided_at_utc)
          VALUES(:fid,:op,:period,:decision,:channel,:did,:purpose,:version,:rev,COALESCE(:decided,UTC_TIMESTAMP(3)))",params);
      answer=state(params,trip);
      if (decision=="PUBLISH") answer["sharingPeriodId"]=period;
    }
    return answer;
  }

  // The browser receives only an opaque token. An unused intent leaves no durable consent.
  private struct function webIntent(required struct body,required numeric userId,required numeric tripId,
      required struct trip,required numeric revision) {
    var b=arguments.body;
    if (!structKeyExists(b,"status") || !isSimpleValue(b.status) ||
        !listFindNoCase("On Track,Delayed,Changed Plan,Assistance Needed,Secure for the Night",b.status) ||
        !structKeyExists(b,"webSubmissionId") || !uuidValue(b.webSubmissionId) ||
        compareNoCase(b.webSubmissionId,b.operationId) || b.purpose!="manual") return failure("INVALID_WEB_OPERATION",400);
    var clock=db("SELECT LEFT(DATE_FORMAT(UTC_TIMESTAMP(3),'%Y-%m-%dT%H:%i:%s.%f'),23) stamp");
    var decision=clock.stamp[1] & "Z";
    var epoch=createObject("java","java.time.Instant").parse(decision).toEpochMilli();
    var op=lCase(b.operationId);
    var intent={};
    lock scope="session" type="exclusive" timeout="5" {
      if (!structKeyExists(session,"followGpsWebIntents")) session.followGpsWebIntents={};
      var intents=session.followGpsWebIntents;
      for (var key in structKeyArray(intents)) {
        if (intents[key].expiresAt <= epoch) structDelete(intents,key);
      }
      if (structKeyExists(intents,op)) {
        intent=intents[op];
        if (intent.userId!=arguments.userId || intent.tripId!=arguments.tripId || intent.revision!=arguments.revision ||
            intent.status!=b.status || intent.routeId!=trip.routeId || intent.streamId!=trip.streamId ||
            compare(intent.disclosure,variables.disclosure)) return failure("OPERATION_CONFLICT");
      } else {
        if (structCount(intents)>=32) return failure("TOO_MANY_PENDING_INTENTS",429);
        intent={userId=arguments.userId,tripId=arguments.tripId,revision=arguments.revision,
          disclosure=variables.disclosure,status=b.status,routeId=trip.routeId,streamId=trip.streamId,
          token=lCase(createObject("java","java.util.UUID").randomUUID().toString()),decidedAt=decision,expiresAt=epoch+120000};
        intents[op]=intent;
      }
    }
    return {"SUCCESS"=true,"publicationIntent"=intent.token};
  }

  // Called inside the web check-in transaction, after the owner lock is acquired.
  public struct function finalizeWebIntent(required numeric userId,required numeric tripId,required string operationId,
      required string status,required string token,required string capturedAt) {
    var intent={};
    lock scope="session" type="readonly" timeout="5" {
      if (structKeyExists(session,"followGpsWebIntents") && structKeyExists(session.followGpsWebIntents,arguments.operationId))
        intent=duplicate(session.followGpsWebIntents[arguments.operationId]);
    }
    if (!structCount(intent) || !uuidValue(arguments.token) || compare(intent.token,arguments.token) ||
        intent.userId!=arguments.userId || intent.tripId!=arguments.tripId || compareNoCase(intent.status,arguments.status) ||
        compare(intent.disclosure,variables.disclosure)) return failure("PUBLICATION_INTENT_INVALID");
    var clock=db("SELECT LEFT(DATE_FORMAT(UTC_TIMESTAMP(3),'%Y-%m-%dT%H:%i:%s.%f'),23) stamp");
    var instant=createObject("java","java.time.Instant");
    if (instant.parse(clock.stamp[1] & "Z").toEpochMilli()>=intent.expiresAt) return failure("PUBLICATION_INTENT_EXPIRED");
    try {
      if (instant.parse(arguments.capturedAt).isBefore(instant.parse(intent.decidedAt))) return failure("CAPTURE_BEFORE_INTENT");
    } catch(any invalidCapture) {return failure("INVALID_CAPTURE_TIME");}
    var trip=tripContext(arguments.userId,arguments.tripId,true);
    if (!trip.SUCCESS || trip.routeId!=intent.routeId || trip.streamId!=intent.streamId) return failure("SHARING_UNAVAILABLE");
    var body={operationId=arguments.operationId,expectedRevision=intent.revision,disclosureVersion=intent.disclosure,purpose="manual",publishAccepted=true};
    var decision=decide(arguments.userId,arguments.tripId,0,"confirmPublication",body,false,intent.decidedAt);
    if (!decision.SUCCESS) return decision;
    return admit(arguments.userId,arguments.tripId,trip.routeId,0,"MANUAL_WEB",decision.sharingPeriodId,arguments.capturedAt);
  }


  // Unlike the web workflow, a paired device has no browser session. An application restart
  // expires uncommitted intents. Completed check-ins recover from their durable event receipt.
  private struct function mobileIntent(required struct body,required numeric userId,required numeric deviceId,
      required numeric tripId,required struct trip,required numeric revision) {
    var b=arguments.body;
    if (!arguments.deviceId || b.purpose!="manual" || !structKeyExists(b,"mobileSubmissionId") ||
        !isSimpleValue(b.mobileSubmissionId) || !reFind("^[A-Za-z0-9-]{1,128}$",b.mobileSubmissionId) ||
        !structKeyExists(b,"status") || !isSimpleValue(b.status) ||
        !listFindNoCase("On Track,Delayed,Changed Plan,Assistance Needed,Secure for the Night",b.status))
      return failure("INVALID_MOBILE_OPERATION",400);
    var key=arguments.deviceId & ":" & lCase(b.mobileSubmissionId);
    var clock=db("SELECT LEFT(DATE_FORMAT(UTC_TIMESTAMP(3),'%Y-%m-%dT%H:%i:%s.%f'),23) stamp");
    var decision=clock.stamp[1] & "Z";
    var nowMs=createObject("java","java.time.Instant").parse(decision).toEpochMilli();
    var intent={};
    lock name="fpw.followGps.mobileIntents" type="exclusive" timeout="5" {
      if (!structKeyExists(application,"followGpsMobileIntents")) application.followGpsMobileIntents={};
      var intents=application.followGpsMobileIntents;
      var owned=0;
      for (var id in structKeyArray(intents)) {
        if (intents[id].expiresAt<=nowMs) structDelete(intents,id);
        else if (intents[id].deviceId==arguments.deviceId) owned++;
      }
      if (structKeyExists(intents,key)) {
        intent=intents[key];
        if (intent.userId!=arguments.userId || intent.tripId!=arguments.tripId || intent.revision!=arguments.revision ||
            intent.status!=b.status || intent.routeId!=trip.routeId || intent.streamId!=trip.streamId ||
            compare(intent.operationId,lCase(b.operationId)) || compare(intent.submissionId,b.mobileSubmissionId) ||
            compare(intent.disclosure,variables.disclosure)) return failure("OPERATION_CONFLICT");
      } else {
        if (owned>=32 || structCount(intents)>=4096) return failure("TOO_MANY_PENDING_INTENTS",429);
        intent={userId=arguments.userId,deviceId=arguments.deviceId,tripId=arguments.tripId,revision=arguments.revision,
          routeId=trip.routeId,streamId=trip.streamId,status=b.status,operationId=lCase(b.operationId),submissionId=b.mobileSubmissionId,
          disclosure=variables.disclosure,token=lCase(createObject("java","java.util.UUID").randomUUID().toString()),
          decidedAt=decision,expiresAt=nowMs+120000};
        intents[key]=intent;
      }
    }
    return {"SUCCESS"=true,"publicationIntent"=intent.token};
  }

  // The caller holds the captain lock. Consent commits only with the successful canonical event.
  public struct function finalizeMobileIntent(required numeric userId,required numeric deviceId,required numeric tripId,
      required string submissionId,required string status,required string token,required string capturedAt) {
    var key=arguments.deviceId & ":" & lCase(arguments.submissionId);
    var intent={};
    lock name="fpw.followGps.mobileIntents" type="readonly" timeout="5" {
      if (structKeyExists(application,"followGpsMobileIntents") && structKeyExists(application.followGpsMobileIntents,key))
        intent=duplicate(application.followGpsMobileIntents[key]);
    }
    if (!structCount(intent) || !uuidValue(arguments.token) || compare(intent.token,arguments.token) ||
        intent.userId!=arguments.userId || intent.deviceId!=arguments.deviceId || intent.tripId!=arguments.tripId ||
        compare(intent.submissionId,arguments.submissionId) || compareNoCase(intent.status,arguments.status) ||
        compare(intent.disclosure,variables.disclosure)) return failure("PUBLICATION_INTENT_INVALID");
    var clock=db("SELECT LEFT(DATE_FORMAT(UTC_TIMESTAMP(3),'%Y-%m-%dT%H:%i:%s.%f'),23) stamp");
    var instant=createObject("java","java.time.Instant");
    if (instant.parse(clock.stamp[1] & "Z").toEpochMilli()>=intent.expiresAt) return failure("PUBLICATION_INTENT_EXPIRED");
    try {
      if (instant.parse(arguments.capturedAt).isBefore(instant.parse(intent.decidedAt))) return failure("CAPTURE_BEFORE_INTENT");
    } catch(any invalidCapture) {return failure("INVALID_CAPTURE_TIME");}
    var trip=tripContext(arguments.userId,arguments.tripId,true);
    if (!trip.SUCCESS || trip.routeId!=intent.routeId || trip.streamId!=intent.streamId) return failure("SHARING_UNAVAILABLE");
    var consent={operationId=intent.operationId,expectedRevision=intent.revision,disclosureVersion=intent.disclosure,purpose="manual",publishAccepted=true};
    transaction action="setsavepoint" savepoint="mobile_gps_consent";
    var result=decide(arguments.userId,arguments.tripId,arguments.deviceId,"confirmPublication",consent,false,intent.decidedAt);
    if (result.SUCCESS) result=admit(arguments.userId,arguments.tripId,trip.routeId,arguments.deviceId,"MANUAL_COMPANION",result.sharingPeriodId,arguments.capturedAt);
    if (!result.SUCCESS) { transaction action="rollback" savepoint="mobile_gps_consent"; }
    return result;
  }

  private boolean function activeDevice(required numeric userId,required numeric deviceId,required string scope,boolean locking=false) {
    var d=db("SELECT id FROM companion_devices WHERE id=:did AND user_id=:uid AND revoked_at_utc IS NULL
      AND expires_at_utc>UTC_TIMESTAMP(3) AND COALESCE(last_used_at_utc,created_utc)>=DATE_SUB(UTC_TIMESTAMP(3),INTERVAL 30 DAY)
      AND FIND_IN_SET(:scope,scopes)>0" & (arguments.locking ? " FOR UPDATE" : ""),
      {uid=param(arguments.userId,"integer"),did=param(arguments.deviceId,"bigint"),scope=param(arguments.scope)});
    return d.recordCount==1;
  }

  // The caller holds the owner lock through the original coordinate write and source association.
  public struct function admit(required numeric userId,required numeric tripId,required numeric routeId,required numeric deviceId,
      required string source,required any periodId,required any capturedAt) {
    if (!publicationEnabled()) return failure("PUBLICATION_DISABLED");
    if (!uuidValue(arguments.periodId)) return failure("SHARING_PERIOD_INVALID");
    if (!isSimpleValue(arguments.capturedAt) || !reFind("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{3})?Z$",toString(arguments.capturedAt))) return failure("INVALID_CAPTURE_TIME");
    try {
      var parsed=createObject("java","java.time.Instant").parse(arguments.capturedAt);
      var canonical=createObject("java","java.time.format.DateTimeFormatter").ofPattern("uuuu-MM-dd'T'HH:mm:ss.SSS'Z'").withZone(createObject("java","java.time.ZoneOffset").UTC).format(parsed);
      var supplied=len(arguments.capturedAt)==20 ? replace(arguments.capturedAt,"Z",".000Z") : arguments.capturedAt;
      if (compare(canonical,supplied)) return failure("INVALID_CAPTURE_TIME");
    } catch (any invalidTime) { return failure("INVALID_CAPTURE_TIME"); }
    if (!listFind("AUTOMATIC,MANUAL_COMPANION,MANUAL_WEB",arguments.source)) return failure("INVALID_POSITION_SOURCE");
    if (arguments.source!="MANUAL_WEB" && !arguments.deviceId) return failure("PAIRED_DEVICE_REQUIRED");
    var scope=arguments.source=="AUTOMATIC" ? "companion:tracking" : "companion:checkin";
    if (arguments.deviceId && !activeDevice(arguments.userId,arguments.deviceId,scope)) return failure("DEVICE_UNAVAILABLE");
    var params=ids(arguments.userId,arguments.tripId);
    params.period=param(lCase(arguments.periodId));params.route=param(arguments.routeId,"integer");
    params.captured=param(replace(left(canonical,23),"T"," "));params.did=param(arguments.deviceId,"bigint");
    params.channel=param(arguments.deviceId ? "COMPANION" : "WEB");
    params.purpose=param(arguments.source=="AUTOMATIC" ? "AUTOMATIC" : "MANUAL");
    var valid=db("SELECT s.id, (:captured > DATE_ADD(UTC_TIMESTAMP(3),INTERVAL 120 SECOND)) AS future
      FROM follow_gps_sharing_periods s JOIN follow_gps_trip_preferences f ON f.floatplan_id=s.open_trip_id AND f.enabled=1
      JOIN voyage_streams v ON v.id=s.stream_id AND v.floatplan_id=f.floatplan_id AND v.owner_user_id=f.user_id AND v.privacy_mode='invite' AND CHAR_LENGTH(v.share_token)>0
      JOIN floatplans t ON t.floatPlanId=f.floatplan_id AND t.userId=:uidText AND t.route_instance_id=s.route_instance_id AND UPPER(TRIM(t.status))='ACTIVE'
      WHERE s.id=:period AND s.open_trip_id=:fid AND f.user_id=:uid AND s.route_instance_id=:route AND :captured>=s.opened_at_utc
      AND NOT EXISTS (SELECT 1 FROM voyage_streams other WHERE other.floatplan_id=v.floatplan_id AND other.owner_user_id=v.owner_user_id
        AND other.id<>v.id AND other.privacy_mode='invite' AND CHAR_LENGTH(other.share_token)>0)
      AND EXISTS (SELECT 1 FROM follow_gps_consent_receipts c WHERE c.period_id=s.id AND c.decision='PUBLISH'
        AND c.channel=:channel AND COALESCE(c.device_id,0)=:did AND c.purpose=:purpose AND c.decided_at_utc<=:captured)",params);
    if (!valid.recordCount) return failure("SHARING_PERIOD_INVALID");
    if (valid.future[1]) return failure("CAPTURE_IN_FUTURE");
    return {SUCCESS=true,periodId=lCase(arguments.periodId),capturedSql=params.captured.value,source=arguments.source};
  }

  public void function recordSource(required struct admission,numeric sampleId=0,numeric mobileId=0,numeric eventId=0) {
    var a=arguments.admission;
    db("INSERT INTO follow_gps_position_sources(period_id,source_kind,captured_at_utc,sample_id,mobile_event_id,canonical_event_id)
      VALUES(:period,:kind,:capture,:sample,:mobile,:event)",{
      period=param(a.periodId),kind=param(a.source),capture=param(a.capturedSql),
      sample={value=arguments.sampleId,cfsqltype="cf_sql_bigint",null=!arguments.sampleId},
      mobile={value=arguments.mobileId,cfsqltype="cf_sql_bigint",null=!arguments.mobileId},
      event={value=arguments.eventId,cfsqltype="cf_sql_bigint",null=!arguments.eventId}});
  }

  public void function linkProcessedManual(required numeric mobileId,required numeric eventId) {
    db("UPDATE follow_gps_position_sources s JOIN floatplan_companion_events m ON m.id=s.mobile_event_id AND m.process_status='PROCESSED'
      JOIN floatplan_events e ON e.id=:event AND e.user_id=m.user_id AND e.floatplan_id=m.floatplan_id AND e.route_instance_id=m.route_instance_id
      AND e.event_type='CHECKIN_RECEIVED' AND e.source='active_cruise_checkin' AND e.voided_at_utc IS NULL
      SET s.canonical_event_id=e.id WHERE s.mobile_event_id=:mobile AND s.canonical_event_id IS NULL
      AND JSON_UNQUOTE(JSON_EXTRACT(e.payload_json,'$.companion_event_id'))=CAST(m.id AS CHAR)",
      {event=param(arguments.eventId,"bigint"),mobile=param(arguments.mobileId,"bigint")});
  }

  // A lost response can leave the mobile row pending after the canonical check-in committed.
  // Only its server-written event marker can finish this work. No new check-in or GPS is inserted.
  public boolean function reconcileManualRetry(required numeric userId,required numeric mobileId) {
    var params={uid=param(arguments.userId,"integer"),mobile=param(arguments.mobileId,"bigint")};
    transaction isolation="read_committed" {
      lockCaptain(arguments.userId);
      var match=db("SELECT e.id FROM floatplan_companion_events m
        JOIN follow_gps_position_sources x ON x.mobile_event_id=m.id AND x.source_kind='MANUAL_COMPANION'
        JOIN floatplan_events e ON e.user_id=m.user_id AND e.floatplan_id=m.floatplan_id AND e.route_instance_id=m.route_instance_id
          AND e.event_type='CHECKIN_RECEIVED' AND e.source='active_cruise_checkin' AND e.voided_at_utc IS NULL
          AND JSON_UNQUOTE(JSON_EXTRACT(e.payload_json,'$.companion_event_id'))=CAST(m.id AS CHAR)
        WHERE m.id=:mobile AND m.user_id=:uid AND m.process_status='RECEIVED' LIMIT 2 FOR UPDATE",params);
      if (match.recordCount!=1) return false;
      db("UPDATE floatplan_companion_events SET process_status='PROCESSED',processed_at_utc=UTC_TIMESTAMP(),process_error=NULL,
        updated_utc=UTC_TIMESTAMP() WHERE id=:mobile AND user_id=:uid AND process_status='RECEIVED'",params);
      linkProcessedManual(arguments.mobileId,match.id[1]);
    }
    return true;
  }

  // Revalidate the specific invite and the open sharing period on every read.
  public struct function latestForInvite(required numeric streamId,required string shareToken) {
    var emptyResult={"hasLocation"=false};
    if (!publicationEnabled() || !len(arguments.shareToken)) return emptyResult;
    var params={stream=param(arguments.streamId,"integer"),token=param(arguments.shareToken)};
    var stream=db("SELECT owner_user_id,floatplan_id FROM voyage_streams WHERE id=:stream AND privacy_mode='invite' AND BINARY share_token=BINARY :token",params);
    if (!stream.recordCount) return emptyResult;
    var trip=tripContext(stream.owner_user_id[1],stream.floatplan_id[1]);
    if (!trip.SUCCESS || trip.streamId!=arguments.streamId) return emptyResult;
    var row=db("SELECT x.source_kind,DATE_FORMAT(x.captured_at_utc,'%Y-%m-%dT%H:%i:%s.%fZ') AS captured,
        a.latitude AS auto_lat,a.longitude AS auto_lon,a.accuracy_meters AS auto_acc,
        m.latitude AS mobile_lat,m.longitude AS mobile_lon,m.gps_accuracy_meters AS mobile_acc,e.payload_json
      FROM follow_gps_position_sources x JOIN follow_gps_sharing_periods p ON p.id=x.period_id
      JOIN follow_gps_trip_preferences f ON f.floatplan_id=p.open_trip_id AND f.enabled=1
      JOIN voyage_streams v ON v.id=p.stream_id AND v.floatplan_id=f.floatplan_id AND v.owner_user_id=f.user_id
        AND v.privacy_mode='invite' AND BINARY v.share_token=BINARY :token
      JOIN floatplans t ON t.floatplanId=f.floatplan_id AND t.userId=CAST(f.user_id AS CHAR) AND t.route_instance_id=p.route_instance_id AND UPPER(TRIM(t.status))='ACTIVE'
      LEFT JOIN companion_location_samples a ON a.id=x.sample_id
      LEFT JOIN companion_tracking_sessions s ON s.id=a.tracking_session_id AND s.floatplan_id=f.floatplan_id AND s.user_id=f.user_id AND s.route_instance_id=p.route_instance_id
      LEFT JOIN companion_devices d ON d.id=s.companion_device_id AND d.user_id=f.user_id
      LEFT JOIN floatplan_events e ON e.id=x.canonical_event_id AND e.floatplan_id=f.floatplan_id AND e.user_id=f.user_id AND e.route_instance_id=p.route_instance_id
        AND e.event_type='CHECKIN_RECEIVED' AND e.source='active_cruise_checkin' AND e.voided_at_utc IS NULL
      LEFT JOIN floatplan_companion_events m ON m.id=x.mobile_event_id AND m.user_id=f.user_id AND m.floatplan_id=f.floatplan_id AND m.route_instance_id=p.route_instance_id
      WHERE v.id=:stream AND (
        (x.source_kind='AUTOMATIC' AND s.status='ACTIVE' AND s.authorization_valid_until_utc>UTC_TIMESTAMP(3)
          AND d.id IS NOT NULL AND d.revoked_at_utc IS NULL AND d.expires_at_utc>UTC_TIMESTAMP(3)
          AND COALESCE(d.last_used_at_utc,d.created_utc)>=DATE_SUB(UTC_TIMESTAMP(3),INTERVAL 30 DAY) AND FIND_IN_SET('companion:tracking',d.scopes)>0)
        OR (e.id IS NOT NULL AND (x.source_kind='MANUAL_WEB' OR (x.source_kind='MANUAL_COMPANION' AND m.event_type='CHECKIN' AND m.process_status='PROCESSED'))))
      ORDER BY x.captured_at_utc DESC,(x.source_kind!='AUTOMATIC') DESC,x.id DESC LIMIT 1",params);
    if (!row.recordCount) return emptyResult;
    var loc={};
    if (row.source_kind[1]=="MANUAL_WEB") {
      var payload=deserializeJSON(row.payload_json[1]);
      if (!structKeyExists(payload,"location") || !isStruct(payload.location)) return emptyResult;
      loc=payload.location;
    } else if (row.source_kind[1]=="AUTOMATIC") {
      loc={latitude=row.auto_lat[1],longitude=row.auto_lon[1],accuracyMeters=row.auto_acc[1]};
    } else {
      loc={latitude=row.mobile_lat[1],longitude=row.mobile_lon[1],accuracyMeters=row.mobile_acc[1]};
    }
    if (!isNumeric(loc.latitude) || !isNumeric(loc.longitude) || abs(loc.latitude)>90 || abs(loc.longitude)>180) return emptyResult;
    var result={"hasLocation"=true,"source"=row.source_kind[1],"latitude"=val(loc.latitude),"longitude"=val(loc.longitude),
      "capturedAtUtc"=left(row.captured[1],23) & "Z"};
    if (structKeyExists(loc,"accuracyMeters") && isNumeric(loc.accuracyMeters)) result["accuracyMeters"]=val(loc.accuracyMeters);
    return result;
  }

  public void function maintain(required numeric limit) {
    var cap=max(1,min(500,int(arguments.limit)));
    // A trip may end without another captain action. Close its consent period on reconciliation.
    var open=db("SELECT s.id,s.floatplan_id,f.user_id,s.route_instance_id,s.stream_id FROM follow_gps_sharing_periods s
      JOIN follow_gps_trip_preferences f ON f.floatplan_id=s.open_trip_id
      ORDER BY s.last_checked_at_utc,s.id LIMIT " & cap);
    for (var i=1;i<=open.recordCount;i++) {
      transaction isolation="read_committed" {
        lockCaptain(open.user_id[i]);
        var t=tripContext(open.user_id[i],open.floatplan_id[i]);
        var keep=t.SUCCESS && t.routeId==open.route_instance_id[i] && t.streamId==open.stream_id[i];
        db("UPDATE follow_gps_sharing_periods SET last_checked_at_utc=UTC_TIMESTAMP(3)" &
          (keep ? "" : ",closed_at_utc=UTC_TIMESTAMP(3)") & " WHERE id=:id AND closed_at_utc IS NULL",{id=param(open.id[i])});
      }
    }
    // Cascades remove only consent evidence and position references, never source GPS or check-ins.
    db("DELETE FROM follow_gps_sharing_periods WHERE closed_at_utc<DATE_SUB(UTC_TIMESTAMP(3),INTERVAL 90 DAY) ORDER BY closed_at_utc,id LIMIT " & cap);
    db("DELETE FROM follow_gps_consent_receipts WHERE period_id IS NULL AND decided_at_utc<DATE_SUB(UTC_TIMESTAMP(3),INTERVAL 90 DAY) ORDER BY decided_at_utc,id LIMIT " & cap);
  }
}
