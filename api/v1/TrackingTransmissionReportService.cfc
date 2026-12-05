component output=false {
    variables.datasource = "fpw";
    variables.exportLimit = 5000;

    // This component exposes no remote methods. All report actions enter through the guarded GET page.
    public struct function readReport(required struct input) {
        if (!structKeyExists(request, "fpwAdminAuthorization") ||
            !isStruct(request.fpwAdminAuthorization) ||
            !(request.fpwAdminAuthorization.authorized ?: false) ||
            !structKeyExists(session, "user") || !isStruct(session.user)) {
            throw(type="FPW.TrackingReport.Forbidden", message="ADMIN_REQUIRED");
        }
        var identity = new fpw.api.v1.AdminAuthorizationService().init(variables.datasource)
            .authorizeCurrentSession(session.user);
        if (!identity.authorized || identity.userId != request.fpwAdminAuthorization.userId) {
            throw(type="FPW.TrackingReport.Forbidden", message="ADMIN_REQUIRED");
        }

        var f = reportFilter(arguments.input);
        var health = storageState();
        if (health.storage != "AVAILABLE") {
            return {status=503, code=health.storage, message="Transmission audit unavailable.", health=health};
        }

        var result = {};
        // A batch may finalize during a refresh. Every panel within a response must see one snapshot.
        transaction isolation="repeatable_read" {
            var boundary = rows("SELECT CAST(COALESCE(MAX(id),0) AS CHAR) AS latestId FROM tracking_audit_requests", {})[1].latestId;
            if (!len(f.anchorId)) {
                f.anchorId = toString(boundary);
                f.requestWhere &= " AND r.id <= :reportSnapshotId";
                f.params.reportSnapshotId = {value=f.anchorId, cfsqltype="cf_sql_decimal", scale=0};
            }
            result = readAction(f, health);
            if (listFindNoCase("report,list", f.action)) {
                result.newMatchingTransmissions = 0;
                if (structKeyExists(arguments.input,"anchorId") && len(arguments.input.anchorId) &&
                    (len(toString(boundary)) > len(f.anchorId) ||
                    (len(toString(boundary)) == len(f.anchorId) && compare(toString(boundary),f.anchorId)>0))) {
                    // Refresh the indicator independently of the anchored page and its rolling time window.
                    var latestInput = duplicate(arguments.input);
                    structDelete(latestInput, "anchorId");
                    structDelete(latestInput, "asOfUtc");
                    var fresh = reportFilter(latestInput);
                    fresh.params.afterAnchor = {value=f.anchorId, cfsqltype="cf_sql_varchar"};
                    result.newMatchingTransmissions = rows("SELECT COUNT(*) AS n " & requestFrom()
                        & " WHERE (" & fresh.requestWhere & ") AND r.id > CAST(:afterAnchor AS UNSIGNED)",
                        fresh.params)[1].n;
                }
            }
            result.anchorId = f.anchorId;
            result.latestId = toString(boundary);
            result.asOfUtc = f.asOfUtc;
            result.timezone = f.timezone;
        }
        return result;
    }

    private struct function readAction(required struct f, required struct health) {
        var output = {status=200, code="OK"};
        switch (arguments.f.action) {
            case "health":
                output.health = fullHealth(arguments.health);
                break;
            case "report":
                output.health = fullHealth(arguments.health);
                output.summary = reportSummary(arguments.f);
                output.chart = reportChart(arguments.f);
                output.breakdown = reportBreakdown(arguments.f);
                output.list = reportList(arguments.f);
                break;
            case "list": output.list = reportList(arguments.f); break;
            case "summary": output.summary = reportSummary(arguments.f); break;
            case "chart": output.chart = reportChart(arguments.f); break;
            case "breakdown": output.breakdown = reportBreakdown(arguments.f); break;
            case "options": output.options = reportOptions(arguments.f); break;
            case "detail":
            case "itemDetail":
                output.detail = reportDetail(arguments.f, arguments.f.requestId, arguments.f.itemId);
                if (!output.detail.found) {
                    return {status=404, code="RECORD_NOT_FOUND", message="No matching recorded detail."};
                }
                break;
            case "export":
                var selection = reportExport(arguments.f, variables.exportLimit);
                if (selection.exceeded) {
                    return {status=422, code="EXPORT_LIMIT", limit=variables.exportLimit,
                        message="More than 5,000 rows match. Narrow the report filters to export."};
                }
                output.csvText = csvOutput(selection, arguments.f);
                output.filename = arguments.f.view == "gpsPositions" ? "fpw-gps-positions.csv" : "fpw-all-messages.csv";
                break;
            default:
                throw(type="FPW.TrackingReport.Input", message="action");
        }
        return output;
    }

    // Omit unavailable SQL values. Counts of zero, including stored zeroes, must survive serialization.
    private array function rows(required string sql, struct params={}) {
        var q = queryExecute(arguments.sql, arguments.params, {datasource=variables.datasource, timeout=12});
        var result = [];
        var columns = q.getColumnNames();
        for (var idx=1; idx <= q.recordCount; idx++) {
            var row = structNew("ordered");
            for (var col in columns) {
                if (!isNull(q[col][idx]) && len(toString(q[col][idx]))) {
                    row[uCase(toString(col))] = q[col][idx];
                }
            }
            arrayAppend(result, row);
        }
        return result;
    }

    private boolean function recordingEnabled() {
        return new fpw.api.v1.StripeConfigService().isTrackingAuditEnabled();
    }

    private struct function storageState() {
        var state = {storage="STORAGE_UNAVAILABLE", recordingEnabled=recordingEnabled(),
            coverage="UNKNOWN", retentionDays=90, lastMaintenanceResult="UNKNOWN"};
        try {
            var tables = rows("SELECT COUNT(*) AS present FROM information_schema.tables
                WHERE table_schema=DATABASE() AND table_type='BASE TABLE'
                AND table_name IN ('tracking_audit_requests','tracking_audit_items')", {});
            if (tables[1].present != 2) {
                state.storage = "SCHEMA_UNAVAILABLE";
                return state;
            }
            // Metadata visibility alone does not establish that the reads are permitted.
            rows("SELECT (SELECT id FROM tracking_audit_requests LIMIT 1) AS requestId,
                         (SELECT id FROM tracking_audit_items LIMIT 1) AS itemId", {});
            state.storage = "AVAILABLE";
        } catch (database unavailable) {
            state.storage = "STORAGE_UNAVAILABLE";
        }
        return state;
    }

    private struct function fullHealth(required struct state) {
        var result = duplicate(arguments.state);
        var stats = rows("SELECT COUNT(*) AS retainedRequests,
            DATE_FORMAT(MIN(received_at_utc),'%Y-%m-%dT%H:%i:%s.%fZ') AS oldestRetainedAtUtc,
            DATE_FORMAT(MAX(received_at_utc),'%Y-%m-%dT%H:%i:%s.%fZ') AS lastReceivedAtUtc,
            DATE_FORMAT(MAX(completed_at_utc),'%Y-%m-%dT%H:%i:%s.%fZ') AS lastFinalizedAtUtc,
            COALESCE(SUM(outcome='UNKNOWN' AND completed_at_utc IS NULL),0) AS unfinishedRequests,
            (SELECT COUNT(*) FROM tracking_audit_items) AS retainedItems
            FROM tracking_audit_requests", {})[1];
        structAppend(result, stats, true);

        // The protected writer keeps one current window per fixed diagnostic code per process.
        // These observations expire with the process. They cannot establish historical coverage.
        result.processObservations = [];
        result.processObservationScope = "CURRENT_PROCESS_ONLY";
        result.diagnosticHistory = "UNKNOWN";
        var known = "SUPPRESSED,CLOCK_FAILED,REQUEST_INSERT_FAILED,ITEM_INSERT_FAILED,FINALIZATION_FAILED,PURGE_FAILED,OBSERVATION_FAILED,GPS_LINK_LOOKUP_FAILED";
        lock name="fpw.trackingAudit.coverage" type="readonly" timeout="1" throwontimeout="false" {
            if (structKeyExists(application,"trackingAuditCoverage") && isStruct(application.trackingAuditCoverage)) {
                for (var code in listToArray(known)) {
                    if (structKeyExists(application.trackingAuditCoverage,code)) {
                        var window = application.trackingAuditCoverage[code];
                        if (isStruct(window) && isNumeric(window.start ?: "") && isNumeric(window.count ?: "")) {
                            arrayAppend(result.processObservations, {code=code, windowStartedAtEpochMs=window.start, observedCount=window.count});
                        }
                    }
                }
            }
        }
        return result;
    }

    private string function csvCell(required any value) {
        var field = toString(arguments.value);
        // Spreadsheet applications can interpret formulas even when their CSV cell is quoted.
        var prefixIsFormula = field.matches("(?s)^[\p{Z}\p{Cc}\p{Cf}]*[=+@-].*");
        if ((prefixIsFormula && !reFind("^-?[0-9]+(\.[0-9]+)?$", field)) || reFind("^[\t\r\n]",field)) {
            field = "'" & field;
        }
        return '"' & replace(field, '"', '""', "all") & '"';
    }

    private string function csvOutput(required struct selection, required struct f) {
        var lines = [];
        var headings = ["Generated UTC","Reporting timezone"];
        for (var col in arguments.selection.columns) arrayAppend(headings, csvCell(col));
        arrayAppend(lines, arrayToList(headings));
        var instant = createObject("java","java.time.Instant").now().toString();
        for (var entry in arguments.selection.rows) {
            var cells = [csvCell(instant), csvCell(arguments.f.timezone)];
            for (var key in arguments.selection.columns) {
                arrayAppend(cells, csvCell(structKeyExists(entry,key) ? entry[key] : ""));
            }
            arrayAppend(lines, arrayToList(cells));
        }
        return arrayToList(lines, chr(13) & chr(10)) & chr(13) & chr(10);
    }


  private void function invalidFilter(required string field) {
    throw(type="FPW.TrackingReport.Input",message=arguments.field);
  }

  private string function selection(required struct values,required string field,required string choices,string fallback="") {
    if (!structKeyExists(values,field) || !len(values[field])) return fallback;
    var pos=listFindNoCase(choices,values[field]);
    if (!pos) invalidFilter(field);
    return listGetAt(choices,pos);
  }

  private string function identifier(required string value,required string field,boolean zeroAllowed=false) {
    // IDs are unsigned BIGINTs. Keep decimal strings intact through validation and binding.
    if (!reFind("^(0|[1-9][0-9]{0,19})$",value) || (!zeroAllowed && !compare(value,"0"))
        || (len(value)==20 && compare(value,"18446744073709551615")>0)) invalidFilter(field);
    return value;
  }

  private struct function filterParam(required string value,string type="cf_sql_varchar") {
    return {value=arguments.value,cfsqltype=arguments.type};
  }

  private any function filterDay(required string value,required string field) {
    if (!reFind("^[0-9]{4}-[0-9]{2}-[0-9]{2}$",value) || compare(left(value,4),"1000")<0
        || compare(left(value,4),"9998")>0) invalidFilter(field);
    try { return createObject("java","java.time.LocalDate").parse(value); }
    catch(any badDay) { invalidFilter(field); }
  }

  private string function sqlUtc(required any instant) {
    return createObject("java","java.time.format.DateTimeFormatter").ofPattern("uuuu-MM-dd HH:mm:ss.SSS")
      .withZone(createObject("java","java.time.ZoneOffset").UTC).format(instant);
  }

  private struct function reportPeriod(required struct values) {
    var zoneName=selection(values,"timezone","UTC,America/New_York","UTC");
    var zone=createObject("java","java.time.ZoneId").of(zoneName);
    var instantType=createObject("java","java.time.Instant");
    var nowInstant=instantType.ofEpochMilli(instantType.now().toEpochMilli());
    var reference=nowInstant;
    if (structKeyExists(values,"asOfUtc") && len(values.asOfUtc)) {
      if (!reFind("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]{1,3})?Z$",values.asOfUtc)) invalidFilter("asOfUtc");
      try { reference=instantType.parse(values.asOfUtc); }
      catch(any badInstant) { invalidFilter("asOfUtc"); }
      if (reference.isAfter(nowInstant) || compare(left(values.asOfUtc,4),"1000")<0) invalidFilter("asOfUtc");
    }
    var day=reference.atZone(zone).toLocalDate();
    var rangeName=selection(values,"dateRange","last15Minutes,lastHour,today,yesterday,last24Hours,last7Days,last30Days,custom","today");
    var startInstant=day.atStartOfDay(zone).toInstant();
    var endInstant=day.plusDays(1).atStartOfDay(zone).toInstant();
    if (rangeName!="custom" && ((structKeyExists(values,"dateFrom") && len(values.dateFrom))
        || (structKeyExists(values,"dateTo") && len(values.dateTo)))) invalidFilter("dateRange");
    switch(rangeName) {
      case "last15Minutes": case "lastHour": case "last24Hours":
        var seconds={last15Minutes=900,lastHour=3600,last24Hours=86400};
        endInstant=reference.plusMillis(1);
        startInstant=reference.minusSeconds(javaCast("long",seconds[rangeName]));
        break;
      case "yesterday":
        endInstant=startInstant;
        startInstant=day.minusDays(1).atStartOfDay(zone).toInstant();
        break;
      case "last7Days": case "last30Days":
        startInstant=day.minusDays(javaCast("long",rangeName=="last7Days" ? 6 : 29)).atStartOfDay(zone).toInstant();
        break;
      case "custom":
        if (!structKeyExists(values,"dateFrom") || !structKeyExists(values,"dateTo")) invalidFilter("dateRange");
        var first=filterDay(values.dateFrom,"dateFrom");
        var last=filterDay(values.dateTo,"dateTo");
        if (last.isBefore(first) || last.isAfter(first.plusDays(89))) invalidFilter("dateRange");
        startInstant=first.atStartOfDay(zone).toInstant();
        endInstant=last.plusDays(1).atStartOfDay(zone).toInstant();
        break;
    }
    var span=endInstant.toEpochMilli()-startInstant.toEpochMilli();
    var bucketSize=span<=3600001 ? "minute" : (span<=2*86400000 ? "hour" : "day");
    return {dateRange=rangeName,timezone=zoneName,bucket=bucketSize,rangeStartUtc=sqlUtc(startInstant),
      rangeEndUtc=sqlUtc(endInstant),asOfUtc=reference.toString()};
  }

  private string function reportIdentityJoins() {
    return " LEFT JOIN users u ON u.userId=r.user_id
             LEFT JOIN floatplans fp ON fp.floatPlanId=r.floatplan_id AND fp.userId=r.user_id
             LEFT JOIN vessels v ON v.vesselID=fp.vesselId AND v.userId=r.user_id
             LEFT JOIN companion_devices d ON d.id=r.companion_device_id AND d.user_id=r.user_id
             LEFT JOIN floatplan_monitoring m ON m.float_plan_id=fp.floatPlanId AND m.user_id=r.user_id ";
  }

  private string function retainedSampleJoins() {
    return " LEFT JOIN companion_tracking_sessions ts ON ts.id=r.tracking_session_id AND ts.user_id=r.user_id
               AND ts.floatplan_id=r.floatplan_id AND ts.companion_device_id=r.companion_device_id
             LEFT JOIN companion_location_samples s ON s.id=i.location_sample_id AND s.tracking_session_id=ts.id
               AND s.client_sample_id=i.client_sample_id ";
  }

  private string function requestFrom() {
    return " FROM tracking_audit_requests r " & reportIdentityJoins();
  }

  private string function itemFrom() {
    return " FROM tracking_audit_items i JOIN tracking_audit_requests r ON r.id=i.request_id "
      & reportIdentityJoins() & retainedSampleJoins();
  }

  private string function reportCategorySql() {
    return "CASE WHEN r.event_category='ARRIVAL' THEN 'arrivals'
      WHEN r.application_source='COMPANION_APP' AND r.tracking_method='AUTOMATIC' AND r.event_category='GPS_BATCH' THEN 'companionAutomatic'
      WHEN r.application_source='COMPANION_APP' AND r.tracking_method='CAPTAIN_INITIATED' AND r.event_category='CAPTAIN_CHECKIN' THEN 'companionCaptain'
      WHEN r.application_source='MAIN_APP' AND r.tracking_method='CAPTAIN_INITIATED' AND r.event_category='CAPTAIN_CHECKIN' THEN 'mainCaptain'
      ELSE 'other' END";
  }

  private string function retainedPositionSql() {
    // Only inspect whitelisted coordinates, never return the operational payload.
    return "(s.id IS NOT NULL
      OR (i.item_type='CAPTAIN_CHECKIN' AND (
        EXISTS (SELECT 1 FROM floatplan_companion_events me
          WHERE me.id=i.companion_event_id AND me.floatplan_id=r.floatplan_id AND me.user_id=r.user_id
          AND me.latitude IS NOT NULL AND me.longitude IS NOT NULL)
        OR EXISTS (SELECT 1 FROM floatplan_events we WHERE we.id=i.canonical_event_id
          AND we.floatplan_id=r.floatplan_id AND we.user_id=r.user_id AND we.event_type='CHECKIN_RECEIVED'
          AND ( (we.latitude IS NOT NULL AND we.longitude IS NOT NULL)
            OR (JSON_TYPE(JSON_EXTRACT(IF(JSON_VALID(we.payload_json),we.payload_json,NULL),'$.location.latitude')) IN ('INTEGER','DOUBLE','DECIMAL')
              AND JSON_TYPE(JSON_EXTRACT(IF(JSON_VALID(we.payload_json),we.payload_json,NULL),'$.location.longitude')) IN ('INTEGER','DOUBLE','DECIMAL')) )
        ))) )";
  }

  private struct function reportFilter(required struct input) {
    var allowed="action,view,page,pageSize,sort,direction,dateRange,dateFrom,dateTo,timezone,asOfUtc,anchorId,quick,category,application,method,captainId,floatPlanId,outcome,vesselId,deviceId,platform,appVersion,trackingSessionId,eventCategory,itemDisposition,reasonCode,httpStatus,planStatus,monitorStatus,acquiredFrom,acquiredTo,gpsAvailability,minDurationMs,maxDurationMs,minAgeSeconds,maxAgeSeconds,beta,completion,search,sampleId,requestId,itemId,chartMode,optionField";
    var values={};
    var key="";
    for(key in input) {
      if (!listFindNoCase(allowed,key) || isNull(input[key]) || !isSimpleValue(input[key])) invalidFilter("parameters");
      var value=trim(toString(input[key]));
      if (len(value)>160 || reFind("[\x00-\x1F\x7F]",value)) invalidFilter(key);
      if (len(value)) values[key]=value;
    }
    var f=reportPeriod(values);
    f.action=selection(values,"action","report,list,detail,itemDetail,summary,chart,breakdown,options,health,export","report");
    f.view=selection(values,"view","allMessages,gpsPositions","allMessages");
    f.chartMode=selection(values,"chartMode","incomingTransmissions,submittedGpsItems","incomingTransmissions");
    f.optionField=selection(values,"optionField","captain,floatPlan,vessel,device,trackingSession,platform,appVersion,planStatus,monitorStatus,reasonCode","");
    f.quick=selection(values,"quick","allActivity,automaticOnly,captainOnly,companionOnly,mainAppOnly,arrivals,duplicates,partialBatches,rejectedFailedRequests,rejectedFailedItems,unfinishedRequests","allActivity");
    f.category=selection(values,"category","companionAutomatic,companionCaptain,mainCaptain,arrivals,other","");
    var dbArgs={fromUtc=filterParam(f.rangeStartUtc),toUtc=filterParam(f.rangeEndUtc)};
    var parentTerms=["r.received_at_utc >= CAST(:fromUtc AS DATETIME(3))","r.received_at_utc < CAST(:toUtc AS DATETIME(3))"];
    var childTerms=[];
    // A parent-only match for each soft predicate may retain even a request with no children.
    var softParent=[];
    var softChild=[];
    var childNeedsSample=false;
    f.anchorId="";
    if(structKeyExists(values,"anchorId")) {
      f.anchorId=identifier(values.anchorId,"anchorId",true);
      arrayAppend(parentTerms,"r.id <= CAST(:anchorId AS UNSIGNED)");
      dbArgs.anchorId=filterParam(f.anchorId);
    }
    f.requestId=structKeyExists(values,"requestId") ? identifier(values.requestId,"requestId") : "";
    f.itemId=structKeyExists(values,"itemId") ? identifier(values.itemId,"itemId") : "";
    if ((f.action=="detail" || f.action=="itemDetail") && !len(f.requestId)) invalidFilter("requestId");
    if (f.action!="detail" && f.action!="itemDetail" && len(f.requestId)) invalidFilter("requestId");
    if (f.action=="itemDetail" && !len(f.itemId)) invalidFilter("itemId");
    if (f.action!="itemDetail" && len(f.itemId)) invalidFilter("itemId");
    if (f.action!="options" && len(f.optionField)) invalidFilter("optionField");
    if (f.action!="chart" && f.action!="report" && structKeyExists(values,"chartMode")) invalidFilter("chartMode");
    f.pageSize=val(selection(values,"pageSize","25,50,100,250","50"));
    f.page=1;
    if(structKeyExists(values,"page")) {
      if (!reFind("^[1-9][0-9]{0,7}$",values.page)) invalidFilter("page");
      f.page=val(values.page);
    }
    var sorts={received="r.received_at_utc",captain="u.lName",vessel="v.vesselName",floatPlan="fp.floatPlanName",application="r.application_source",
      method="r.tracking_method",eventCategory="r.event_category",outcome="r.outcome",durationMs="r.processing_ms",id="r.id"};
    if(f.view=="gpsPositions") structAppend(sorts,{id="i.id",captured="i.captured_at_utc",age="TIMESTAMPDIFF(MICROSECOND,i.captured_at_utc,r.received_at_utc)",
        disposition="i.disposition",ordinal="i.item_ordinal",sampleId="i.client_sample_id"},true);
    else sorts.itemCount="r.item_count";
    f.sort=selection(values,"sort",structKeyList(sorts),"received");
    f.direction=selection(values,"direction","asc,desc","desc");
    f.orderBy=sorts[f.sort] & " " & uCase(f.direction) & ",r.id " & uCase(f.direction);
    if (f.view=="gpsPositions") f.orderBy &= ",i.item_ordinal ASC";

    var enums={
      application=["r.application_source","MAIN_APP,COMPANION_APP,UNKNOWN"],
      method=["r.tracking_method","AUTOMATIC,CAPTAIN_INITIATED,UNKNOWN"],
      outcome=["r.outcome","ACCEPTED,PARTIAL,DUPLICATE,REJECTED,FAILED,UNKNOWN"],
      eventCategory=["r.event_category","CAPTAIN_CHECKIN,ARRIVAL,GPS_BATCH,UNKNOWN"]
    };
    for(key in enums) {
      if (!structKeyExists(values,key)) continue;
      dbArgs[key]=filterParam(selection(values,key,enums[key][2]));
      arrayAppend(parentTerms,enums[key][1] & "=:" & key);
    }
    if(len(f.category)) {
      dbArgs.category=filterParam(f.category);
      arrayAppend(parentTerms,"(" & reportCategorySql() & ")=:category");
    }
    var idFields={captainId="r.user_id",floatPlanId="r.floatplan_id",deviceId="r.companion_device_id",trackingSessionId="r.tracking_session_id",vesselId="v.vesselID"};
    for(key in idFields) {
      if (!structKeyExists(values,key)) continue;
      dbArgs[key]=filterParam(identifier(values[key],key));
      arrayAppend(parentTerms,idFields[key] & "=CAST(:" & key & " AS UNSIGNED)");
    }
    var metadata={platform=["r.device_platform",20],appVersion=["r.app_version",40],planStatus=["fp.status",64],monitorStatus=["m.monitor_state",64]};
    for(key in metadata) {
      if (!structKeyExists(values,key)) continue;
      if(len(values[key])>metadata[key][2]) invalidFilter(key);
      dbArgs[key]=filterParam(values[key]);
      arrayAppend(parentTerms,metadata[key][1] & "=:" & key);
    }
    if(structKeyExists(values,"httpStatus")) {
      if(!reFind("^[1-5][0-9]{2}$",values.httpStatus)) invalidFilter("httpStatus");
      dbArgs.httpStatus=filterParam(values.httpStatus,"cf_sql_integer");
      arrayAppend(parentTerms,"r.http_status=:httpStatus");
    }
    var completed=selection(values,"completion","unfinished,finalizedUnknown","");
    if(completed=="unfinished") arrayAppend(parentTerms,"r.outcome='UNKNOWN' AND r.completed_at_utc IS NULL");
    if(completed=="finalizedUnknown") arrayAppend(parentTerms,"r.outcome='UNKNOWN' AND r.completed_at_utc IS NOT NULL");
    var participation=selection(values,"beta","enrolled,noEvidence","");
    if(len(participation)) {
      var intervalSql="EXISTS (SELECT 1 FROM fpw_beta_participation b WHERE b.user_id=r.user_id
        AND b.enrolled_at_utc <= r.received_at_utc AND (b.withdrawn_at_utc IS NULL OR b.withdrawn_at_utc>r.received_at_utc))";
      arrayAppend(parentTerms, participation=="enrolled" ? intervalSql : "NOT " & intervalSql);
    }
    if(structKeyExists(values,"itemDisposition")) {
      dbArgs.itemDisposition=filterParam(selection(values,"itemDisposition","ACCEPTED,DUPLICATE,REJECTED,FAILED,UNKNOWN"));
      arrayAppend(childTerms,"i.disposition=:itemDisposition");
    }
    if(structKeyExists(values,"sampleId")) {
      if(!reFindNoCase("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",values.sampleId)) invalidFilter("sampleId");
      dbArgs.sampleId=filterParam(values.sampleId);
      arrayAppend(childTerms,"i.client_sample_id=:sampleId");
    }
    if (structKeyExists(values,"reasonCode")) {
      if(!reFindNoCase("^[A-Z0-9_]{1,64}$",values.reasonCode)) invalidFilter("reasonCode");
      dbArgs.reasonCode=filterParam(values.reasonCode);
      arrayAppend(softParent,"r.reason_code=:reasonCode");
      arrayAppend(softChild,"(r.reason_code=:reasonCode OR i.reason_code=:reasonCode)");
    }
    var availability=selection(values,"gpsAvailability","retained,unavailable","");
    if(len(availability)) {
      childNeedsSample=true;
      arrayAppend(childTerms,(availability=="retained" ? "" : "NOT ") & retainedPositionSql());
    }
    var ranges={minDurationMs=["r.processing_ms",">="],maxDurationMs=["r.processing_ms","<="],
      minAgeSeconds=["TIMESTAMPDIFF(MICROSECOND,i.captured_at_utc,r.received_at_utc) / 1000000.0",">="],
      maxAgeSeconds=["TIMESTAMPDIFF(MICROSECOND,i.captured_at_utc,r.received_at_utc) / 1000000.0","<="]};
    for(key in ranges) {
      if(!structKeyExists(values,key)) continue;
      var isAge=findNoCase("Age",key)>0;
      if(!reFind(isAge ? "^-?[0-9]{1,12}([.][0-9]{1,3})?$" : "^[0-9]{1,12}$",values[key])) invalidFilter(key);
      dbArgs[key]={value=values[key],cfsqltype="cf_sql_decimal",scale=3};
      arrayAppend(isAge ? childTerms : parentTerms,ranges[key][1] & ranges[key][2] & ":" & key);
    }
    if(structKeyExists(values,"minAgeSeconds") && structKeyExists(values,"maxAgeSeconds") && val(values.minAgeSeconds)>val(values.maxAgeSeconds)) invalidFilter("minAgeSeconds");
    if(structKeyExists(values,"minDurationMs") && structKeyExists(values,"maxDurationMs") && val(values.minDurationMs)>val(values.maxDurationMs)) invalidFilter("minDurationMs");

    if (structKeyExists(values,"acquiredFrom") || structKeyExists(values,"acquiredTo")) {
      var acquisitionZone=createObject("java","java.time.ZoneId").of(f.timezone);
      if (structKeyExists(values,"acquiredFrom")) {
        dbArgs.acquiredFrom=filterParam(sqlUtc(filterDay(values.acquiredFrom,"acquiredFrom").atStartOfDay(acquisitionZone).toInstant()));
        arrayAppend(childTerms,"i.captured_at_utc >= CAST(:acquiredFrom AS DATETIME(3))");
      }
      if (structKeyExists(values,"acquiredTo")) {
        dbArgs.acquiredTo=filterParam(sqlUtc(filterDay(values.acquiredTo,"acquiredTo").plusDays(1).atStartOfDay(acquisitionZone).toInstant()));
        arrayAppend(childTerms,"i.captured_at_utc < CAST(:acquiredTo AS DATETIME(3))");
      }
      if (structKeyExists(values,"acquiredFrom") && structKeyExists(values,"acquiredTo") && compare(values.acquiredFrom,values.acquiredTo)>0) invalidFilter("acquiredFrom");
    }
    if(structKeyExists(values,"search")) {
      var needle=values.search;
      if(len(needle)>120) invalidFilter("search");
      // LOCATE treats %, _, commas and backslashes as literal search text.
      dbArgs.needle=filterParam(needle);
      var nameMatch="(LOCATE(:needle,CONCAT_WS(' ',u.fName,u.lName))>0 OR LOCATE(:needle,fp.floatPlanName)>0
        OR LOCATE(:needle,v.vesselName)>0 OR r.attempt_id=:needle OR d.device_uuid=:needle";
      var itemMatch="i.client_sample_id=:needle";
      if(reFind("^(0|[1-9][0-9]{0,19})$",needle) && (len(needle)<20 || compare(needle,"18446744073709551615")<=0)) {
        nameMatch &= " OR CAST(:needle AS UNSIGNED) IN (r.id,r.user_id,r.floatplan_id,v.vesselID,r.tracking_session_id,r.companion_device_id)";
        itemMatch &= " OR i.location_sample_id=CAST(:needle AS UNSIGNED)";
      }
      nameMatch &= ")";
      arrayAppend(softParent,nameMatch);
      arrayAppend(softChild,"(" & nameMatch & " OR " & itemMatch & ")");
    }
    switch(f.quick) {
      case "automaticOnly": arrayAppend(parentTerms,"r.tracking_method='AUTOMATIC'");break;
      case "captainOnly": arrayAppend(parentTerms,"r.tracking_method='CAPTAIN_INITIATED'");break;
      case "companionOnly": arrayAppend(parentTerms,"r.application_source='COMPANION_APP'");break;
      case "mainAppOnly": arrayAppend(parentTerms,"r.application_source='MAIN_APP'");break;
      case "arrivals": arrayAppend(parentTerms,"r.event_category='ARRIVAL'");break;
      case "duplicates":
        arrayAppend(softParent,"r.outcome='DUPLICATE'");
        arrayAppend(softChild,"(r.outcome='DUPLICATE' OR i.disposition='DUPLICATE')");
        break;
      case "partialBatches": arrayAppend(parentTerms,"r.event_category='GPS_BATCH' AND r.outcome='PARTIAL'");break;
      case "rejectedFailedRequests": arrayAppend(parentTerms,"r.outcome IN ('REJECTED','FAILED')");break;
      case "rejectedFailedItems": arrayAppend(childTerms,"i.disposition IN ('REJECTED','FAILED')");break;
      case "unfinishedRequests": arrayAppend(parentTerms,"r.outcome='UNKNOWN' AND r.completed_at_utc IS NULL");break;
    }
    var requiresChild=arrayLen(childTerms)>0;
    for(var eitherTerm in softChild) arrayAppend(childTerms,eitherTerm);
    f.itemWhere=arrayLen(childTerms) ? "(" & arrayToList(childTerms,") AND (") & ")" : "1=1";
    if(arrayLen(childTerms)) {
      var childExists="EXISTS (SELECT 1 FROM tracking_audit_items i " & (childNeedsSample ? retainedSampleJoins() : "")
        & " WHERE i.request_id=r.id AND " & f.itemWhere & ")";
      if(!requiresChild && arrayLen(softParent)) childExists="((" & arrayToList(softParent,") AND (") & ") OR " & childExists & ")";
      arrayAppend(parentTerms,childExists);
    }
    f.params=dbArgs;
    f.requestWhere="(" & arrayToList(parentTerms,") AND (") & ")";
    return f;
  }

  // All expressions given to these projection helpers are service constants.
  private string function reportUtcSql(required string column) {
    return "CONCAT(LEFT(DATE_FORMAT(" & arguments.column & ",'%Y-%m-%dT%H:%i:%s.%f'),23),'Z')";
  }

  private string function requestIdentityFields() {
    return "CAST(r.id AS CHAR) AS REQUESTID, r.attempt_id AS ATTEMPTUUID,
      CAST(r.user_id AS CHAR) AS CAPTAINID, NULLIF(TRIM(CONCAT_WS(' ',u.fName,u.lName)),'') AS CAPTAINNAME,
      CAST(v.vesselID AS CHAR) AS VESSELID, v.vesselName AS VESSELNAME,
      CAST(r.floatplan_id AS CHAR) AS FLOATPLANID, fp.floatPlanName AS FLOATPLANNAME,
      fp.status AS CURRENTFLOATPLANSTATUS, m.monitor_state AS CURRENTMONITORINGSTATUS,
      CAST(r.tracking_session_id AS CHAR) AS TRACKINGSESSIONID,
      CAST(r.companion_device_id AS CHAR) AS DEVICEID, d.device_uuid AS CURRENTDEVICEIDENTIFIER,
      r.application_source AS APPLICATIONSOURCE, r.tracking_method AS TRACKINGMETHOD,
      r.event_category AS EVENTCATEGORY, r.device_platform AS DEVICEPLATFORM, r.app_version AS APPVERSION,
      " & reportUtcSql("r.received_at_utc") & " AS RECEIVEDATUTC";
  }

  private string function requestFields() {
    return requestIdentityFields() & ", r.endpoint AS ENDPOINT, r.action AS SUBMITTEDACTION,
      r.batch_id AS BATCHID, r.http_status AS HTTPSTATUS, r.reason_code AS REASONCODE,
      r.outcome AS REQUESTOUTCOME, r.processing_ms AS PROCESSINGMS,
      CASE WHEN r.outcome <> 'UNKNOWN' THEN NULL WHEN r.completed_at_utc IS NULL THEN 'UNFINISHED'
        ELSE 'FINALIZED_UNKNOWN' END AS UNKNOWNSTATE,
      r.item_count AS SUBMITTEDITEMS, r.accepted_count AS ACCEPTEDITEMS, r.duplicate_count AS DUPLICATEITEMS,
      r.rejected_count AS REJECTEDITEMS, r.failed_count AS FAILEDITEMS, r.unknown_count AS UNKNOWNITEMS,
      " & reportUtcSql("r.created_at_utc") & " AS AUDITINSERTEDATUTC,
      " & reportUtcSql("r.completed_at_utc") & " AS FINALIZEDATUTC";
  }

  private string function reportItemFields() {
    return "CAST(i.id AS CHAR) AS ITEMID, i.item_ordinal AS ITEMORDINAL, i.item_type AS ITEMTYPE,
      i.client_sample_id AS CLIENTSAMPLEID, i.mobile_submission_id AS MOBILESUBMISSIONID,
      i.web_submission_reference AS WEBSUBMISSIONREFERENCE,
      " & reportUtcSql("i.captured_at_utc") & " AS ACQUIREDATUTC,
      " & reportUtcSql("i.device_event_at_utc") & " AS DEVICEEVENTATUTC,
      TIMESTAMPDIFF(MICROSECOND,i.captured_at_utc,r.received_at_utc)/1000 AS ACQUISITIONAGEMS,
      i.disposition AS DISPOSITION, i.reason_code AS ITEMREASONCODE,
      CAST(i.companion_event_id AS CHAR) AS COMPANIONEVENTID, CAST(i.canonical_event_id AS CHAR) AS CANONICALEVENTID,
      CAST(i.location_sample_id AS CHAR) AS LOCATIONSAMPLEID,
      CASE WHEN s.id IS NOT NULL THEN 'RETAINED' WHEN i.location_sample_id IS NOT NULL THEN 'UNAVAILABLE'
        WHEN i.item_type='GPS_SAMPLE' THEN 'NO_LINK' ELSE NULL END AS POSITIONSTATE,
      s.latitude AS LATITUDE, s.longitude AS LONGITUDE, s.accuracy_meters AS ACCURACYMETERS,
      s.speed_knots AS SPEEDKNOTS, s.course_degrees AS COURSEDEGREES";
  }

  private struct function reportSummary(required struct f) {
    var p = rows("SELECT COUNT(*) AS INCOMINGTRANSMISSIONS,
      COUNT(CASE WHEN r.tracking_method='AUTOMATIC' THEN 1 END) AS AUTOMATICTRACKINGREQUESTS,
      COUNT(CASE WHEN r.event_category='CAPTAIN_CHECKIN' AND r.tracking_method='CAPTAIN_INITIATED' THEN 1 END) AS CAPTAINSUBMISSIONATTEMPTS,
      COUNT(CASE WHEN r.event_category='ARRIVAL' THEN 1 END) AS ARRIVALSUBMISSIONS,
      COUNT(CASE WHEN r.outcome='ACCEPTED' THEN 1 END) AS ACCEPTEDREQUESTS,
      COUNT(CASE WHEN r.outcome='DUPLICATE' THEN 1 END) AS DUPLICATEREQUESTS,
      COUNT(CASE WHEN r.outcome='PARTIAL' THEN 1 END) AS PARTIALREQUESTS,
      COUNT(CASE WHEN r.outcome='REJECTED' THEN 1 END) AS REJECTEDREQUESTS,
      COUNT(CASE WHEN r.outcome='FAILED' THEN 1 END) AS FAILEDREQUESTS,
      COUNT(CASE WHEN r.outcome='UNKNOWN' AND r.completed_at_utc IS NULL THEN 1 END) AS UNFINISHEDREQUESTS,
      COUNT(CASE WHEN r.outcome='UNKNOWN' AND r.completed_at_utc IS NOT NULL THEN 1 END) AS COMPLETEDUNKNOWNREQUESTS,
      COUNT(CASE WHEN r.item_count IS NULL THEN 1 END) AS REQUESTSWITHUNKNOWNITEMCOUNT
      " & requestFrom() & " WHERE " & f.requestWhere, f.params)[1];

    // A replay can point at the original event. Count distinct retained, owner- and plan-matched
    // CHECKIN_RECEIVED events only for accepted captain items. Arrivals have their own event type.
    var items = rows("SELECT COUNT(*) AS SUBMITTEDITEMS,
      COUNT(CASE WHEN i.item_type='GPS_SAMPLE' THEN 1 END) AS SUBMITTEDGPSITEMS,
      COUNT(CASE WHEN i.item_type='GPS_SAMPLE' AND i.disposition='ACCEPTED' THEN 1 END) AS ACCEPTEDGPSITEMS,
      COUNT(DISTINCT CASE WHEN i.item_type='CAPTAIN_CHECKIN' AND r.event_category='CAPTAIN_CHECKIN'
        AND r.tracking_method='CAPTAIN_INITIATED' AND i.disposition='ACCEPTED' THEN ce.id END) AS ACCEPTEDCAPTAINCHECKINS,
      COUNT(CASE WHEN i.disposition='ACCEPTED' THEN 1 END) AS ACCEPTEDITEMS,
      COUNT(CASE WHEN i.disposition='DUPLICATE' THEN 1 END) AS DUPLICATEITEMS,
      COUNT(CASE WHEN i.disposition='REJECTED' THEN 1 END) AS REJECTEDITEMS,
      COUNT(CASE WHEN i.disposition='FAILED' THEN 1 END) AS FAILEDITEMS,
      COUNT(CASE WHEN i.disposition IN ('REJECTED','FAILED') THEN 1 END) AS REJECTEDFAILEDITEMS,
      COUNT(CASE WHEN i.disposition='UNKNOWN' THEN 1 END) AS UNKNOWNITEMS,
      COUNT(CASE WHEN i.item_type='CAPTAIN_CHECKIN' AND i.disposition='ACCEPTED' AND ce.id IS NULL THEN 1 END) AS UNVERIFIEDACCEPTEDCAPTAINITEMS
      " & itemFrom() & "
      LEFT JOIN floatplan_events ce ON ce.id=i.canonical_event_id AND ce.user_id=r.user_id
        AND ce.floatplan_id=r.floatplan_id AND ce.event_type='CHECKIN_RECEIVED'
      WHERE (" & f.requestWhere & ") AND (" & f.itemWhere & ")", f.params)[1];
    structAppend(p, items);
    return p;
  }

  private array function reportBreakdown(required struct f) {
    var sql = "SELECT " & reportCategorySql() & " AS CATEGORY,
      COUNT(*) AS REQUESTCOUNT,
      COUNT(CASE WHEN r.outcome='ACCEPTED' THEN 1 END) AS ACCEPTEDREQUESTS,
      COUNT(CASE WHEN r.outcome='PARTIAL' THEN 1 END) AS PARTIALREQUESTS,
      COUNT(CASE WHEN r.outcome='DUPLICATE' THEN 1 END) AS DUPLICATEREQUESTS,
      COUNT(CASE WHEN r.outcome='REJECTED' THEN 1 END) AS REJECTEDREQUESTS,
      COUNT(CASE WHEN r.outcome='FAILED' THEN 1 END) AS FAILEDREQUESTS,
      COUNT(CASE WHEN r.outcome='UNKNOWN' AND r.completed_at_utc IS NULL THEN 1 END) AS UNFINISHEDREQUESTS,
      COUNT(CASE WHEN r.outcome='UNKNOWN' AND r.completed_at_utc IS NOT NULL THEN 1 END) AS COMPLETEDUNKNOWNREQUESTS
      " & requestFrom() & " WHERE " & f.requestWhere & " GROUP BY category";
    var observed = {};
    for (var row in rows(sql,f.params)) observed[row.category] = row;
    var result = [];
    for (var key in ["companionAutomatic","companionCaptain","mainCaptain","arrivals","other"]) {
      if (structKeyExists(observed,key)) arrayAppend(result,observed[key]);
      else arrayAppend(result,{"CATEGORY":key,"REQUESTCOUNT":0,"ACCEPTEDREQUESTS":0,"PARTIALREQUESTS":0,
        "DUPLICATEREQUESTS":0,"REJECTEDREQUESTS":0,"FAILEDREQUESTS":0,"UNFINISHEDREQUESTS":0,"COMPLETEDUNKNOWNREQUESTS":0});
    }
    return result;
  }

  private struct function reportChart(required struct f) {
    var utcPattern = f.bucket == "minute" ? "%Y-%m-%dT%H:%i:00Z" : "%Y-%m-%dT%H:00:00Z";
    if (f.bucket == "day" && f.timezone == "UTC") utcPattern = "%Y-%m-%dT00:00:00Z";
    var prefix = "SELECT DATE_FORMAT(r.received_at_utc,'" & utcPattern & "') AS BUCKETUTC, "
      & reportCategorySql() & " AS CATEGORY, COUNT(*) AS OBSERVEDCOUNT ";
    var tail = " GROUP BY bucketUtc,category ORDER BY bucketUtc,category";
    var requests = rows(prefix & requestFrom() & " WHERE " & f.requestWhere & tail, f.params);
    var gps = rows(prefix & itemFrom() & " WHERE (" & f.requestWhere & ") AND (" & f.itemWhere
      & ") AND i.item_type='GPS_SAMPLE'" & tail, f.params);
    // Keep distinct UTC hours at the autumn clock change. Roll up UTC hours to local calendar days
    // only for daily Eastern grouping, using the JVM zone rules rather than optional MySQL zone tables.
    if (f.bucket == "day" && f.timezone != "UTC") {
      requests = reportLocalDayCounts(requests, f.timezone);
      gps = reportLocalDayCounts(gps, f.timezone);
    }
    return {"INCOMINGTRANSMISSIONS":requests,"SUBMITTEDGPSITEMS":gps,"GROUPING":f.bucket,"SELECTEDMODE":f.chartMode,
      "TIMEZONE":f.timezone,"RANGESTARTUTC":f.rangeStartUtc,"RANGEENDUTC":f.rangeEndUtc,
      "SPARSE":true,"COVERAGE":"OBSERVED_RECORDS_ONLY"};
  }

  private array function reportLocalDayCounts(required array source, required string timezone) {
    var zone = createObject("java","java.time.ZoneId").of(arguments.timezone);
    var instantClass = createObject("java","java.time.Instant");
    var byKey = structNew("ordered");
    var days = {};
    for (var bin in arguments.source) {
      if (!structKeyExists(days,bin.bucketUtc)) {
        days[bin.bucketUtc] = instantClass.parse(bin.bucketUtc).atZone(zone).toLocalDate().atStartOfDay(zone).toInstant().toString();
      }
      var binDay = days[bin.bucketUtc];
      var key = binDay & "|" & bin.category;
      if (!structKeyExists(byKey,key)) byKey[key] = {"CATEGORY":bin.category,"BUCKETUTC":binDay,"OBSERVEDCOUNT":0};
      byKey[key].observedCount += bin.observedCount;
    }
    var result = [];
    for (var cellKey in byKey) arrayAppend(result,byKey[cellKey]);
    return result;
  }

  private string function reportViewSource(required struct f) {
    if (f.view == "gpsPositions") {
      return itemFrom() & " WHERE (" & f.requestWhere & ") AND (" & f.itemWhere & ") AND i.item_type='GPS_SAMPLE'";
    }
    return requestFrom() & " WHERE " & f.requestWhere;
  }

  private array function reportViewRows(required struct f,required numeric limit,required numeric offset) {
    var fields = f.view == "gpsPositions" ? requestIdentityFields() & ",r.outcome AS REQUESTOUTCOME," & reportItemFields() : requestFields();
    var args = duplicate(f.params);
    args.reportLimit = {value:arguments.limit,cfsqltype:"cf_sql_integer"};
    args.reportOffset = {value:arguments.offset,cfsqltype:"cf_sql_bigint"};
    return rows("SELECT " & fields & " " & reportViewSource(f) & " ORDER BY " & f.orderBy
      & " LIMIT :reportLimit OFFSET :reportOffset",args);
  }

  private struct function reportList(required struct f) {
    var n = rows("SELECT COUNT(*) AS MATCHINGRECORDS " & reportViewSource(f),f.params)[1].matchingRecords;
    var startOffset = (f.page-1)*f.pageSize;
    return {"ROWS": startOffset < n ? reportViewRows(f,f.pageSize,startOffset) : [],
      "TOTAL":n,"PAGE":f.page,"PAGESIZE":f.pageSize,"TOTALPAGES":ceiling(n/f.pageSize)};
  }

  private struct function reportDetail(required struct f,required string requestId,string itemId="") {
    var args = duplicate(f.params);
    args.detailRequest = {value:arguments.requestId,cfsqltype:"cf_sql_varchar"};
    var whereSql = " WHERE (" & f.requestWhere & ") AND r.id=CAST(:detailRequest AS UNSIGNED)";
    if (len(arguments.itemId)) {
      var both = duplicate(args);
      both.detailItem = {value:arguments.itemId,cfsqltype:"cf_sql_varchar"};
      var selected = rows("SELECT i.id " & itemFrom() & whereSql & " AND i.item_type='GPS_SAMPLE'
        AND (" & f.itemWhere & ") AND i.id=CAST(:detailItem AS UNSIGNED)",both);
      if (!arrayLen(selected)) return {"FOUND":false};
    }
    var parentRows = rows("SELECT " & requestFields() & " " & requestFrom() & whereSql,args);
    if (!arrayLen(parentRows)) return {"FOUND":false};
    // Returning a matching parent expands the complete observed transmission, even when the list
    // was filtered to a single disposition or GPS item.
    var children = rows("SELECT " & reportItemFields() & " " & itemFrom()
      & " WHERE r.id=CAST(:detailRequest AS UNSIGNED) ORDER BY i.item_ordinal LIMIT 100",{detailRequest:args.detailRequest});
    return {"FOUND":true,"REQUEST":parentRows[1],"ITEMS":children,"SELECTEDITEMID":arguments.itemId};
  }

  private struct function reportExport(required struct f,required numeric limit) {
    var common = ["requestId","attemptUuid","receivedAtUtc","captainId","captainName","vesselId","vesselName",
      "floatPlanId","floatPlanName","currentFloatPlanStatus","currentMonitoringStatus","applicationSource","trackingMethod",
      "eventCategory","deviceId","currentDeviceIdentifier","devicePlatform","appVersion","trackingSessionId","requestOutcome"];
    var attributes = f.view == "gpsPositions"
      ? ["itemId","itemOrdinal","itemType","clientSampleId","acquiredAtUtc","acquisitionAgeMs","disposition","itemReasonCode",
        "locationSampleId","positionState","latitude","longitude","accuracyMeters","speedKnots","courseDegrees"]
      : ["batchId","auditInsertedAtUtc","finalizedAtUtc","processingMs","httpStatus","reasonCode","unknownState",
        "submittedItems","acceptedItems","duplicateItems","rejectedItems","failedItems","unknownItems"];
    for (var column in attributes) arrayAppend(common,column);
    var records = reportViewRows(f,arguments.limit+1,0);
    var over = arrayLen(records) > arguments.limit;
    return {"COLUMNS":common,"ROWS":over ? [] : records,"LIMIT":arguments.limit,"EXCEEDED":over};
  }

  private struct function reportOptions(required struct f) {
    // Human labels/current entity associations can change. Return only bounded choices from the
    // matching authorized request population; high-cardinality entity lookup can also use IDs.
    var fields = [
      {"KEY":"captain","ID":"r.user_id","LABEL":"NULLIF(TRIM(CONCAT_WS(' ',u.fName,u.lName)),'')"},
      {"KEY":"floatPlan","ID":"r.floatplan_id","LABEL":"fp.floatPlanName"},
      {"KEY":"vessel","ID":"v.vesselID","LABEL":"v.vesselName"},
      {"KEY":"device","ID":"r.companion_device_id","LABEL":"d.device_uuid"},
      {"KEY":"trackingSession","ID":"r.tracking_session_id","LABEL":"CAST(r.tracking_session_id AS CHAR)"},
      {"KEY":"platform","ID":"r.device_platform","LABEL":"r.device_platform"},
      {"KEY":"appVersion","ID":"r.app_version","LABEL":"r.app_version"},
      {"KEY":"planStatus","ID":"fp.status","LABEL":"fp.status"},
      {"KEY":"monitorStatus","ID":"m.monitor_state","LABEL":"m.monitor_state"}
    ];
    var found = {};
    var truncated = {};
    var specific = f.optionField ?: "";
    for (var facet in fields) {
      if (len(specific) && specific != facet.key) continue;
      var choices = rows("SELECT CAST(" & facet.id & " AS CHAR) AS VALUE, MAX(" & facet.label & ") AS LABEL "
        & requestFrom() & " WHERE (" & f.requestWhere & ") AND " & facet.id & " IS NOT NULL
        GROUP BY " & facet.id & " ORDER BY label,value LIMIT 101",f.params);
      var wireKey = uCase(facet.key);
      truncated[wireKey] = arrayLen(choices)>100;
      if (truncated[wireKey]) arrayDeleteAt(choices,101);
      found[wireKey] = choices;
    }
    if (!len(specific) || specific == "reasonCode") {
      var reasons = rows("SELECT codes.reason AS VALUE, codes.reason AS LABEL FROM (
        SELECT DISTINCT r.reason_code AS REASON " & requestFrom() & "
          WHERE (" & f.requestWhere & ") AND r.reason_code IS NOT NULL
        UNION SELECT DISTINCT i.reason_code AS REASON " & itemFrom() & "
          WHERE (" & f.requestWhere & ") AND (" & f.itemWhere & ") AND i.reason_code IS NOT NULL
        ) codes ORDER BY codes.reason LIMIT 101",f.params);
      truncated["REASONCODE"] = arrayLen(reasons)>100;
      if (truncated["REASONCODE"]) arrayDeleteAt(reasons,101);
      found["REASONCODE"] = reasons;
    }
    return {"OPTIONS":found,"TRUNCATED":truncated,"LIMITPERFIELD":100};
  }
}
