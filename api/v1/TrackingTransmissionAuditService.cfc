component output=false {
  variables.datasource = "fpw";
  variables.maxItems = 100;
  variables.limitedPerWindow = 120;
  variables.reasons = "REQUEST_TOO_LARGE,METHOD_NOT_ALLOWED,INVALID_JSON,SERVER_ERROR,STORAGE_UNAVAILABLE,TOKEN_INVALID,"
    & "TOKEN_REVOKED,TOKEN_EXPIRED,TOKEN_MISSING,REPAIR_REQUIRED,COMPANION_SCOPE_DENIED,NOT_LOGGED_IN,"
    & "AUTH_REQUIRED,FORBIDDEN,INVALID_BATCH,BATCH_TOO_LARGE,INVALID_SESSION_ID,SESSION_NOT_FOUND,"
    & "SESSION_CLOSED,AUTHORIZATION_EXPIRED,DRAIN_EXPIRED,TRIP_INVALIDATED,NO_ELIGIBLE_TRIP,MULTIPLE_ACTIVE_TRIPS,"
    & "TRIP_CONTEXT_CONFLICT,INVALID_SAMPLE,INVALID_SAMPLE_ID,INVALID_CAPTURE_TIME,INVALID_LATITUDE,INVALID_LONGITUDE,"
    & "INVALID_ACCURACY,INVALID_SPEED,INVALID_COURSE,SAMPLE_ID_CONFLICT,CAPTURE_BEFORE_START,CAPTURE_AFTER_STOP,"
    & "CAPTURE_TOO_OLD,CAPTURE_IN_FUTURE,CAPTURE_AFTER_AUTHORIZATION,CAPTURE_BEFORE_INTENT,TRIP_ACCESS_DENIED,TRIP_UNAVAILABLE,"
    & "DEVICE_UNAVAILABLE,SHARING_PERIOD_INVALID,PUBLICATION_DISABLED,PUBLICATION_INTENT_EXPIRED,PUBLICATION_INTENT_INVALID,SUBMISSION_PAYLOAD_CONFLICT,"
    & "WEB_CHECKIN_UNCONFIRMED,MOBILE_CHECKIN_UNCONFIRMED,WEB_SUBMISSION_ID_REQUIRED,INVALID_WEB_OPERATION,INVALID_MOBILE_OPERATION,DUPLICATE_FAILED,"
    & "DUPLICATE_PENDING,DUPLICATE_RACE_UNRESOLVED,COMPANION_EVENT_NOT_FOUND,COMPANION_EVENT_WRITE_FAILED,COMPANION_MODEL_UNAVAILABLE,CANONICAL_CHECKIN_FAILED,"
    & "CANONICAL_CHECKIN_EXCEPTION,INVALID_STATUS,UNSUPPORTED_STATUS,INVALID_CHECKIN_CONTEXT,INVALID_DEVICE,INVALID_LOCATION,"
    & "INVALID_USER_ID,ACTIVE_PLAN_MISMATCH,FLOAT_PLAN_ID_REQUIRED,MOBILE_SUBMISSION_ID_REQUIRED,MOBILE_SUBMISSION_ID_TOO_LONG,NOTE_TOO_LONG,"
    & "ROUTE_REQUIRED,NOT_FOUND,NO_ACTIVE_PLAN,CSRF_INVALID,ORIGIN_INVALID,GPS_FIX_REQUIRED,"
    & "CLOSE_TRIP_BLOCKED,WEB_NOTIFICATION_PENDING,SUBMISSION_UNAVAILABLE,TRIP_ACCESS_RECORD_MISSING,INVALID_OFFLINE_CREATED_AT,PRE_DEPARTURE_DELAY_REQUIRES_NEW_TIME,"
    & "PRE_DEPARTURE_PLAN_CHANGE_REQUIRES_UPDATE,PRE_DEPARTURE_SECURE_NOT_ALLOWED,PRE_DEPARTURE_ASSISTANCE_REQUIRES_START,INVALID_WEB_CHECKIN,FLOAT_PLAN_TARGET_CONFLICT";

  public any function init(string datasource="fpw") {
    variables.datasource = arguments.datasource;
    return this;
  }

  private boolean function enabled() {
    return new fpw.api.v1.StripeConfigService().isTrackingAuditEnabled();
  }

  public struct function clock(string endpoint="") {
    try {
      var system=createObject("java","java.lang.System");
      var receipt=system.currentTimeMillis();
      var tick=system.nanoTime();
      // Calling a remote CFC method from another CF template is still an internal call.
      if (len(arguments.endpoint)) {
        var routes={MAIN="/api/v1/floatplan.cfc",COMPANION="/api/v1/companion.cfc",TRACKING="/api/v1/companiontracking.cfc"};
        var script=structKeyExists(cgi,"script_name") ? lCase(toString(cgi.script_name)) : "";
        if (!structKeyExists(routes,arguments.endpoint) || right(script,len(routes[arguments.endpoint]))!=routes[arguments.endpoint]) return {};
      }
      var on=enabled();
      if (!structKeyExists(application,"trackingAuditObservedState") || application.trackingAuditObservedState!=on) {
        lock name="fpw.trackingAudit.observedState" type="exclusive" timeout="1" {
          if (!structKeyExists(application,"trackingAuditObservedState") || application.trackingAuditObservedState!=on) {
            coverage(on ? "ENABLED" : "DISABLED");
            application.trackingAuditObservedState=on;
          }
        }
      }
      if (on) return {receivedMs=receipt,startTick=tick,attemptId=createObject("java","java.util.UUID").randomUUID().toString()};
    } catch(any unavailable) { coverage("CLOCK_FAILED"); }
    return {};
  }

  // CF's file log is independent of SQL. Coalesce identical incidents per minute per CF application.
  public void function coverage(required string stage) {
    try {
      if (!listFind("ENABLED,DISABLED,CLOCK_FAILED,REQUEST_INSERT_FAILED,ITEM_INSERT_FAILED,FINALIZATION_FAILED,SUPPRESSED,PURGE_FAILED,OBSERVATION_FAILED,GPS_LINK_LOOKUP_FAILED",arguments.stage)) return;
      var nowMs=createObject("java","java.lang.System").currentTimeMillis();
      var announce=false;
      var priorCount=0;
      lock name="fpw.trackingAudit.coverage" type="exclusive" timeout="1" {
        if (!structKeyExists(application,"trackingAuditCoverage")) application.trackingAuditCoverage={};
        var counters=application.trackingAuditCoverage;
        if (!structKeyExists(counters,arguments.stage) || nowMs-counters[arguments.stage].start>=60000 || listFind("ENABLED,DISABLED",arguments.stage)) {
          if (structKeyExists(counters,arguments.stage)) priorCount=counters[arguments.stage].count;
          counters[arguments.stage]={start=nowMs,count=0};
          announce=true;
        }
        counters[arguments.stage].count++;
      }
      if (announce) writeLog(file="tracking-audit",type="information",text="TRACKING_AUDIT " & arguments.stage & " previous_window_count=" & priorCount);
    } catch(any loggingUnavailable) {}
  }

  private boolean function admitLimited(required string endpoint,required numeric nowMs) {
    var allowed=false;
    lock name="fpw.trackingAudit.budget" type="exclusive" timeout="1" {
      if (!structKeyExists(application,"trackingAuditBudgets")) application.trackingAuditBudgets={};
      var buckets=application.trackingAuditBudgets;
      if (!structKeyExists(buckets,arguments.endpoint) || arguments.nowMs-buckets[arguments.endpoint].start>=300000) {
        buckets[arguments.endpoint]={start=arguments.nowMs,count=0};
      }
      if (buckets[arguments.endpoint].count<variables.limitedPerWindow) {
        buckets[arguments.endpoint].count++;
        allowed=true;
      }
    }
    return allowed;
  }

  private string function sqlUtc(required numeric epochMs) {
    var instant=createObject("java","java.time.Instant").ofEpochMilli(javaCast("long",arguments.epochMs));
    return createObject("java","java.time.format.DateTimeFormatter").ofPattern("yyyy-MM-dd HH:mm:ss.SSS")
      .withZone(createObject("java","java.time.ZoneOffset").UTC).format(instant);
  }

  private struct function arg(required any value,string type="varchar") {
    return {value=arguments.value,cfsqltype="cf_sql_" & arguments.type,null=!len(toString(arguments.value))};
  }

  private string function scalar(required struct src,required string key) {
    if (structKeyExists(arguments.src,arguments.key) && isSimpleValue(arguments.src[arguments.key])) return trim(toString(arguments.src[arguments.key]));
    return "";
  }

  private string function positiveId(required struct src,required string key) {
    var raw=scalar(arguments.src,arguments.key);
    return reFind("^[1-9][0-9]{0,18}$",raw) ? raw : "";
  }

  private string function safeReason(required struct src) {
    var raw=uCase(scalar(arguments.src,"reason"));
    if (!len(raw)) return "";
    return listFind(variables.reasons,raw) ? raw : "OTHER";
  }

  // Only called from an external handler before it enters operational service transactions.
  public void function begin(required struct ctx,required string endpoint,struct auth={},string category="CAPTAIN_CHECKIN",boolean limited=false) {
    if (!structKeyExists(arguments.ctx,"attemptId") || !listFind("MAIN,COMPANION,TRACKING",arguments.endpoint)
        || !listFind("CAPTAIN_CHECKIN,GPS_BATCH,ARRIVAL,UNKNOWN",arguments.category) || structKeyExists(arguments.ctx,"began")) return;
    try {
      arguments.ctx.began=true;
      var uid=positiveId(arguments.auth,"userId");
      var authenticated=structKeyExists(arguments.auth,"SUCCESS") && arguments.auth.SUCCESS && len(uid)>0;
      arguments.ctx.endpoint=arguments.endpoint;
      arguments.ctx.limitedReserved=!authenticated || arguments.limited;
      if (arguments.ctx.limitedReserved && !admitLimited(arguments.endpoint,arguments.ctx.receivedMs)) {
        coverage("SUPPRESSED");
        return;
      }
      var device=authenticated ? positiveId(arguments.auth,"companionDeviceId") : "";
      var version=len(device) ? scalar(arguments.auth,"appVersion") : "";
      var platform=len(device) ? scalar(arguments.auth,"devicePlatform") : "";
      if (!reFind("^[0-9][0-9A-Za-z.+_-]{0,39}$",version)) version="";
      if (!listFindNoCase("ios,android,web",platform)) platform="";
      arguments.ctx.userId=authenticated ? uid : "";
      arguments.ctx.companionDeviceId=device;
      arguments.ctx.authenticated=authenticated;
      arguments.ctx.category=arguments.category;
      var source=authenticated ? (arguments.endpoint=="MAIN" ? "MAIN_APP" : "COMPANION_APP") : "UNKNOWN";
      var action=arguments.endpoint=="TRACKING" ? "batch" : "checkin";
      var method=arguments.endpoint=="TRACKING" ? "AUTOMATIC" : "CAPTAIN_INITIATED";
      queryExecute("INSERT INTO tracking_audit_requests
        (attempt_id,received_at_utc,application_source,tracking_method,endpoint,action,event_category,user_id,companion_device_id,app_version,device_platform,created_at_utc)
        VALUES (:uuid,:received,:source,:method,:endpoint,:action,:category,:uid,:device,:version,:platform,UTC_TIMESTAMP(3))",
        {uuid=arg(arguments.ctx.attemptId),received=arg(sqlUtc(arguments.ctx.receivedMs)),source=arg(source),method=arg(method),
        endpoint=arg(arguments.endpoint),action=arg(action),category=arg(arguments.category),uid=arg(authenticated ? uid : "","integer"),
        device=arg(device,"bigint"),version=arg(version),platform=arg(lCase(platform))},
        {datasource=variables.datasource,timeout=2,result="local.insertInfo"});
      arguments.ctx.requestId=local.insertInfo.generatedKey;
    } catch(any diagnosticFailure) { coverage("REQUEST_INSERT_FAILED"); }
  }

  private string function deviceTime(required struct item,required string key) {
    var raw=scalar(arguments.item,arguments.key);
    if (!len(raw) || len(raw)>35) return "";
    try {
      var t=createObject("java","java.time.Instant").parse(raw);
      var time=sqlUtc(t.toEpochMilli());
      if (len(time)==23 && val(left(time,4))>=1000) return time;
    } catch(any invalidTime) {}
    return "";
  }

  // All item INSERTs and the parent completion are atomic, in a diagnostic-only transaction.
  // An interrupted/failing finalizer leaves the independently committed UNKNOWN request.
  public void function finish(required struct ctx,required struct obs,required numeric httpStatus) {
    if (!structKeyExists(arguments.ctx,"requestId") || structKeyExists(arguments.ctx,"finalized")) return;
    var failureStage="FINALIZATION_FAILED";
    try {
      var system=createObject("java","java.lang.System");
      var completed=sqlUtc(system.currentTimeMillis());
      var duration=max(0,fix((system.nanoTime()-arguments.ctx.startTick)/1000000));
      var dispositions="ACCEPTED,DUPLICATE,REJECTED,FAILED,UNKNOWN";
      var outcome=uCase(scalar(arguments.obs,"outcome"));
      if (!listFind(dispositions & ",PARTIAL",outcome)) outcome="UNKNOWN";
      // A well-formed authenticated request can still be wholly rejected by the writer.
      // Allocate its diagnostic budget only once the operational decision is authoritative.
      if (outcome=="REJECTED" && !arguments.ctx.limitedReserved &&
          !admitLimited(arguments.ctx.endpoint,system.currentTimeMillis())) {
        coverage("SUPPRESSED");
        queryExecute("DELETE FROM tracking_audit_requests WHERE id=:id AND completed_at_utc IS NULL",
          {id=arg(arguments.ctx.requestId,"bigint")},{datasource=variables.datasource,timeout=2});
        arguments.ctx.finalized=true;
        return;
      }
      var typed=arguments.ctx.category;
      var itemType=typed=="GPS_BATCH" ? "GPS_SAMPLE" : typed;
      var known=structKeyExists(arguments.obs,"items") && isArray(arguments.obs.items);
      if (known && arrayLen(arguments.obs.items)>variables.maxItems) throw(type="TrackingAudit.TooManyItems");
      var counts={ACCEPTED=0,DUPLICATE=0,REJECTED=0,FAILED=0,UNKNOWN=0};
      var entries=[];
      var itemParams={};
      var authed=arguments.ctx.authenticated;
      if (known) {
        var i=0;
        for (var it in arguments.obs.items) {
          i++;
          var disposition=uCase(scalar(it,"disposition"));
          if (!listFind(dispositions,disposition)) disposition="UNKNOWN";
          counts[disposition]++;
          var sample=scalar(it,"clientSampleId");
          var mobile=scalar(it,"mobileSubmissionId");
          var web=scalar(it,"webSubmissionReference");
          itemParams["d"&i]=arg(disposition);
          itemParams["r"&i]=arg(safeReason(it));
          itemParams["s"&i]=arg(authed && auditGpsUuid(sample) ? lCase(sample) : "");
          itemParams["m"&i]=arg(authed && reFindNoCase("^(fpw-mobile-)?[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$",mobile) ? lCase(mobile) : "");
          itemParams["w"&i]=arg(authed && auditGpsUuid(web) ? lCase(web) : "");
          itemParams["c"&i]=arg(authed ? deviceTime(it,"capturedAtUtc") : "");
          itemParams["e"&i]=arg(authed ? deviceTime(it,"deviceEventAtUtc") : "");
          itemParams["l"&i]=arg(authed ? positiveId(it,"locationSampleId") : "","bigint");
          itemParams["b"&i]=arg(authed ? positiveId(it,"companionEventId") : "","bigint");
          itemParams["k"&i]=arg(authed ? positiveId(it,"canonicalEventId") : "","bigint");
          arrayAppend(entries,"(:requestId," & i & ",:itemType,:d"&i&",:r"&i&",:s"&i&",:m"&i&",:w"&i&",:c"&i&",:e"&i&",:l"&i&",:b"&i&",:k"&i&",UTC_TIMESTAMP(3))");
        }
      }
      var batch=scalar(arguments.obs,"batchId");
      var params={requestId=arg(arguments.ctx.requestId,"bigint"),completed=arg(completed),duration=arg(duration,"bigint"),
        outcome=arg(outcome),reason=arg(safeReason(arguments.obs)),status=arg(arguments.httpStatus>=100 && arguments.httpStatus<=599 ? arguments.httpStatus : "","integer"),
        trip=arg(authed ? positiveId(arguments.obs,"floatplanId") : "","integer"),
        sessionId=arg(authed ? positiveId(arguments.obs,"trackingSessionId") : "","bigint"),
        batch=arg(authed && auditGpsUuid(batch) ? lCase(batch) : ""),n=arg(known ? arrayLen(entries) : "","integer")};
      for (var key in counts) params[key]=arg(known ? counts[key] : "","integer");
      transaction {
        if (arrayLen(entries)) {
          failureStage="ITEM_INSERT_FAILED";
          itemParams.requestId=params.requestId;
          itemParams.itemType=arg(itemType);
          queryExecute("INSERT INTO tracking_audit_items
            (request_id,item_ordinal,item_type,disposition,reason_code,client_sample_id,mobile_submission_id,web_submission_reference,
             captured_at_utc,device_event_at_utc,location_sample_id,companion_event_id,canonical_event_id,created_at_utc)
            VALUES " & arrayToList(entries),itemParams,{datasource=variables.datasource,timeout=2});
        }
        failureStage="FINALIZATION_FAILED";
        queryExecute("UPDATE tracking_audit_requests SET completed_at_utc=:completed,processing_ms=:duration,floatplan_id=:trip,tracking_session_id=:sessionId,
          batch_id=:batch,outcome=:outcome,reason_code=:reason,http_status=:status,item_count=:n,accepted_count=:ACCEPTED,duplicate_count=:DUPLICATE,
          rejected_count=:REJECTED,failed_count=:FAILED,unknown_count=:UNKNOWN WHERE id=:requestId AND completed_at_utc IS NULL",
          params,{datasource=variables.datasource,timeout=2});
      }
      arguments.ctx.finalized=true;
    } catch(any diagnosticFailure) { coverage(failureStage); }
  }

  public struct function purge(numeric batchSize=100) {
    var result={success=false,deletedRequests=0,deletedItems=0};
    if (arguments.batchSize<1 || arguments.batchSize>500 || int(arguments.batchSize)!=arguments.batchSize) return result;
    try {
      var opt={datasource=variables.datasource,timeout=3};
      transaction {
        var expired=queryExecute("SELECT id FROM tracking_audit_requests
          WHERE received_at_utc<DATE_SUB(UTC_TIMESTAMP(3),INTERVAL 90 DAY)
          ORDER BY received_at_utc,id LIMIT " & int(arguments.batchSize) & " FOR UPDATE",{},opt);
        if (expired.recordCount) {
          var ids={ids={value=valueList(expired.id),list=true,cfsqltype="cf_sql_bigint"}};
          var links=queryExecute("SELECT COUNT(*) AS n FROM tracking_audit_items WHERE request_id IN (:ids)",ids,opt);
          queryExecute("DELETE FROM tracking_audit_requests WHERE id IN (:ids)",ids,opt);
          result.deletedRequests=expired.recordCount;
          result.deletedItems=links.n[1];
        }
      }
      result.success=true;
    } catch(any diagnosticFailure) {
      coverage("PURGE_FAILED");
      return {success=false,deletedRequests=0,deletedItems=0};
    }
    return result;
  }

  // A manual observation is attached only to a verified external check-in dispatch.
  // Business services append numeric references after their own transaction succeeds.
  public void function prepareManual(required struct ctx, required string endpoint, required string action,
      required any body, required boolean parsed, required struct auth) {
    if (structIsEmpty(arguments.ctx) || arguments.action != "checkin") return;
    var b = isStruct(arguments.body) ? arguments.body : {};
    // Receipt recovery can resume notification delivery, but submits no new captain action.
    if (arguments.endpoint == "MAIN" && isReceiptRecovery(b)) return;

    var isAuthenticated = structKeyExists(arguments.auth,"SUCCESS") && arguments.auth.SUCCESS;
    var category = "CAPTAIN_CHECKIN";
    if (arguments.endpoint == "MAIN") {
      if (!arguments.parsed) category = "UNKNOWN";
      else if (!structKeyExists(b,"webSubmissionId") && !structKeyExists(b,"publicationIntent") &&
          !structKeyExists(b,"sharingPeriodId") &&
          ((structKeyExists(b,"status") && isSimpleValue(b.status) && trim(toString(b.status)) == "Arrived") ||
           ((!structKeyExists(b,"status") || (isSimpleValue(b.status) && !len(trim(toString(b.status))))) && !structKeyExists(b,"note"))))
        category = "ARRIVAL";
    }
    var identifiable = arguments.parsed && (structKeyExists(b,"status") || structKeyExists(b,"mobileSubmissionId") ||
        structKeyExists(b,"webSubmissionId") || category == "ARRIVAL" || structKeyExists(b,"note"));
    arguments.ctx.manualAttempted = true;
    begin(arguments.ctx,arguments.endpoint,arguments.auth,category,!isAuthenticated || !identifiable);
    if (!structKeyExists(arguments.ctx,"requestId")) return;
    var observation = {category=category, hasItem=identifiable, item={}, times={}, authenticated=isAuthenticated};
    if (identifiable && isAuthenticated) {
      var uuidPattern = "^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$";
      if (arguments.endpoint == "MAIN" && structKeyExists(b,"webSubmissionId") && isSimpleValue(b.webSubmissionId) &&
          reFindNoCase(uuidPattern,toString(b.webSubmissionId)))
        observation.item.webSubmissionReference = lCase(toString(b.webSubmissionId));
      if (arguments.endpoint == "COMPANION" && structKeyExists(b,"mobileSubmissionId") && isSimpleValue(b.mobileSubmissionId) &&
          reFindNoCase("^(fpw-mobile-)?" & removeChars(uuidPattern,1,1),toString(b.mobileSubmissionId)))
        observation.item.mobileSubmissionId = lCase(toString(b.mobileSubmissionId));
      if (structKeyExists(b,"location") && isStruct(b.location) && structKeyExists(b.location,"capturedAtUtc"))
        putManualUtc(observation.times,"capturedAtUtc",b.location.capturedAtUtc);
      if (arguments.endpoint == "COMPANION" && structKeyExists(b,"offlineCreatedAtUtc"))
        putManualUtc(observation.times,"deviceEventAtUtc",b.offlineCreatedAtUtc);
    }
    arguments.ctx.manual = observation;
    request.fpwManualAudit = observation;
  }

  private boolean function isReceiptRecovery(required struct body) {
    var b=arguments.body;
    if (!structKeyExists(b,"reconcileOnly") || !isBoolean(b.reconcileOnly) || serializeJSON(b.reconcileOnly)!="true" ||
        !structKeyExists(b,"webSubmissionId") || !isSimpleValue(b.webSubmissionId) ||
        !reFindNoCase("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",toString(b.webSubmissionId)) ||
        !structKeyExists(b,"floatPlanId") || !isSimpleValue(b.floatPlanId) ||
        !reFind("^[1-9][0-9]{0,9}$",toString(b.floatPlanId))) return false;
    for (var key in b) {
      if (!listFindNoCase("floatPlanId,webSubmissionId,reconcileOnly,csrfToken",key)) return false;
    }
    return true;
  }

  private void function putManualUtc(required struct item, required string field, required any raw) {
    if (!isSimpleValue(arguments.raw) || len(arguments.raw)>35 ||
        !reFindNoCase("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]{1,9})?(Z|[+-][0-9]{2}:[0-9]{2})$",arguments.raw)) return;
    try {
      var instant = createObject("java","java.time.Instant").parse(toString(arguments.raw));
      var formatter = createObject("java","java.time.format.DateTimeFormatter").ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'")
          .withZone(createObject("java","java.time.ZoneId").of("UTC"));
      arguments.item[arguments.field] = formatter.format(instant);
    } catch (any invalidTime) {}
  }

  // Main rejects anonymous sessions before decoding a multiplexed body. Inspect only
  // a bounded already-received JSON body for action routing after that rejection.
  public void function deniedManual(required struct ctx, required string endpoint, required any explicitAction, struct auth={SUCCESS=false}) {
    if (structIsEmpty(arguments.ctx) || !isSimpleValue(arguments.explicitAction)) return;
    var action = lCase(trim(toString(arguments.explicitAction)));
    if (len(action) && action!="checkin") return;
    var body = {};
    var parsed = false;
    if (structKeyExists(cgi,"content_length") && isNumeric(cgi.content_length) &&
        val(cgi.content_length)>0 && val(cgi.content_length)<=65536) {
      try {
        var raw = toString(getHttpRequestData().content);
        if (len(raw)<=65536) {
          var candidate = deserializeJSON(raw);
          if (isStruct(candidate)) {body=candidate; parsed=true;}
        }
      } catch (any unavailableBody) {}
    }
    if (!len(action) && structKeyExists(body,"action") && isSimpleValue(body.action))
      action=lCase(trim(toString(body.action)));
    prepareManual(arguments.ctx,arguments.endpoint,action,body,parsed,arguments.auth);
  }

  public void function finishManual(required struct ctx, required struct result, required numeric handlerStatus) {
    if (!structKeyExists(arguments.ctx,"manual")) return;
    var m = arguments.ctx.manual;
    var r = arguments.result;
    // The handler supplies its selected status; Adobe CF does not expose it on every servlet wrapper.
    var status = arguments.handlerStatus;
    var code = structKeyExists(r,"ERROR") && isSimpleValue(r.ERROR) ? uCase(toString(r.ERROR)) : "";
    if (structKeyExists(r,"ERROR") && isStruct(r.ERROR) && structKeyExists(r.ERROR,"CODE") && isSimpleValue(r.ERROR.CODE))
      code=uCase(toString(r.ERROR.CODE));
    var outcome = "UNKNOWN";
    var hasSuccess = structKeyExists(r,"SUCCESS") && isBoolean(r.SUCCESS);
    if (len(code) && listFind("SERVER_ERROR,CANONICAL_CHECKIN_FAILED,CANONICAL_CHECKIN_EXCEPTION,COMPANION_EVENT_WRITE_FAILED",code)) outcome="FAILED";
    else if (structKeyExists(m,"disposition")) outcome=m.disposition;
    else if (listFind("DUPLICATE_PENDING,DUPLICATE_FAILED",code) ||
        (structKeyExists(r,"duplicate") && isBoolean(r.duplicate) && r.duplicate)) outcome="DUPLICATE";
    else if (hasSuccess && r.SUCCESS) outcome="ACCEPTED";
    else if (len(code) && listFind("WEB_CHECKIN_UNCONFIRMED,MOBILE_CHECKIN_UNCONFIRMED,COMPANION_EVENT_NOT_FOUND,DUPLICATE_RACE_UNRESOLVED,COMPANION_MODEL_UNAVAILABLE",code)) outcome="UNKNOWN";
    else if (!m.authenticated || (len(code) && status>=400 && status<500) ||
        (len(code) && reFind("^(INVALID_|UNSUPPORTED_|PRE_DEPARTURE_|NO_ACTIVE_|ACTIVE_PLAN_|COMPANION_TOKEN_|COMPANION_SCOPE_|CSRF_|ORIGIN_|METHOD_|TRIP_ACCESS_|SUBMISSION_PAYLOAD_|CLOSE_TRIP_BLOCKED$)",code)) ||
        (len(code) && listFind("NOT_FOUND,NOT_LOGGED_IN,AUTH_REQUIRED,TRIP_UNAVAILABLE,ROUTE_REQUIRED,FLOAT_PLAN_TARGET_CONFLICT,FLOAT_PLAN_ID_REQUIRED,MOBILE_SUBMISSION_ID_REQUIRED,MOBILE_SUBMISSION_ID_TOO_LONG,NOTE_TOO_LONG,WEB_SUBMISSION_ID_REQUIRED,GPS_FIX_REQUIRED",code))) outcome="REJECTED";
    var obs={outcome=outcome,category=m.category,reason=code};
    if (structKeyExists(m,"floatplanId")) obs.floatplanId=m.floatplanId;
    if (m.hasItem) {
      var item = m.item;
      if (structKeyExists(m,"validCapture") && m.validCapture && structKeyExists(m.times,"capturedAtUtc"))
        item.capturedAtUtc=m.times.capturedAtUtc;
      if (structKeyExists(m,"validDeviceTime") && m.validDeviceTime && structKeyExists(m.times,"deviceEventAtUtc"))
        item.deviceEventAtUtc=m.times.deviceEventAtUtc;
      item.disposition=structKeyExists(m,"disposition") ? m.disposition : outcome;
      item.reason=code;
      obs.items=[item];
    }
    if (structKeyExists(m,"lostEvidence")) coverage("OBSERVATION_FAILED");
    structDelete(request,"fpwManualAudit");
    finish(arguments.ctx,obs,status);
  }

  // This bounded shape check only selects diagnostic admission and never accepts/rejects GPS.
  public boolean function isAuditBatchEnvelope(required struct payload) {
    return structKeyExists(arguments.payload,"samples") && isArray(arguments.payload.samples)
      && arrayLen(arguments.payload.samples)>=1 && arrayLen(arguments.payload.samples)<=100
      && structKeyExists(arguments.payload,"batchId") && auditGpsUuid(arguments.payload.batchId)
      && structKeyExists(arguments.payload,"trackingSessionId") && isSimpleValue(arguments.payload.trackingSessionId)
      && reFind("^[1-9][0-9]{0,18}$",toString(arguments.payload.trackingSessionId))>0;
  }

  private boolean function auditGpsUuid(required any value) {
    return isSimpleValue(arguments.value)
      && reFindNoCase("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",toString(arguments.value))>0;
  }

  // Observe the returned, committed acknowledgement after CompanionTrackingService.handle exits.
  // Rejections identify zero-based positions. For a repeated accepted UUID, the insert always
  // precedes any duplicate of that UUID during the locked, sequential ingestion transaction.
  public struct function automaticObservation(required struct payload,required struct response,required numeric status,struct ctx={}) {
    var reply = arguments.response;
    if (!structKeyExists(reply,"SUCCESS") || !reply.SUCCESS) {
      var failure = {outcome=arguments.status>=500 ? "FAILED" : "REJECTED"};
      if (structKeyExists(reply,"ERROR") && isSimpleValue(reply.ERROR)) failure.reason=reply.ERROR;
      // These refusals follow the operational owner/device-scoped session load. Reconfirm
      // that relationship, since an error response omits authenticated session metadata.
      if (structKeyExists(failure,"reason") && listFind(
          "SESSION_CLOSED,TRIP_INVALIDATED,AUTHORIZATION_EXPIRED,DRAIN_EXPIRED,NO_ELIGIBLE_TRIP,MULTIPLE_ACTIVE_TRIPS,INVALID_BATCH,BATCH_TOO_LARGE",failure.reason)
          && len(positiveId(arguments.ctx,"userId")) && len(positiveId(arguments.ctx,"companionDeviceId"))
          && len(positiveId(arguments.payload,"trackingSessionId"))) {
        try {
          var owned=queryExecute("SELECT id,floatplan_id FROM companion_tracking_sessions
            WHERE id=:sid AND user_id=:uid AND companion_device_id=:device",
            {sid=arg(arguments.payload.trackingSessionId,"bigint"),uid=arg(arguments.ctx.userId,"integer"),
             device=arg(arguments.ctx.companionDeviceId,"bigint")},{datasource=variables.datasource,timeout=2});
          if (owned.recordCount==1) {
            failure.trackingSessionId=toString(owned.id[1]);
            failure.floatplanId=toString(owned.floatplan_id[1]);
          }
        } catch (any lookupFailure) { coverage("GPS_LINK_LOOKUP_FAILED"); }
      }
      return failure;
    }

    if (!isAuditBatchEnvelope(arguments.payload) || !structKeyExists(reply,"acceptedSampleIds")
       || !structKeyExists(reply,"duplicateSampleIds") || !structKeyExists(reply,"rejectedSamples")) {
      return {outcome="UNKNOWN"};
    }
    var result = {
      trackingSessionId=reply.trackingSessionId,floatplanId=reply.floatPlanId,
      batchId=reply.batchId,items=[],outcome="UNKNOWN"
    };
    var accepted = {};
    var duplicates = {};
    var rejectedByOrdinal = {};
    for (var sampleId in reply.acceptedSampleIds) accepted[sampleId]=true;
    for (var duplicateId in reply.duplicateSampleIds) {
      if (!structKeyExists(duplicates,duplicateId)) duplicates[duplicateId]=0;
      duplicates[duplicateId]++;
    }
    for (var rejection in reply.rejectedSamples) rejectedByOrdinal[rejection.index+1]=rejection;

    var uniqueIds = {};
    var dispositions = {};
    for (var ordinal=1;ordinal<=arrayLen(arguments.payload.samples);ordinal++) {
      var item={disposition="UNKNOWN"};
      if (structKeyExists(rejectedByOrdinal,ordinal)) {
        var rejected = rejectedByOrdinal[ordinal];
        item.disposition="REJECTED";
        item.reason=rejected.reason;
        if (structKeyExists(rejected,"clientSampleId")) item.clientSampleId=rejected.clientSampleId;
      } else if (arrayIsDefined(arguments.payload.samples,ordinal) && !isNull(arguments.payload.samples[ordinal])
          && isStruct(arguments.payload.samples[ordinal]) && structKeyExists(arguments.payload.samples[ordinal],"clientSampleId")
          && auditGpsUuid(arguments.payload.samples[ordinal].clientSampleId)) {
        var id=lCase(arguments.payload.samples[ordinal].clientSampleId);
        if (structKeyExists(accepted,id)) {
          item.disposition="ACCEPTED";
          structDelete(accepted,id);
        } else if (structKeyExists(duplicates,id) && duplicates[id]>0) {
          item.disposition="DUPLICATE";
          duplicates[id]--;
        }
        if (item.disposition!="UNKNOWN") {
          item.clientSampleId=id;
          item.capturedAtUtc=arguments.payload.samples[ordinal].capturedAtUtc;
          uniqueIds[id]=true;
        }
      }
      // Only an operationally validated acquisition timestamp can be attached to a rejected
      // sample. These reasons are returned after normalizeSample validates the full sample.
      if (item.disposition=="REJECTED" && structKeyExists(item,"reason")
           && (left(item.reason,8)=="CAPTURE_" || item.reason=="SAMPLE_ID_CONFLICT")
           && arrayIsDefined(arguments.payload.samples,ordinal) && isStruct(arguments.payload.samples[ordinal])) {
        item.capturedAtUtc=arguments.payload.samples[ordinal].capturedAtUtc;
      }
      dispositions[item.disposition]=true;
      arrayAppend(result.items,item);
    }
    result.outcome=structCount(dispositions)==1 ? structKeyList(dispositions) : "PARTIAL";
    if (!structIsEmpty(uniqueIds)) {
      try {
        var rows=queryExecute("SELECT id,client_sample_id
          FROM companion_location_samples WHERE tracking_session_id=:sid AND client_sample_id IN (:sampleIds)",
          {sid={value=result.trackingSessionId,cfsqltype="cf_sql_bigint"},
           sampleIds={value=lCase(structKeyList(uniqueIds)),cfsqltype="cf_sql_varchar",list=true}},
          {datasource=variables.datasource,timeout=2});
        var refs={};
        for (var row in rows) {
          refs[row.client_sample_id]=toString(row.id);
        }
        for (var linked in result.items) {
          if ((linked.disposition=="ACCEPTED" || linked.disposition=="DUPLICATE")
              && structKeyExists(refs,linked.clientSampleId)) {
            linked.locationSampleId=refs[linked.clientSampleId];
          }
        }
      } catch (any lookupFailure) {
        coverage("GPS_LINK_LOOKUP_FAILED");
      }
    }
    return result;
  }
}
