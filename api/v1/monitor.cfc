<!--- /fpw/api/v1/monitor.cfc (FULL DROP-IN) --->
<cfcomponent output="true">

    <cffunction name="runOverdueAlerts" access="remote" returntype="any" output="true">
        <cfargument name="token" type="string" required="false" default="">
        <cfargument name="send" type="numeric" required="false" default="0">

        <cfset var expected = "">

        <cftry>

            <cfif structKeyExists(application,"monitorToken")>
                <cfset expected = trim(toString(application.monitorToken))>
            </cfif>

            <cfif NOT len(expected) OR trim(arguments.token) NEQ expected>
                <cfoutput>UNAUTHORIZED</cfoutput>
                <cfreturn>
            </cfif>

            <cfoutput>FPW legacy overdue alert runner is retired. Use runMonitoringEvaluator for canonical monitoring transitions and alerts.</cfoutput>

            <cfcatch>
                <cflog file="fpw-monitor" type="error" text="runOverdueAlerts failed: #cfcatch.message# #cfcatch.detail#">
                <cfoutput>SERVER_ERROR</cfoutput>
            </cfcatch>

        </cftry>

    </cffunction>

    <cffunction name="runMonitoringEvaluator" access="remote" returntype="void" output="true">
        <cfargument name="token" type="string" required="false" default="">
        <cfargument name="limit" type="numeric" required="false" default="100">
        <cfsetting enablecfoutputonly="true" showdebugoutput="false">
        <cfcontent type="application/json; charset=utf-8">
        <cfheader name="Cache-Control" value="no-store, no-cache, must-revalidate">
        <cfscript>
            var response = {};
            var expectedToken = "";
            var service = "";
            var runResult = {};

            try {
                if (structKeyExists(application, "monitorToken")) {
                    expectedToken = trim(toString(application.monitorToken));
                }

                if (!len(expectedToken) OR trim(arguments.token) NEQ expectedToken) {
                    response = {
                        SUCCESS = false,
                        ERROR = "UNAUTHORIZED",
                        MESSAGE = "Unauthorized."
                    };
                    writeOutput(serializeJSON(response));
                    return;
                }

                service = init();
                runResult = service.evaluateDueMonitoringRows(arguments.limit);
                response = {
                    SUCCESS = structKeyExists(runResult, "SUCCESS") ? runResult.SUCCESS : false,
                    PROCESSED_COUNT = structKeyExists(runResult, "PROCESSED_COUNT") ? runResult.PROCESSED_COUNT : 0,
                    FLOAT_PLAN_IDS = structKeyExists(runResult, "FLOAT_PLAN_IDS") ? runResult.FLOAT_PLAN_IDS : [],
                ARRIVAL_OBSERVATION = runResult.ARRIVAL_OBSERVATION,
                ARRIVAL_DELIVERY = runResult.ARRIVAL_DELIVERY
                };
                writeOutput(serializeJSON(response));
            } catch (any err) {
                writeLog(file = "fpw-monitor", type = "error", text = "runMonitoringEvaluator failed: " & err.message & " " & err.detail);
                response = {
                    SUCCESS = false,
                    ERROR = "SERVER_ERROR",
                    MESSAGE = "Server error."
                };
                writeOutput(serializeJSON(response));
            }
        </cfscript>
        <cfsetting enablecfoutputonly="false">
    </cffunction>

    <cffunction name="init" access="public" returntype="any" output="false">
        <cfargument name="datasource" type="string" required="false" default="fpw">
        <cfscript>
            var overnightTimingService = createObject("component", "fpw.api.v1.OvernightTimingService").init();
            variables.datasource = len(trim(arguments.datasource)) ? trim(arguments.datasource) : "fpw";
            variables.overnightTimingService = overnightTimingService;
            variables.localDayStartRule = overnightTimingService.getLocalDayStartRule();
            variables.activeRouteEveningHour = 18;
            variables.activeRouteEveningMinute = 0;
            variables.activeRouteEveningSecond = 0;
            variables.graceWindowMinutes = 60;
            variables.escalationDelayMinutes = 120;
            variables.allowedMonitoringModes = "basic,active_route";
            variables.allowedMonitorStates = "ACTIVE,LATE,MISSED,ESCALATED,RESOLVED,CLOSED";
            variables.allowedCheckinStatuses = "ON_TRACK,DELAYED,CHANGED_PLAN,NEED_ATTENTION,SECURE_FOR_NIGHT,ARRIVED";
            variables.allowedMonitorEvents = "MONITORING_STARTED,STATE_CHANGED,CHECKIN_RECEIVED,CHECKIN_LATE,CHECKIN_MISSED,CAPTAIN_ALERTED,CONTACT_ALERTED,SECURE_FOR_NIGHT_SET,SECURE_FOR_NIGHT_CLEARED,RESOLVED,MONITORING_CLOSED";
            return this;
        </cfscript>
    </cffunction>

    <cffunction name="startMonitoringForFloatPlan" access="public" returntype="struct" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfargument name="monitoringMode" type="string" required="true">
        <cfargument name="options" type="struct" required="false" default="#structNew()#">
        <cfscript>
            var result = { SUCCESS = false };
            var modeVal = normalizeMonitoringMode(arguments.monitoringMode);
            var context = {};
            var existing = {};
            var checkpoint = {};
            var expectedCheckinAt = "";
            var graceExpiresAt = "";
            var nextMonitorEvalAt = "";
            var monitorId = 0;
            var monitoringStartAt = getCurrentUtcTimestamp();
            var expectedCheckinOptions = {};
            var memberGateResult = {};
            var routeStartProof = {};
            var monitoringBaseAt = monitoringStartAt;

            if (arguments.floatPlanId LTE 0) {
                result.ERROR = "INVALID_ID";
                result.MESSAGE = "Float plan id is required.";
                return result;
            }
            if (!len(modeVal)) {
                result.ERROR = "INVALID_MONITORING_MODE";
                result.MESSAGE = "Monitoring mode must be basic or active_route.";
                return result;
            }

            context = loadFloatPlanMonitoringContext(arguments.floatPlanId);
            if (!context.SUCCESS) {
                return context;
            }
            context.monitoring_mode = modeVal;

            memberGateResult = getMemberAccessGateService().validateMonitoringMode(
                context.user_id,
                modeVal,
                arguments.floatPlanId
            );
            if (!memberGateResult.allowed) {
                return memberGateResult.response;
            }

            expectedCheckinOptions = duplicate(arguments.options);
            if (modeVal EQ "active_route") {
                routeStartProof = getRouteStartProofForFloatPlan(arguments.floatPlanId);
                if (
                    !structKeyExists(routeStartProof, "SUCCESS")
                    OR routeStartProof.SUCCESS NEQ true
                    OR !structKeyExists(routeStartProof, "HAS_START_PROOF")
                    OR !routeStartProof.HAS_START_PROOF
                ) {
                    result.ERROR = "ROUTE_TRIP_NOT_STARTED";
                    result.MESSAGE = "Route-backed monitoring starts only after the trip is explicitly started.";
                    return result;
                }
                if (structKeyExists(arguments.options, "baseAt") AND isDate(arguments.options.baseAt)) {
                    monitoringBaseAt = arguments.options.baseAt;
                } else if (structKeyExists(routeStartProof, "START_PROOF_AT") AND isDate(routeStartProof.START_PROOF_AT)) {
                    monitoringBaseAt = routeStartProof.START_PROOF_AT;
                }
                expectedCheckinOptions.baseAt = monitoringBaseAt;
            }

            transaction {
                context = loadFloatPlanMonitoringContext(arguments.floatPlanId, true);
                if (!context.SUCCESS) return context;
                context.monitoring_mode = modeVal;
                checkpoint = computeNextExpectedCheckin(context, "", expectedCheckinOptions);
                expectedCheckinAt = checkpoint.at;
                if (!isDate(expectedCheckinAt) AND checkpoint.kind NEQ "NO_EVENING") {
                    return {SUCCESS=false, ERROR="EXPECTED_CHECKIN_UNAVAILABLE", MESSAGE="Unable to compute the first expected monitoring checkpoint."};
                }
                graceExpiresAt = computeGraceExpiresAt(expectedCheckinAt, variables.graceWindowMinutes);
                nextMonitorEvalAt = computeInitialNextMonitorEvalAt(context, expectedCheckinAt, monitoringBaseAt, expectedCheckinOptions);
                existing = lockMonitoringRowByFloatPlanId(arguments.floatPlanId);
                if (existing.SUCCESS) {
                    if (uCase(trim(toString(existing.monitor_state))) EQ "CLOSED") {
                        result.ERROR = "MONITORING_CLOSED";
                        result.MESSAGE = "Closed monitoring cannot be restarted for this float plan.";
                        return result;
                    }
                    queryExecute(
                        "UPDATE floatplan_monitoring
                         SET user_id = :userId,
                             monitoring_mode = :monitoringMode,
                             monitor_state = 'ACTIVE',
                             is_monitoring_enabled = 1,
                             expected_checkin_at = :expectedCheckinAt,
                             checkpoint_kind = :checkpointKind,
                             grace_expires_at = :graceExpiresAt,
                             missed_at = NULL,
                             escalated_at = NULL,
                             resolved_at = NULL,
                             closed_at = NULL,
                             last_checkin_at = NULL,
                             last_checkin_status = NULL,
                             secure_for_night = 0,
                             secure_for_night_until = NULL,
                             escalation_delay_minutes = :escalationDelayMinutes,
                             grace_window_minutes = :graceWindowMinutes,
                             next_monitor_eval_at = :nextMonitorEvalAt,
                             last_monitor_eval_at = NULL,
                             last_captain_alert_at = NULL,
                             last_contact_alert_at = NULL
                         WHERE id = :monitoringId",
                        {
                            userId = { value = context.user_id, cfsqltype = "cf_sql_integer" },
                            monitoringMode = { value = modeVal, cfsqltype = "cf_sql_varchar" },
                            checkpointKind = checkpoint.kind,
                            expectedCheckinAt = checkpointTimeParam(expectedCheckinAt),
                            graceExpiresAt = checkpointTimeParam(graceExpiresAt),
                            escalationDelayMinutes = { value = variables.escalationDelayMinutes, cfsqltype = "cf_sql_integer" },
                            graceWindowMinutes = { value = variables.graceWindowMinutes, cfsqltype = "cf_sql_integer" },
                            nextMonitorEvalAt = checkpointTimeParam(nextMonitorEvalAt),
                            monitoringId = { value = existing.id, cfsqltype = "cf_sql_integer" }
                        },
                        { datasource = variables.datasource }
                    );
                    monitorId = existing.id;
                } else {
                    queryExecute(
                        "INSERT INTO floatplan_monitoring (
                            float_plan_id,
                            user_id,
                            monitoring_mode,
                            monitor_state,
                            is_monitoring_enabled,
                            expected_checkin_at,
                            checkpoint_kind,
                            grace_expires_at,
                            missed_at,
                            escalated_at,
                            resolved_at,
                            closed_at,
                            last_checkin_at,
                            last_checkin_status,
                            secure_for_night,
                            secure_for_night_until,
                            escalation_delay_minutes,
                            grace_window_minutes,
                            next_monitor_eval_at,
                            last_monitor_eval_at,
                            last_captain_alert_at,
                            last_contact_alert_at,
                            created_at,
                            updated_at
                        ) VALUES (
                            :floatPlanId,
                            :userId,
                            :monitoringMode,
                            'ACTIVE',
                            1,
                            :expectedCheckinAt,
                            :checkpointKind,
                            :graceExpiresAt,
                            NULL,
                            NULL,
                            NULL,
                            NULL,
                            NULL,
                            NULL,
                            0,
                            NULL,
                            :escalationDelayMinutes,
                            :graceWindowMinutes,
                            :nextMonitorEvalAt,
                            NULL,
                            NULL,
                            NULL,
                            UTC_TIMESTAMP(),
                            UTC_TIMESTAMP()
                        )",
                        {
                            floatPlanId = { value = arguments.floatPlanId, cfsqltype = "cf_sql_integer" },
                            userId = { value = context.user_id, cfsqltype = "cf_sql_integer" },
                            monitoringMode = { value = modeVal, cfsqltype = "cf_sql_varchar" },
                            checkpointKind = checkpoint.kind,
                            expectedCheckinAt = checkpointTimeParam(expectedCheckinAt),
                            graceExpiresAt = checkpointTimeParam(graceExpiresAt),
                            escalationDelayMinutes = { value = variables.escalationDelayMinutes, cfsqltype = "cf_sql_integer" },
                            graceWindowMinutes = { value = variables.graceWindowMinutes, cfsqltype = "cf_sql_integer" },
                            nextMonitorEvalAt = checkpointTimeParam(nextMonitorEvalAt)
                        },
                        { datasource = variables.datasource }
                    );
                    monitorId = val(queryExecute("SELECT LAST_INSERT_ID() AS newId", {}, { datasource = variables.datasource }).newId[1]);
                }

                appendMonitorEvent(monitorId, arguments.floatPlanId, context.user_id, "MONITORING_STARTED", {
                    actorType = "system",
                    eventAt = getCurrentUtcTimestamp(),
                    monitoring_mode = modeVal,
                    expected_checkin_at = expectedCheckinAt,
                    checkpoint_kind = checkpoint.kind,
                    grace_expires_at = graceExpiresAt
                });
                getArrivalOverdueService().syncPlan(arguments.floatPlanId, "ENROLL", context.user_id);
            }

            result.SUCCESS = true;
            result.MONITORING_ID = monitorId;
            result.FLOAT_PLAN_ID = arguments.floatPlanId;
            result.MONITORING_MODE = modeVal;
            result.MONITOR_STATE = "ACTIVE";
            result.EXPECTED_CHECKIN_AT = expectedCheckinAt;
            result.GRACE_EXPIRES_AT = graceExpiresAt;
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="startScheduledRouteMonitoringForFloatPlan" access="public" returntype="struct" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfscript>
            var result = { SUCCESS = false };
            var context = {};
            var memberGateResult = {};

            if (arguments.floatPlanId LTE 0) {
                result.ERROR = "INVALID_ID";
                result.MESSAGE = "Float plan id is required.";
                return result;
            }

            context = loadScheduledRouteMonitoringContext(arguments.floatPlanId);
            if (!context.SUCCESS) {
                return context;
            }

            memberGateResult = getMemberAccessGateService().requireTripOperationalAccess(
                context.user_id,
                arguments.floatPlanId
            );
            if (!memberGateResult.allowed) {
                return memberGateResult.response;
            }

            result.SUCCESS = true;
            result.SKIPPED = true;
            result.DEFERRED = true;
            result.REASON = "ROUTE_TRIP_NOT_STARTED_MONITORING_DEFERRED";
            result.FLOAT_PLAN_ID = arguments.floatPlanId;
            result.MONITORING_MODE = "active_route";
            result.MONITOR_STATE = "";
            result.SCHEDULED_MONITORING_STARTED = false;
            result.MESSAGE = "Route-backed monitoring starts only after the trip is explicitly started.";
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="computeInitialNextMonitorEvalAt" access="private" returntype="any" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfargument name="expectedCheckinAt" required="true">
        <cfargument name="monitoringStartAt" required="true">
        <cfargument name="options" type="struct" required="false" default="#structNew()#">
        <cfscript>
            var modeVal = normalizeMonitoringMode(structKeyExists(arguments.monitoringRow, "monitoring_mode") ? arguments.monitoringRow.monitoring_mode : "");
            var nextMonitorEvalAt = arguments.expectedCheckinAt;
            var adjustedOptions = {};

            if (!isDate(nextMonitorEvalAt)) {
                return "";
            }
            if (!isDate(arguments.monitoringStartAt)) {
                return nextMonitorEvalAt;
            }
            if (dateCompare(nextMonitorEvalAt, arguments.monitoringStartAt, "s") GT 0) {
                return nextMonitorEvalAt;
            }

            if (modeVal EQ "active_route") {
                adjustedOptions = duplicate(arguments.options);
                adjustedOptions.baseAt = arguments.monitoringStartAt;
                nextMonitorEvalAt = computeNextExpectedCheckin(arguments.monitoringRow, "", adjustedOptions).at;
                if (
                    isDate(nextMonitorEvalAt)
                    AND dateCompare(nextMonitorEvalAt, arguments.monitoringStartAt, "s") GT 0
                ) {
                    return nextMonitorEvalAt;
                }
            }

            return computeGraceExpiresAt(arguments.monitoringStartAt, variables.graceWindowMinutes);
        </cfscript>
    </cffunction>

    <cffunction name="recordMonitoringCheckin" access="public" returntype="struct" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfargument name="checkinStatus" type="string" required="true">
        <cfargument name="options" type="struct" required="false" default="#structNew()#">
        <cfscript>
            var result = { SUCCESS = false };
            var statusVal = normalizeCheckinStatus(arguments.checkinStatus);
            var monitoringRow = {};
            var nowTs = getCurrentUtcTimestamp();
            var checkpoint = {};
            var nextExpectedCheckin = "";
            var graceExpiresAt = "";
            var secureUntil = "";
            var rowBeforeTransition = {};
            var activeState = "";
            var transitionResult = {};

            if (arguments.floatPlanId LTE 0) {
                result.ERROR = "INVALID_ID";
                result.MESSAGE = "Float plan id is required.";
                return result;
            }
            if (!len(statusVal)) {
                result.ERROR = "INVALID_CHECKIN_STATUS";
                result.MESSAGE = "Monitoring check-in status is invalid.";
                return result;
            }
            if (statusVal EQ "ARRIVED") {
                result.ERROR = "FINAL_CLOSE_REQUIRED";
                result.MESSAGE = "Arrival closes monitoring through the final float plan close path.";
                return result;
            }

            transaction {
                monitoringRow = lockMonitoringRowByFloatPlanId(arguments.floatPlanId);
                if (!monitoringRow.SUCCESS) {
                    return monitoringRow;
                }
                if (!booleanValue(monitoringRow.is_monitoring_enabled) OR uCase(trim(toString(monitoringRow.monitor_state))) EQ "CLOSED") {
                    result.ERROR = "MONITORING_INACTIVE";
                    result.MESSAGE = "Monitoring is not active for this float plan.";
                    return result;
                }

                rowBeforeTransition = duplicate(monitoringRow);
                activeState = uCase(trim(toString(rowBeforeTransition.monitor_state)));

                var checkinMeta = {actorType="captain", eventAt=nowTs, checkinStatus=statusVal};
                if (len(arguments.options.reportedAtUtc ?: "")) checkinMeta["reported_at_utc"] = arguments.options.reportedAtUtc;
                appendMonitorEvent(monitoringRow.id, monitoringRow.float_plan_id, monitoringRow.user_id, "CHECKIN_RECEIVED", checkinMeta);

                if (listFindNoCase("MISSED,ESCALATED", monitoringRow.monitor_state)) {
                    transitionResult = transitionMonitorState(monitoringRow.id, activeState, "RESOLVED", {
                        actorType = "captain",
                        eventAt = nowTs,
                        checkinStatus = statusVal
                    });
                    if (
                        !structKeyExists(transitionResult, "SUCCESS")
                        OR transitionResult.SUCCESS NEQ true
                        OR !structKeyExists(transitionResult, "UPDATED")
                        OR transitionResult.UPDATED NEQ true
                    ) {
                        throw(message = "Monitoring state changed before check-in resolution could be recorded.");
                    }
                    appendMonitorEvent(monitoringRow.id, monitoringRow.float_plan_id, monitoringRow.user_id, "RESOLVED", {
                        actorType = "captain",
                        eventAt = nowTs,
                        checkinStatus = statusVal
                    });
                    activeState = "RESOLVED";
                }

                if (statusVal EQ "SECURE_FOR_NIGHT") {
                    secureUntil = secureVesselDefaultUtc(rowBeforeTransition, arguments.options);
                    // A minute-only form can confirm a filed checkpoint that also contains seconds.
                    if (len(arguments.options.expectedResumeUtc ?: "") AND left(arguments.options.expectedResumeUtc,16) NEQ left(secureUntil,16))
                        secureUntil = arguments.options.expectedResumeUtc;
                    if (!isUtcSqlTimestamp(secureUntil)) {
                        throw(message = "Unable to compute the secure-for-night checkpoint.", detail = "Expected monitoring checkpoint calculation failed.");
                    }
                    graceExpiresAt = addMinutesToUtcSql(secureUntil, rowBeforeTransition.grace_window_minutes);
                    if (!isUtcSqlTimestamp(graceExpiresAt)) {
                        throw(message = "Unable to compute the secure-for-night grace window.", detail = "Monitoring grace checkpoint calculation failed.");
                    }
                    queryExecute(
                        "UPDATE floatplan_monitoring
                         SET expected_checkin_at = :expectedCheckinAt,
                             grace_expires_at = :graceExpiresAt,
                             checkpoint_kind = 'DAILY_START',
                             secure_for_night = 1,
                             secure_for_night_until = :secureForNightUntil,
                             next_monitor_eval_at = :nextMonitorEvalAt,
                             last_checkin_at = :lastCheckinAt,
                             last_checkin_status = :lastCheckinStatus,
                             missed_at = NULL,
                             escalated_at = NULL,
                             last_captain_alert_at = NULL,
                             last_contact_alert_at = NULL,
                             last_monitor_eval_at = :lastMonitorEvalAt
                         WHERE id = :monitoringId",
                        {
                            expectedCheckinAt = { value = secureUntil, cfsqltype = "cf_sql_varchar" },
                            graceExpiresAt = { value = graceExpiresAt, cfsqltype = "cf_sql_varchar" },
                            secureForNightUntil = { value = secureUntil, cfsqltype = "cf_sql_varchar" },
                            nextMonitorEvalAt = { value = secureUntil, cfsqltype = "cf_sql_varchar" },
                            lastCheckinAt = { value = nowTs, cfsqltype = "cf_sql_timestamp" },
                            lastCheckinStatus = { value = statusVal, cfsqltype = "cf_sql_varchar" },
                            lastMonitorEvalAt = { value = nowTs, cfsqltype = "cf_sql_timestamp" },
                            monitoringId = { value = monitoringRow.id, cfsqltype = "cf_sql_integer" }
                        },
                        { datasource = variables.datasource }
                    );
                    appendMonitorEvent(monitoringRow.id, monitoringRow.float_plan_id, monitoringRow.user_id, "SECURE_FOR_NIGHT_SET", {
                        actorType = "captain",
                        eventAt = nowTs,
                        secure_for_night_until = secureUntil
                    });
                } else {
                    checkpoint = computeNextExpectedCheckin(rowBeforeTransition, statusVal, {
                        baseAt = nowTs,
                        considerPlannedReturn = true
                    });
                    nextExpectedCheckin = checkpoint.at;
                    if (!isDate(nextExpectedCheckin) AND checkpoint.kind NEQ "NO_EVENING") {
                        throw(message = "Unable to compute next expected monitoring checkpoint.", detail = "Expected monitoring checkpoint calculation failed.");
                    }
                    graceExpiresAt = computeGraceExpiresAt(nextExpectedCheckin, rowBeforeTransition.grace_window_minutes);

                    queryExecute(
                        "UPDATE floatplan_monitoring
                         SET expected_checkin_at = :expectedCheckinAt,
                             grace_expires_at = :graceExpiresAt,
                             checkpoint_kind = :checkpointKind,
                             secure_for_night = 0,
                             secure_for_night_until = NULL,
                             next_monitor_eval_at = :nextMonitorEvalAt,
                             last_checkin_at = :lastCheckinAt,
                             last_checkin_status = :lastCheckinStatus,
                             missed_at = NULL,
                             escalated_at = NULL,
                             last_captain_alert_at = NULL,
                             last_contact_alert_at = NULL,
                             last_monitor_eval_at = :lastMonitorEvalAt
                         WHERE id = :monitoringId",
                        {
                            checkpointKind = checkpoint.kind,
                            expectedCheckinAt = checkpointTimeParam(nextExpectedCheckin),
                            graceExpiresAt = checkpointTimeParam(graceExpiresAt),
                            nextMonitorEvalAt = checkpointTimeParam(nextExpectedCheckin),
                            lastCheckinAt = { value = nowTs, cfsqltype = "cf_sql_timestamp" },
                            lastCheckinStatus = { value = statusVal, cfsqltype = "cf_sql_varchar" },
                            lastMonitorEvalAt = { value = nowTs, cfsqltype = "cf_sql_timestamp" },
                            monitoringId = { value = monitoringRow.id, cfsqltype = "cf_sql_integer" }
                        },
                        { datasource = variables.datasource }
                    );
                }

                if (activeState NEQ "ACTIVE") {
                    transitionResult = transitionMonitorState(monitoringRow.id, activeState, "ACTIVE", {
                        actorType = "captain",
                        eventAt = nowTs,
                        checkinStatus = statusVal,
                        next_expected_checkin_at = nextExpectedCheckin
                    });
                    if (
                        !structKeyExists(transitionResult, "SUCCESS")
                        OR transitionResult.SUCCESS NEQ true
                        OR !structKeyExists(transitionResult, "UPDATED")
                        OR transitionResult.UPDATED NEQ true
                    ) {
                        throw(message = "Monitoring state changed before check-in activation could be recorded.");
                    }
                }
            }

            result.SUCCESS = true;
            result.MONITORING_ID = monitoringRow.id;
            result.FLOAT_PLAN_ID = monitoringRow.float_plan_id;
            result.MONITOR_STATE = "ACTIVE";
            result.LAST_CHECKIN_STATUS = statusVal;
            result.EXPECTED_CHECKIN_AT = nextExpectedCheckin;
            result.GRACE_EXPIRES_AT = graceExpiresAt;
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="evaluateMonitoringCycle" access="public" returntype="struct" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfargument name="scheduled" type="boolean" required="false" default="false">
        <cfscript>
            var result = { SUCCESS = false };
            var monitoringRow = {};
            var monitorability = {};
            var nowTs = getCurrentUtcTimestamp();
            var kind = "";
            var transitionResult = {};

            if (arguments.floatPlanId LTE 0) {
                result.ERROR = "INVALID_ID";
                result.MESSAGE = "Float plan id is required.";
                return result;
            }

            transaction {
                monitoringRow = lockMonitoringRowByFloatPlanId(arguments.floatPlanId);
                if (!monitoringRow.SUCCESS) {
                    return monitoringRow;
                }
                if (!booleanValue(monitoringRow.is_monitoring_enabled) OR uCase(trim(toString(monitoringRow.monitor_state))) EQ "CLOSED") {
                    result.SUCCESS = true;
                    result.SKIPPED = true;
                    result.REASON = "DISABLED_OR_CLOSED";
                    return result;
                }
                monitorability = getMonitoringRowMonitorability(monitoringRow);
                if (!monitorability.MONITORABLE) {
                    result.SUCCESS = true;
                    result.SKIPPED = true;
                    result.REASON = monitorability.REASON;
                    result.MONITOR_STATE = monitoringRow.monitor_state;
                    return result;
                }

                // The plan and monitor locks cover this check through both alert handoffs.
                kind = identifyCheckpointKind(monitoringRow, monitoringRow.return_time_utc_raw);
                if (kind EQ "EVENING" AND !eveningEligible(monitoringRow, monitoringRow.expected_checkin_utc_raw)) {
                    replaceRoutineCheckpoint(monitoringRow, {kind="NO_EVENING", at=""}, nowTs);
                    return {SUCCESS=true, SKIPPED=true, REASON="EVENING_NOT_REQUIRED", MONITOR_STATE="ACTIVE"};
                }
                if (arguments.scheduled AND (!isDate(monitoringRow.next_monitor_eval_at)
                    OR dateCompare(nowTs, monitoringRow.next_monitor_eval_at, "s") LT 0)) {
                    return {SUCCESS=true, SKIPPED=true, REASON="NOT_DUE", MONITOR_STATE=monitoringRow.monitor_state};
                }
                if (isOvernightSuppressed(monitoringRow, nowTs)) {
                    queryExecute(
                        "UPDATE floatplan_monitoring
                         SET last_monitor_eval_at = :lastMonitorEvalAt,
                             next_monitor_eval_at = :nextMonitorEvalAt
                         WHERE id = :monitoringId",
                        {
                            lastMonitorEvalAt = { value = nowTs, cfsqltype = "cf_sql_timestamp" },
                            nextMonitorEvalAt = { value = monitoringRow.expected_checkin_at, cfsqltype = "cf_sql_timestamp" },
                            monitoringId = { value = monitoringRow.id, cfsqltype = "cf_sql_integer" }
                        },
                        { datasource = variables.datasource }
                    );
                    result.SUCCESS = true;
                    result.SKIPPED = true;
                    result.REASON = "OVERNIGHT_SUPPRESSED";
                    result.MONITOR_STATE = monitoringRow.monitor_state;
                    return result;
                }

                if (
                    monitoringRow.monitor_state EQ "MISSED"
                    AND isDate(monitoringRow.missed_at)
                    AND dateCompare(nowTs, dateAdd("n", monitoringRow.escalation_delay_minutes, monitoringRow.missed_at), "s") GT 0
                ) {
                    transitionResult = transitionMonitorState(monitoringRow.id, "MISSED", "ESCALATED", {
                        actorType = "system",
                        eventAt = nowTs,
                        evaluator_path = "missed_to_escalated"
                    });
                    if (
                        !structKeyExists(transitionResult, "SUCCESS")
                        OR transitionResult.SUCCESS NEQ true
                        OR !structKeyExists(transitionResult, "UPDATED")
                        OR transitionResult.UPDATED NEQ true
                    ) {
                        throw(message = "Monitoring state changed before escalation could be recorded.");
                    }
                    queryExecute(
                        "UPDATE floatplan_monitoring
                         SET escalated_at = COALESCE(escalated_at, :escalatedAt),
                             last_monitor_eval_at = :lastMonitorEvalAt,
                             next_monitor_eval_at = NULL
                         WHERE id = :monitoringId",
                        {
                            escalatedAt = { value = nowTs, cfsqltype = "cf_sql_timestamp" },
                            lastMonitorEvalAt = { value = nowTs, cfsqltype = "cf_sql_timestamp" },
                            monitoringId = { value = monitoringRow.id, cfsqltype = "cf_sql_integer" }
                        },
                        { datasource = variables.datasource }
                    );
                    markContactAlertEligible(monitoringRow, nowTs);
                    result.SUCCESS = true;
                    result.MONITOR_STATE = "ESCALATED";
                    return result;
                }

                if (
                    isDate(monitoringRow.grace_expires_at)
                    AND dateCompare(nowTs, monitoringRow.grace_expires_at, "s") GT 0
                    AND listFindNoCase("ACTIVE,LATE", monitoringRow.monitor_state)
                ) {
                    transitionResult = transitionMonitorState(monitoringRow.id, monitoringRow.monitor_state, "MISSED", {
                        actorType = "system",
                        eventAt = nowTs,
                        evaluator_path = "late_to_missed"
                    });
                    if (
                        !structKeyExists(transitionResult, "SUCCESS")
                        OR transitionResult.SUCCESS NEQ true
                        OR !structKeyExists(transitionResult, "UPDATED")
                        OR transitionResult.UPDATED NEQ true
                    ) {
                        throw(message = "Monitoring state changed before missed status could be recorded.");
                    }
                    queryExecute(
                        "UPDATE floatplan_monitoring
                         SET missed_at = COALESCE(missed_at, :missedAt),
                             last_monitor_eval_at = :lastMonitorEvalAt,
                             next_monitor_eval_at = :nextMonitorEvalAt
                         WHERE id = :monitoringId",
                        {
                            missedAt = { value = nowTs, cfsqltype = "cf_sql_timestamp" },
                            lastMonitorEvalAt = { value = nowTs, cfsqltype = "cf_sql_timestamp" },
                            nextMonitorEvalAt = { value = dateAdd("n", monitoringRow.escalation_delay_minutes, nowTs), cfsqltype = "cf_sql_timestamp" },
                            monitoringId = { value = monitoringRow.id, cfsqltype = "cf_sql_integer" }
                        },
                        { datasource = variables.datasource }
                    );
                    appendMonitorEvent(monitoringRow.id, monitoringRow.float_plan_id, monitoringRow.user_id, "CHECKIN_MISSED", {
                        actorType = "system",
                        eventAt = nowTs
                    });
                    markCaptainAlertEligible(monitoringRow, nowTs);
                    result.SUCCESS = true;
                    result.MONITOR_STATE = "MISSED";
                    return result;
                }

                if (
                    monitoringRow.monitor_state EQ "ACTIVE"
                    AND isDate(monitoringRow.expected_checkin_at)
                    AND isDate(monitoringRow.grace_expires_at)
                    AND dateCompare(nowTs, monitoringRow.expected_checkin_at, "s") GT 0
                    AND dateCompare(nowTs, monitoringRow.grace_expires_at, "s") LTE 0
                ) {
                    transitionResult = transitionMonitorState(monitoringRow.id, "ACTIVE", "LATE", {
                        actorType = "system",
                        eventAt = nowTs,
                        evaluator_path = "active_to_late"
                    });
                    if (
                        !structKeyExists(transitionResult, "SUCCESS")
                        OR transitionResult.SUCCESS NEQ true
                        OR !structKeyExists(transitionResult, "UPDATED")
                        OR transitionResult.UPDATED NEQ true
                    ) {
                        throw(message = "Monitoring state changed before late status could be recorded.");
                    }
                    queryExecute(
                        "UPDATE floatplan_monitoring
                         SET last_monitor_eval_at = :lastMonitorEvalAt,
                             next_monitor_eval_at = :nextMonitorEvalAt
                         WHERE id = :monitoringId",
                        {
                            lastMonitorEvalAt = { value = nowTs, cfsqltype = "cf_sql_timestamp" },
                            nextMonitorEvalAt = { value = monitoringRow.grace_expires_at, cfsqltype = "cf_sql_timestamp" },
                            monitoringId = { value = monitoringRow.id, cfsqltype = "cf_sql_integer" }
                        },
                        { datasource = variables.datasource }
                    );
                    appendMonitorEvent(monitoringRow.id, monitoringRow.float_plan_id, monitoringRow.user_id, "CHECKIN_LATE", {
                        actorType = "system",
                        eventAt = nowTs
                    });
                    result.SUCCESS = true;
                    result.MONITOR_STATE = "LATE";
                    return result;
                }

                queryExecute(
                    "UPDATE floatplan_monitoring
                     SET last_monitor_eval_at = :lastMonitorEvalAt
                     WHERE id = :monitoringId",
                    {
                        lastMonitorEvalAt = { value = nowTs, cfsqltype = "cf_sql_timestamp" },
                        monitoringId = { value = monitoringRow.id, cfsqltype = "cf_sql_integer" }
                    },
                    { datasource = variables.datasource }
                );
            }

            result.SUCCESS = true;
            result.MONITOR_STATE = monitoringRow.monitor_state;
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="getArrivalOverdueService" access="private" returntype="any" output="false">
        <cfreturn createObject("component", "fpw.api.v1.ArrivalOverdueService").init(variables.datasource)>
    </cffunction>

    <cffunction name="evaluateDueMonitoringRows" access="public" returntype="struct" output="false">
        <cfargument name="limit" type="numeric" required="false" default="100">
        <cfscript>
            var routine = {};
            var observation = {};
            var arrivalDelivery = {};
            try {
                routine = evaluateDueRoutineCheckins(arguments.limit);
            } finally {
                try {
                    observation = getArrivalOverdueService().evaluateDue(arguments.limit);
                } catch (any observationError) {
                    observation = {success=false, errors=1};
                    writeLog(file="fpw-monitor", type="error", text="Independent arrival observation could not complete.");
                }
                try {
                    arrivalDelivery = createObject("component","fpw.api.v1.ArrivalOverdueDeliveryService")
                        .init(variables.datasource).runCycle(arguments.limit);
                } catch (any deliveryError) {
                    arrivalDelivery = {errors=1};
                    writeLog(file="fpw-monitor",type="error",text="Initial arrival delivery pass could not complete.");
                }
            }
            routine.ARRIVAL_OBSERVATION = observation;
            routine.ARRIVAL_DELIVERY = arrivalDelivery;
            return routine;
        </cfscript>
    </cffunction>

    <cffunction name="evaluateDueRoutineCheckins" access="private" returntype="struct" output="false">
        <cfargument name="limit" type="numeric" required="false" default="100">
        <cfscript>
            var result = { SUCCESS = true, PROCESSED_COUNT = 0, FLOAT_PLAN_IDS = [] };
            var qDue = queryNew("");
            var rowIndex = 0;
            var evalResult = {};
            var limitVal = max(1, int(arguments.limit));

            qDue = queryExecute(
                "SELECT fm.id, fm.float_plan_id
                 FROM floatplan_monitoring fm
                 INNER JOIN floatplans fp
                   ON fp.floatPlanId = fm.float_plan_id
                 LEFT JOIN route_instances ri
                   ON ri.id = fp.route_instance_id
                 WHERE fm.is_monitoring_enabled = 1
                   AND UPPER(TRIM(fm.monitor_state)) <> 'CLOSED'
                   AND UPPER(TRIM(COALESCE(fp.`status`, ''))) NOT IN ('CLOSED','CANCELLED','CANCELED','EXPIRED')
                   AND (fm.next_monitor_eval_at <= UTC_TIMESTAMP()
                        OR (fm.checkpoint_kind IS NULL AND fm.expected_checkin_at IS NOT NULL
                            AND (fm.next_monitor_eval_at IS NOT NULL OR fm.monitor_state='ESCALATED')))
                   AND (
                       fp.route_instance_id IS NULL
                       OR fp.route_instance_id <= 0
                       OR ri.started_at IS NOT NULL
                       OR EXISTS (
                           SELECT 1
                           FROM route_instance_leg_progress rilp
                           WHERE rilp.route_instance_id = fp.route_instance_id
                             AND rilp.user_id = fp.userId
                             AND (
                                 rilp.leg_started_at IS NOT NULL
                                 OR rilp.completed_at IS NOT NULL
                                 OR UPPER(TRIM(COALESCE(rilp.status, ''))) IN ('STARTED','IN_PROGRESS','COMPLETED')
                             )
                       )
                   )
                 ORDER BY CASE WHEN fm.next_monitor_eval_at <= UTC_TIMESTAMP() THEN 0 ELSE 1 END,
                          fm.next_monitor_eval_at ASC, fm.id ASC
                 LIMIT #limitVal#",
                {},
                { datasource = variables.datasource }
            );

            for (rowIndex = 1; rowIndex LTE qDue.recordCount; rowIndex++) {
                evalResult = evaluateMonitoringCycle(qDue.float_plan_id[rowIndex], true);
                if (structKeyExists(evalResult, "SUCCESS") AND evalResult.SUCCESS) {
                    result.PROCESSED_COUNT++;
                    arrayAppend(result.FLOAT_PLAN_IDS, val(qDue.float_plan_id[rowIndex]));
                }
            }

            return result;
        </cfscript>
    </cffunction>

    <cffunction name="closeMonitoringForFloatPlan" access="public" returntype="struct" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfargument name="closeReason" type="string" required="false" default="">
        <cfscript>
            var result = { SUCCESS = false };
            var monitoringRow = {};
            var closeAt = getCurrentUtcTimestamp();
            var closeReasonVal = trim(arguments.closeReason);
            var transitionResult = {};

            if (arguments.floatPlanId LTE 0) {
                result.ERROR = "INVALID_ID";
                result.MESSAGE = "Float plan id is required.";
                return result;
            }

            transaction {
                // Lifecycle writers take the plan lock before monitoring and arrival rows.
                queryExecute("SELECT floatPlanId FROM floatplans WHERE floatPlanId=:id FOR UPDATE",
                    {id={value=arguments.floatPlanId,cfsqltype="cf_sql_integer"}},{datasource=variables.datasource});
                monitoringRow = lockMonitoringRowByFloatPlanId(arguments.floatPlanId);
                // Suppress arrival work in the same transaction as the canonical monitor stop.
                getArrivalOverdueService().syncPlan(arguments.floatPlanId, closeReasonVal EQ "admin_dashboard" ? "ADMIN_STOP" : "MONITOR_STOPPED");
                if (!monitoringRow.SUCCESS) {
                    result.SUCCESS = true;
                    result.CLOSED = false;
                    result.MESSAGE = "No monitoring row exists for this float plan.";
                    return result;
                }

                if (uCase(trim(toString(monitoringRow.monitor_state))) EQ "CLOSED") {
                    result.SUCCESS = true;
                    result.CLOSED = true;
                    result.MESSAGE = "Monitoring is already closed.";
                    return result;
                }

                transitionResult = transitionMonitorState(monitoringRow.id, monitoringRow.monitor_state, "CLOSED", {
                    actorType = "system",
                    eventAt = closeAt,
                    close_reason = closeReasonVal
                });
                if (
                    !structKeyExists(transitionResult, "SUCCESS")
                    OR transitionResult.SUCCESS NEQ true
                    OR !structKeyExists(transitionResult, "UPDATED")
                    OR transitionResult.UPDATED NEQ true
                ) {
                    throw(message = "Monitoring state changed before close could be recorded.");
                }
                queryExecute(
                    "UPDATE floatplan_monitoring
                     SET is_monitoring_enabled = 0,
                         next_monitor_eval_at = NULL,
                         secure_for_night = 0,
                         secure_for_night_until = NULL,
                         closed_at = COALESCE(closed_at, :closedAt),
                         updated_at = UTC_TIMESTAMP()
                     WHERE id = :monitoringId",
                    {
                        closedAt = { value = closeAt, cfsqltype = "cf_sql_timestamp" },
                        monitoringId = { value = monitoringRow.id, cfsqltype = "cf_sql_integer" }
                    },
                    { datasource = variables.datasource }
                );
                appendMonitorEvent(monitoringRow.id, monitoringRow.float_plan_id, monitoringRow.user_id, "MONITORING_CLOSED", {
                    actorType = "system",
                    eventAt = closeAt,
                    close_reason = closeReasonVal,
                    fromState = monitoringRow.monitor_state,
                    toState = "CLOSED"
                });
            }

            result.SUCCESS = true;
            result.CLOSED = true;
            result.FLOAT_PLAN_ID = monitoringRow.float_plan_id;
            result.MONITOR_STATE = "CLOSED";
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="loadFloatPlanMonitoringContext" access="private" returntype="struct" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfargument name="forUpdate" type="boolean" required="false" default="false">
        <cfscript>
            var result = { SUCCESS = false };
            var qPlan = queryNew("");
            var activeRouteTimeZoneId = "";
            var returnTimeZoneId = "";

            qPlan = queryExecute(
                "SELECT
                    fp.floatplanId,
                    fp.userId,
                    fp.floatPlanName,
                    fp.departureTime,
                    fp.departureTimeUTC,
                    fp.returnTime,
                    fp.returnTimeUTC,
                    DATE_FORMAT(fp.departureTimeUTC, '%Y-%m-%d %H:%i:%s') AS departure_time_utc_raw,
                    DATE_FORMAT(fp.returnTimeUTC, '%Y-%m-%d %H:%i:%s') AS return_time_utc_raw,
                    fp.returnTimezone,
                    fp.returnTZ,
                    fp.departTimezone,
                    fp.departureTZ,
                    fp.route_instance_id,
                    TIME_FORMAT(fp.dailyStartLocalTime, '%H:%i:%s') AS dailyStartLocalTime
                 FROM floatplans fp
                 WHERE fp.floatplanId = :floatPlanId
                 LIMIT 1" & (arguments.forUpdate ? " FOR UPDATE" : ""),
                {
                    floatPlanId = { value = arguments.floatPlanId, cfsqltype = "cf_sql_integer" }
                },
                { datasource = variables.datasource }
            );

            if (qPlan.recordCount EQ 0) {
                result.ERROR = "FLOAT_PLAN_NOT_FOUND";
                result.MESSAGE = "Float plan could not be found.";
                return result;
            }

            activeRouteTimeZoneId = trim(toString(qPlan.departureTZ[1] ?: qPlan.departTimezone[1] ?: ""));
            returnTimeZoneId = isNull(qPlan.returnTZ[1]) ? "" : trim(toString(qPlan.returnTZ[1]));
            if (!len(returnTimeZoneId)) {
                returnTimeZoneId = isNull(qPlan.returnTimezone[1]) ? "" : trim(toString(qPlan.returnTimezone[1]));
            }

            result.SUCCESS = true;
            result.float_plan_id = val(qPlan.floatplanId[1]);
            result.user_id = val(qPlan.userId[1]);
            result.float_plan_name = isNull(qPlan.floatPlanName[1]) ? "" : trim(toString(qPlan.floatPlanName[1]));
            result.departure_time = isNull(qPlan.departureTimeUTC[1]) ? "" : qPlan.departureTimeUTC[1];
            result.return_time = isNull(qPlan.returnTimeUTC[1]) ? "" : qPlan.returnTimeUTC[1];
            result.departure_time_utc_raw = qPlan.departure_time_utc_raw[1] ?: "";
            result.return_time_utc_raw = qPlan.return_time_utc_raw[1] ?: "";
            result.return_timezone = returnTimeZoneId;
            result.departure_timezone = activeRouteTimeZoneId;
            result.route_instance_id = isNull(qPlan.route_instance_id[1]) ? 0 : val(qPlan.route_instance_id[1]);
            result.current_leg_number = 0;
            result.total_legs = 0;
            result.route_progress_status = "";
            result.daily_start_local_time = isNull(qPlan.dailyStartLocalTime[1]) ? "" : trim(toString(qPlan.dailyStartLocalTime[1]));
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="loadScheduledRouteMonitoringContext" access="private" returntype="struct" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfscript>
            var result = { SUCCESS = false };
            var qPlan = queryNew("");

            qPlan = queryExecute(
                "SELECT
                    fp.floatplanId,
                    fp.userId,
                    fp.departureTimeUTC,
                    fp.route_instance_id,
                    ri.started_at AS route_started_at,
                    UPPER(TRIM(fp.`status`)) AS status_value,
                    (
                        SELECT COUNT(*)
                        FROM route_instance_legs ril
                        WHERE ril.route_instance_id = fp.route_instance_id
                    ) AS route_leg_count,
                    (
                        SELECT COUNT(*)
                        FROM route_instance_leg_progress rilp
                        WHERE rilp.route_instance_id = fp.route_instance_id
                          AND rilp.user_id = fp.userId
                          AND (
                              rilp.leg_started_at IS NOT NULL
                              OR rilp.completed_at IS NOT NULL
                              OR UPPER(TRIM(COALESCE(rilp.status, ''))) IN ('STARTED','IN_PROGRESS','COMPLETED')
                          )
                    ) AS started_progress_count
                 FROM floatplans fp
                 LEFT JOIN route_instances ri
                   ON ri.id = fp.route_instance_id
                 WHERE fp.floatplanId = :floatPlanId
                 LIMIT 1",
                {
                    floatPlanId = { value = arguments.floatPlanId, cfsqltype = "cf_sql_integer" }
                },
                { datasource = variables.datasource }
            );

            if (qPlan.recordCount EQ 0) {
                result.ERROR = "FLOAT_PLAN_NOT_FOUND";
                result.MESSAGE = "Float plan could not be found.";
                return result;
            }
            if (uCase(trim(toString(qPlan.status_value[1]))) NEQ "ACTIVE") {
                result.ERROR = "ACTIVE_ROUTE_FLOAT_PLAN_REQUIRED";
                result.MESSAGE = "Scheduled monitoring can only be initialized for active route-backed float plans.";
                return result;
            }
            if (isNull(qPlan.route_instance_id[1]) OR val(qPlan.route_instance_id[1]) LTE 0) {
                result.ERROR = "ROUTE_INSTANCE_REQUIRED";
                result.MESSAGE = "A route instance is required before scheduled monitoring can start.";
                return result;
            }
            if (val(qPlan.route_leg_count[1]) LTE 0) {
                result.ERROR = "ROUTE_LEGS_REQUIRED";
                result.MESSAGE = "Route legs are required before scheduled monitoring can start.";
                return result;
            }
            if (isNull(qPlan.departureTimeUTC[1]) OR !isDate(qPlan.departureTimeUTC[1])) {
                result.ERROR = "SCHEDULED_DEPARTURE_REQUIRED";
                result.MESSAGE = "A valid scheduled departure is required before scheduled monitoring can start.";
                return result;
            }

            result.SUCCESS = true;
            result.float_plan_id = val(qPlan.floatplanId[1]);
            result.user_id = val(qPlan.userId[1]);
            result.departure_time = qPlan.departureTimeUTC[1];
            result.route_instance_id = val(qPlan.route_instance_id[1]);
            result.route_started_at = isNull(qPlan.route_started_at[1]) ? "" : qPlan.route_started_at[1];
            result.route_leg_count = val(qPlan.route_leg_count[1]);
            result.started_progress_count = val(qPlan.started_progress_count[1]);
            result.has_start_proof = (isDate(result.route_started_at) OR result.started_progress_count GT 0);
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="getRouteStartProofForFloatPlan" access="private" returntype="struct" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfscript>
            var result = { SUCCESS = false, IS_ROUTE_BACKED = false, HAS_START_PROOF = false, START_PROOF_AT = "" };
            var qProof = queryNew("");

            qProof = queryExecute(
                "SELECT
                    fp.floatplanId,
                    fp.userId,
                    fp.route_instance_id,
                    UPPER(TRIM(COALESCE(fp.`status`, ''))) AS plan_status,
                    ri.started_at AS route_started_at,
                    (
                        SELECT COUNT(*)
                        FROM route_instance_leg_progress rilp
                        WHERE rilp.route_instance_id = fp.route_instance_id
                          AND rilp.user_id = fp.userId
                          AND (
                              rilp.leg_started_at IS NOT NULL
                              OR rilp.completed_at IS NOT NULL
                              OR UPPER(TRIM(COALESCE(rilp.status, ''))) IN ('STARTED','IN_PROGRESS','COMPLETED')
                          )
                    ) AS started_progress_count,
                    (
                        SELECT MIN(COALESCE(rilp.leg_started_at, rilp.completed_at))
                        FROM route_instance_leg_progress rilp
                        WHERE rilp.route_instance_id = fp.route_instance_id
                          AND rilp.user_id = fp.userId
                          AND (
                              rilp.leg_started_at IS NOT NULL
                              OR rilp.completed_at IS NOT NULL
                              OR UPPER(TRIM(COALESCE(rilp.status, ''))) IN ('STARTED','IN_PROGRESS','COMPLETED')
                          )
                    ) AS first_progress_at
                 FROM floatplans fp
                 LEFT JOIN route_instances ri
                   ON ri.id = fp.route_instance_id
                 WHERE fp.floatplanId = :floatPlanId
                 LIMIT 1",
                {
                    floatPlanId = { value = arguments.floatPlanId, cfsqltype = "cf_sql_integer" }
                },
                { datasource = variables.datasource }
            );

            if (qProof.recordCount EQ 0) {
                result.ERROR = "FLOAT_PLAN_NOT_FOUND";
                result.MESSAGE = "Float plan could not be found.";
                return result;
            }

            result.SUCCESS = true;
            result.FLOAT_PLAN_ID = val(qProof.floatplanId[1]);
            result.USER_ID = val(qProof.userId[1]);
            result.ROUTE_INSTANCE_ID = isNull(qProof.route_instance_id[1]) ? 0 : val(qProof.route_instance_id[1]);
            result.PLAN_STATUS = isNull(qProof.plan_status[1]) ? "" : trim(toString(qProof.plan_status[1]));
            result.IS_ROUTE_BACKED = (result.ROUTE_INSTANCE_ID GT 0);
            result.ROUTE_STARTED_AT = isNull(qProof.route_started_at[1]) ? "" : qProof.route_started_at[1];
            result.STARTED_PROGRESS_COUNT = val(qProof.started_progress_count[1]);
            result.FIRST_PROGRESS_AT = isNull(qProof.first_progress_at[1]) ? "" : qProof.first_progress_at[1];
            result.HAS_START_PROOF = (
                isDate(result.ROUTE_STARTED_AT)
                OR result.STARTED_PROGRESS_COUNT GT 0
            );
            if (isDate(result.ROUTE_STARTED_AT)) {
                result.START_PROOF_AT = result.ROUTE_STARTED_AT;
            } else if (isDate(result.FIRST_PROGRESS_AT)) {
                result.START_PROOF_AT = result.FIRST_PROGRESS_AT;
            }
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="getMonitoringRowMonitorability" access="private" returntype="struct" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfscript>
            var result = { MONITORABLE = true, REASON = "" };
            var modeVal = normalizeMonitoringMode(structKeyExists(arguments.monitoringRow, "monitoring_mode") ? arguments.monitoringRow.monitoring_mode : "");
            var routeInstanceIdVal = structKeyExists(arguments.monitoringRow, "route_instance_id") ? val(arguments.monitoringRow.route_instance_id) : 0;
            var planStatusVal = structKeyExists(arguments.monitoringRow, "float_plan_status") ? uCase(trim(toString(arguments.monitoringRow.float_plan_status))) : "";
            var routeStartProof = {};

            if (!booleanValue(arguments.monitoringRow.is_monitoring_enabled) OR arguments.monitoringRow.monitor_state EQ "CLOSED") {
                result.MONITORABLE = false;
                result.REASON = "DISABLED_OR_CLOSED";
                return result;
            }
            if (listFindNoCase("CLOSED,CANCELLED,CANCELED,EXPIRED", planStatusVal)) {
                result.MONITORABLE = false;
                result.REASON = (planStatusVal EQ "EXPIRED" ? "FLOAT_PLAN_EXPIRED" : "FLOAT_PLAN_CLOSED");
                return result;
            }
            if (modeVal EQ "active_route" OR routeInstanceIdVal GT 0) {
                routeStartProof = getRouteStartProofForFloatPlan(arguments.monitoringRow.float_plan_id);
                if (
                    !structKeyExists(routeStartProof, "SUCCESS")
                    OR routeStartProof.SUCCESS NEQ true
                    OR !structKeyExists(routeStartProof, "HAS_START_PROOF")
                    OR !routeStartProof.HAS_START_PROOF
                ) {
                    result.MONITORABLE = false;
                    result.REASON = "ROUTE_TRIP_NOT_STARTED";
                    result.ROUTE_START_PROOF = routeStartProof;
                    return result;
                }
                result.ROUTE_START_PROOF = routeStartProof;
            }
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="getMonitoringRowByFloatPlanId" access="private" returntype="struct" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfargument name="forUpdate" type="boolean" required="false" default="false">
        <cfscript>
            var result = { SUCCESS = false };
            var qRow = queryNew("");
            var qPlan = queryNew("");
            var selectSql = "";

            // Match the plan-before-monitor lock order used by arrival edits and closure.
            qPlan = queryExecute(
                "SELECT
                    fp.route_instance_id,
                    UPPER(TRIM(COALESCE(fp.`status`, ''))) AS float_plan_status,
                    fp.returnTimeUTC AS return_time,
                    DATE_FORMAT(fp.departureTime, '%Y-%m-%d %H:%i:%s') AS departure_time_local_raw,
                    DATE_FORMAT(fp.departureTimeUTC, '%Y-%m-%d %H:%i:%s') AS departure_time_utc_raw,
                    CASE
                        WHEN fp.departureTime IS NOT NULL AND fp.departureTimeUTC IS NOT NULL
                        THEN TIMESTAMPDIFF(MINUTE, fp.departureTime, fp.departureTimeUTC)
                        ELSE NULL
                    END AS departure_utc_offset_minutes,
                    DATE_FORMAT(fp.returnTime, '%Y-%m-%d %H:%i:%s') AS return_time_local_raw,
                    DATE_FORMAT(fp.returnTimeUTC, '%Y-%m-%d %H:%i:%s') AS return_time_utc_raw,
                    CASE
                        WHEN fp.returnTime IS NOT NULL AND fp.returnTimeUTC IS NOT NULL
                        THEN TIMESTAMPDIFF(MINUTE, fp.returnTime, fp.returnTimeUTC)
                        ELSE NULL
                    END AS return_utc_offset_minutes,
                    TIME_FORMAT(fp.dailyStartLocalTime, '%H:%i:%s') AS daily_start_local_time,
                    CASE
                        WHEN fp.departureTZ IS NOT NULL AND LENGTH(TRIM(fp.departureTZ)) > 0 THEN TRIM(fp.departureTZ)
                        WHEN fp.departTimezone IS NOT NULL AND LENGTH(TRIM(fp.departTimezone)) > 0 THEN TRIM(fp.departTimezone)
                        ELSE ''
                    END AS departure_timezone
                 FROM floatplans fp
                 WHERE fp.floatplanId = :floatPlanId
                 LIMIT 1" & (arguments.forUpdate ? " FOR UPDATE" : ""),
                {
                    floatPlanId = { value = arguments.floatPlanId, cfsqltype = "cf_sql_integer" }
                },
                { datasource = variables.datasource }
            );

            selectSql = "SELECT
                    fm.id,
                    fm.float_plan_id,
                    fm.user_id,
                    fm.monitoring_mode,
                    fm.monitor_state,
                    fm.is_monitoring_enabled,
                    fm.expected_checkin_at,
                    DATE_FORMAT(fm.expected_checkin_at, '%Y-%m-%d %H:%i:%s') AS expected_checkin_utc_raw,
                    fm.checkpoint_kind,
                    fm.grace_expires_at,
                    fm.missed_at,
                    fm.escalated_at,
                    fm.resolved_at,
                    fm.closed_at,
                    fm.last_checkin_at,
                    fm.last_checkin_status,
                    fm.secure_for_night,
                    fm.secure_for_night_until,
                    DATE_FORMAT(fm.secure_for_night_until, '%Y-%m-%d %H:%i:%s') AS secure_until_raw,
                    fm.escalation_delay_minutes,
                    fm.grace_window_minutes,
                    fm.next_monitor_eval_at,
                    fm.last_monitor_eval_at,
                    fm.last_captain_alert_at,
                    fm.last_contact_alert_at,
                    fm.created_at,
                    fm.updated_at
                 FROM floatplan_monitoring fm
                 WHERE fm.float_plan_id = :floatPlanId
                 LIMIT 1";
            if (arguments.forUpdate) {
                selectSql &= " FOR UPDATE";
            }

            qRow = queryExecute(
                selectSql,
                {
                    floatPlanId = { value = arguments.floatPlanId, cfsqltype = "cf_sql_integer" }
                },
                { datasource = variables.datasource }
            );

            if (qRow.recordCount EQ 0) {
                result.ERROR = "MONITORING_NOT_FOUND";
                result.MESSAGE = "Monitoring row could not be found.";
                return result;
            }

            result.SUCCESS = true;
            result.id = val(qRow.id[1]);
            result.float_plan_id = val(qRow.float_plan_id[1]);
            result.user_id = val(qRow.user_id[1]);
            result.monitoring_mode = trim(toString(qRow.monitoring_mode[1]));
            result.monitor_state = trim(toString(qRow.monitor_state[1]));
            result.is_monitoring_enabled = booleanValue(qRow.is_monitoring_enabled[1]);
            result.checkpoint_kind = isNull(qRow.checkpoint_kind[1]) ? "" : qRow.checkpoint_kind[1];
            result.expected_checkin_at = isNull(qRow.expected_checkin_at[1]) ? "" : qRow.expected_checkin_at[1];
            result.expected_checkin_utc_raw = qRow.expected_checkin_utc_raw[1] ?: "";
            result.secure_until_raw = qRow.secure_until_raw[1] ?: "";
            result.grace_expires_at = isNull(qRow.grace_expires_at[1]) ? "" : qRow.grace_expires_at[1];
            result.missed_at = isNull(qRow.missed_at[1]) ? "" : qRow.missed_at[1];
            result.escalated_at = isNull(qRow.escalated_at[1]) ? "" : qRow.escalated_at[1];
            result.resolved_at = isNull(qRow.resolved_at[1]) ? "" : qRow.resolved_at[1];
            result.closed_at = isNull(qRow.closed_at[1]) ? "" : qRow.closed_at[1];
            result.last_checkin_at = isNull(qRow.last_checkin_at[1]) ? "" : qRow.last_checkin_at[1];
            result.last_checkin_status = isNull(qRow.last_checkin_status[1]) ? "" : trim(toString(qRow.last_checkin_status[1]));
            result.secure_for_night = booleanValue(qRow.secure_for_night[1]);
            result.secure_for_night_until = isNull(qRow.secure_for_night_until[1]) ? "" : qRow.secure_for_night_until[1];
            result.escalation_delay_minutes = val(qRow.escalation_delay_minutes[1]);
            result.grace_window_minutes = val(qRow.grace_window_minutes[1]);
            result.next_monitor_eval_at = isNull(qRow.next_monitor_eval_at[1]) ? "" : qRow.next_monitor_eval_at[1];
            result.last_monitor_eval_at = isNull(qRow.last_monitor_eval_at[1]) ? "" : qRow.last_monitor_eval_at[1];
            result.last_captain_alert_at = isNull(qRow.last_captain_alert_at[1]) ? "" : qRow.last_captain_alert_at[1];
            result.last_contact_alert_at = isNull(qRow.last_contact_alert_at[1]) ? "" : qRow.last_contact_alert_at[1];
            result.created_at = isNull(qRow.created_at[1]) ? "" : qRow.created_at[1];
            result.updated_at = isNull(qRow.updated_at[1]) ? "" : qRow.updated_at[1];
            if (qPlan.recordCount EQ 1) {
                result.route_instance_id = isNull(qPlan.route_instance_id[1]) ? 0 : val(qPlan.route_instance_id[1]);
                result.float_plan_status = isNull(qPlan.float_plan_status[1]) ? "" : trim(toString(qPlan.float_plan_status[1]));
                result.return_time = isNull(qPlan.return_time[1]) ? "" : qPlan.return_time[1];
                result.departure_time_local_raw = isNull(qPlan.departure_time_local_raw[1]) ? "" : trim(toString(qPlan.departure_time_local_raw[1]));
                result.departure_time_utc_raw = isNull(qPlan.departure_time_utc_raw[1]) ? "" : trim(toString(qPlan.departure_time_utc_raw[1]));
                result.departure_utc_offset_minutes = isNull(qPlan.departure_utc_offset_minutes[1]) ? "" : trim(toString(qPlan.departure_utc_offset_minutes[1]));
                result.return_time_local_raw = isNull(qPlan.return_time_local_raw[1]) ? "" : trim(toString(qPlan.return_time_local_raw[1]));
                result.return_time_utc_raw = isNull(qPlan.return_time_utc_raw[1]) ? "" : trim(toString(qPlan.return_time_utc_raw[1]));
                result.return_utc_offset_minutes = isNull(qPlan.return_utc_offset_minutes[1]) ? "" : trim(toString(qPlan.return_utc_offset_minutes[1]));
                result.daily_start_local_time = isNull(qPlan.daily_start_local_time[1]) ? "" : trim(toString(qPlan.daily_start_local_time[1]));
                result.departure_timezone = isNull(qPlan.departure_timezone[1]) ? "" : trim(toString(qPlan.departure_timezone[1]));
            } else {
                result.route_instance_id = 0;
                result.float_plan_status = "";
                result.return_time = "";
                result.departure_time_local_raw = "";
                result.departure_time_utc_raw = "";
                result.departure_utc_offset_minutes = "";
                result.return_time_local_raw = "";
                result.return_time_utc_raw = "";
                result.return_utc_offset_minutes = "";
                result.daily_start_local_time = "";
                result.departure_timezone = "";
            }
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="lockMonitoringRowByFloatPlanId" access="private" returntype="struct" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfscript>
            return getMonitoringRowByFloatPlanId(arguments.floatPlanId, true);
        </cfscript>
    </cffunction>

    <cffunction name="computeNextExpectedCheckin" access="private" returntype="struct" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfargument name="checkinStatus" type="string" required="false" default="">
        <cfargument name="options" type="struct" required="false" default="#structNew()#">
        <cfscript>
            var modeVal = normalizeMonitoringMode(structKeyExists(arguments.monitoringRow, "monitoring_mode") ? arguments.monitoringRow.monitoring_mode : "");
            var statusVal = normalizeCheckinStatus(arguments.checkinStatus);
            var returnTime = structKeyExists(arguments.monitoringRow, "return_time") ? arguments.monitoringRow.return_time : "";
            var activeRouteTimeZoneId = getActiveRouteTimeZoneId(arguments.monitoringRow);
            var baseAt = structKeyExists(arguments.options, "baseAt") AND isDate(arguments.options.baseAt) ? arguments.options.baseAt : getCurrentUtcTimestamp();
            var checkpoint = {};

            if (statusVal EQ "SECURE_FOR_NIGHT") {
                return {kind="DAILY_START", at=computeSecureForNightUntil(arguments.monitoringRow, arguments.options)};
            }
            if (modeVal EQ "basic") {
                return {kind="PLANNED_RETURN", at=returnTime};
            }
            if (modeVal EQ "active_route" AND len(activeRouteTimeZoneId)) {
                checkpoint = computeActiveRouteCheckpoint(baseAt, activeRouteTimeZoneId,
                    structKeyExists(arguments.options, "forceNextMorning") AND arguments.options.forceNextMorning, arguments.monitoringRow);
                if (structKeyExists(arguments.options, "considerPlannedReturn") AND booleanValue(arguments.options.considerPlannedReturn)) {
                    checkpoint = selectEarlierPlannedReturnCheckpoint(arguments.monitoringRow, baseAt, checkpoint);
                }
                if (checkpoint.kind EQ "EVENING" AND isDate(checkpoint.at) AND !eveningEligible(arguments.monitoringRow, checkpoint.at)) {
                    return {kind="NO_EVENING", at=""};
                }
                return checkpoint;
            }
            return {kind="", at=""};
        </cfscript>
    </cffunction>

    <cffunction name="checkpointTimeParam" access="private" returntype="struct" output="false">
        <cfargument name="stamp" required="true">
        <cfreturn {value=arguments.stamp, cfsqltype="cf_sql_timestamp", null=!isDate(arguments.stamp)}>
    </cffunction>

    <cffunction name="eveningEligible" access="private" returntype="boolean" output="false">
        <cfargument name="row" type="struct" required="true">
        <cfargument name="checkpointUtc" required="true">
        <cfscript>
            var zone = getActiveRouteTimeZoneId(arguments.row);
            var departure = arguments.row.departure_time_utc_raw ?: arguments.row.departure_time ?: "";
            var departLocal = convertUtcToLocal(departure, zone);
            var arrivalLocal = convertUtcToLocal(arguments.row.return_time_utc_raw ?: arguments.row.return_time, zone);
            var checkLocal = convertUtcToLocal(arguments.checkpointUtc, zone);
            return isDate(departLocal) AND isDate(arrivalLocal) AND isDate(checkLocal)
                AND dateCompare(arrivalLocal, departLocal, "d") GT 0
                AND dateCompare(arrivalLocal, checkLocal, "d") GT 0;
        </cfscript>
    </cffunction>

    <cffunction name="identifyCheckpointKind" access="private" returntype="string" output="false">
        <cfargument name="row" type="struct" required="true">
        <cfargument name="priorReturn" required="true">
        <cfscript>
            var kind = arguments.row.checkpoint_kind;
            var stamp = arguments.row.expected_checkin_utc_raw;
            if (len(kind) OR !isDate(stamp)) return kind;
            // Before the migration a single timestamp represented all three checkpoint sources.
            if (arguments.row.secure_for_night) {
                kind = "DAILY_START";
            } else if (arguments.row.monitoring_mode EQ "basic" OR
                       (isDate(arguments.priorReturn) AND dateCompare(stamp, arguments.priorReturn, "s") EQ 0)) {
                kind = "PLANNED_RETURN";
            } else {
                var wall = convertUtcToLocal(stamp, getActiveRouteTimeZoneId(arguments.row));
                var daily = resolveMonitoringRowLocalDayStartRule(arguments.row);
                kind = "LEGACY";
                if (isDate(wall) AND timeFormat(wall, "HH:mm:ss") EQ "18:00:00"
                    AND !(daily.local_day_start_hour EQ 18 AND daily.local_day_start_minute EQ 0 AND daily.local_day_start_second EQ 0)) {
                    // A prior day's Daily Start can occupy the same clock time. Require a scheduling
                    // action on the checkpoint day, before 6, before identifying a legacy evening.
                    var starts = queryExecute("SELECT ri.started_at, MAX(g.leg_started_at) AS leg_start
                        FROM route_instances ri LEFT JOIN route_instance_leg_progress g
                          ON g.route_instance_id=ri.id AND g.user_id=ri.user_id
                        WHERE ri.id=:route AND ri.user_id=:owner GROUP BY ri.id,ri.started_at",
                        {route=arguments.row.route_instance_id, owner=arguments.row.user_id},{datasource=variables.datasource});
                    var anchor = arguments.row.last_checkin_at;
                    if (starts.recordCount) {
                        for (var field in ["started_at","leg_start"]) {
                            var started = starts[field][1] ?: "";
                            if (isDate(started) AND (!isDate(anchor) OR dateCompare(started,anchor,"s") GT 0)) anchor=started;
                        }
                    }
                    var localAnchor = convertUtcToLocal(anchor, getActiveRouteTimeZoneId(arguments.row));
                    if (isDate(localAnchor) AND dateCompare(wall,localAnchor,"d") EQ 0
                        AND dateCompare(wall,localAnchor,"s") GT 0) kind="EVENING";
                }
            }
            queryExecute("UPDATE floatplan_monitoring SET checkpoint_kind=:kind WHERE id=:id",
                {kind=kind, id=arguments.row.id}, {datasource=variables.datasource});
            return kind;
        </cfscript>
    </cffunction>

    <cffunction name="replaceRoutineCheckpoint" access="private" returntype="void" output="false">
        <cfargument name="row" type="struct" required="true">
        <cfargument name="checkpoint" type="struct" required="true">
        <cfargument name="nowUtc" required="true">
        <cfscript>
            if (arguments.row.monitor_state NEQ "ACTIVE") {
                var change = transitionMonitorState(arguments.row.id, arguments.row.monitor_state, "ACTIVE",
                    {actorType="system", eventAt=arguments.nowUtc});
                if (!change.SUCCESS OR !change.UPDATED) throw(message="Routine checkpoint changed during reconciliation.");
            }
            var grace = computeGraceExpiresAt(arguments.checkpoint.at, arguments.row.grace_window_minutes);
            queryExecute("UPDATE floatplan_monitoring SET checkpoint_kind=:kind, expected_checkin_at=:stamp,
                next_monitor_eval_at=:stamp, grace_expires_at=:grace, secure_for_night=0, secure_for_night_until=NULL,
                missed_at=NULL, escalated_at=NULL,
                last_captain_alert_at=NULL, last_contact_alert_at=NULL WHERE id=:id",
                {kind=arguments.checkpoint.kind, stamp=checkpointTimeParam(arguments.checkpoint.at),
                 grace=checkpointTimeParam(grace), id=arguments.row.id}, {datasource=variables.datasource});
        </cfscript>
    </cffunction>

    <cffunction name="reconcileArrivalEdit" access="public" returntype="void" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfargument name="priorReturnUtc" required="true">
        <cfscript>
            // Called only inside the authorized save transaction, after the plan's new deadline is stored.
            var row = lockMonitoringRowByFloatPlanId(arguments.floatPlanId);
            if (!row.SUCCESS OR row.monitoring_mode NEQ "active_route" OR row.secure_for_night) return;
            if (!getMonitoringRowMonitorability(row).MONITORABLE) return;
            var kind = identifyCheckpointKind(row, arguments.priorReturnUtc);
            if (!listFindNoCase("EVENING,NO_EVENING,PLANNED_RETURN", kind)) return;
            var nowUtc = getCurrentUtcTimestamp();
            var checkpoint = {kind="NO_EVENING", at=""};
            if (kind EQ "EVENING") {
                if (eveningEligible(row, row.expected_checkin_utc_raw)) return;
            } else if (kind EQ "PLANNED_RETURN") {
                checkpoint = computeNextExpectedCheckin(row, "", {baseAt=nowUtc, considerPlannedReturn=true});
                if (!len(checkpoint.kind)) throw(message="Cannot reconcile a planned-return checkpoint.");
            } else {
                var zone = getActiveRouteTimeZoneId(row);
                var wall = convertUtcToLocal(nowUtc, zone);
                if (!isDate(wall)) return;
                if (!isBeforeEveningCheckpoint(wall)) wall = dateAdd("d", 1, wall);
                var evening = convertLocalToUtc(buildLocalDateTime(wall, variables.activeRouteEveningHour, 0, 0), zone);
                if (!eveningEligible(row, evening)) return;
                checkpoint = {kind="EVENING", at=evening};
            }
            replaceRoutineCheckpoint(row, checkpoint, nowUtc);
        </cfscript>
    </cffunction>

    <cffunction name="computeGraceExpiresAt" access="private" returntype="any" output="false">
        <cfargument name="expectedCheckinAt" required="true">
        <cfargument name="graceWindowMinutes" type="numeric" required="true">
        <cfscript>
            if (!isDate(arguments.expectedCheckinAt)) {
                return "";
            }
            return dateAdd("n", arguments.graceWindowMinutes, arguments.expectedCheckinAt);
        </cfscript>
    </cffunction>

    <cfscript>
        public string function secureVesselResumeUtc(required string localMinute, required string timezone) {
            if (!reFind("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}$", arguments.localMinute)) return "";
            var wall = replace(arguments.localMinute, "T", " ") & ":00";
            var instant = convertLocalToUtc(wall, arguments.timezone);
            if (!isDate(instant)) return "";
            var stamp = normalizeMonitorTimestamp(instant);
            return compare(stamp, getCurrentUtcSqlTimestamp()) GT 0 ? stamp : "";
        }

        public string function getSecureVesselDefaultLocal(required numeric floatPlanId) {
            var row = getMonitoringRowByFloatPlanId(arguments.floatPlanId);
            if (!row.SUCCESS) return "";
            var stamp = secureVesselDefaultUtc(row, {});
            if (!len(stamp)) return "";
            var localStamp = formatUtcWallTimeForMonitorZone(parseMonitorDateTime(stamp), getActiveRouteTimeZoneId(row));
            return replace(left(localStamp, 16), " ", "T");
        }

        private string function secureVesselDefaultUtc(required struct row, required struct options) {
            if (arguments.row.secure_for_night AND len(arguments.row.secure_until_raw)) return arguments.row.secure_until_raw;
            // Only the stay at the completed intermediate leg applies while its successor is unstarted.
            var stop = queryExecute("SELECT fp.planned_leg_delays_json, ri.generated_route_id, leg.leg_order, leg.start_name, leg.end_name
                FROM floatplans fp JOIN route_instances ri ON ri.id=fp.route_instance_id AND ri.user_id=fp.userId
                JOIN route_instance_legs leg ON leg.route_instance_id=ri.id
                JOIN route_instance_leg_progress p ON p.route_instance_id=ri.id AND p.user_id=fp.userId AND p.leg_order=leg.leg_order
                WHERE fp.floatplanId=:plan AND fp.userId=:owner AND fp.planned_leg_delays_json IS NOT NULL
                  AND p.completed_at IS NOT NULL AND EXISTS (SELECT 1 FROM route_instance_legs n
                     WHERE n.route_instance_id=ri.id AND n.leg_order>leg.leg_order)
                  AND NOT EXISTS (SELECT 1 FROM route_instance_leg_progress n WHERE n.route_instance_id=ri.id AND n.user_id=fp.userId
                     AND n.leg_order>leg.leg_order AND (n.leg_started_at IS NOT NULL OR n.completed_at IS NOT NULL))
                ORDER BY leg.leg_order DESC LIMIT 1",
                {plan=arguments.row.float_plan_id,owner=arguments.row.user_id},{datasource=variables.datasource});
            if (stop.recordCount AND isJSON(stop.planned_leg_delays_json[1])) {
                var stays = deserializeJSON(stop.planned_leg_delays_json[1]);
                for (var stay in stays) {
                    if (val(stay.legOrder ?: 0) NEQ stop.leg_order[1] OR val(stay.minutes ?: 0) LTE 0
                        OR compare(trim(stay.startName ?: ""),trim(stop.start_name[1])) OR compare(trim(stay.endName ?: ""),trim(stop.end_name[1]))) continue;
                    var timing = {routeInstanceId=arguments.row.route_instance_id, timezone=getActiveRouteTimeZoneId(arguments.row),
                        departureUtc=replace(arguments.row.departure_time_utc_raw," ","T") & "Z", delays=stays};
                    var timeline = createObject("component", "RouteTimelineService").init(variables.datasource);
                    var anchors = timeline.plannedStayDepartures(arguments.row.user_id, val(stop.generated_route_id[1]), timing);
                    var anchor = anchors[toString(stop.leg_order[1])] ?: "";
                    if (len(anchor)) {
                        var stamp = left(replace(anchor,"T"," "),19);
                        if (compare(stamp,getCurrentUtcSqlTimestamp()) GT 0) return stamp;
                    }
                    break;
                }
            }
            return computeSecureForNightUntil(arguments.row,arguments.options);
        }
    </cfscript>

    <cffunction name="computeSecureForNightUntil" access="private" returntype="any" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfargument name="options" type="struct" required="false" default="#structNew()#">
        <cfscript>
            var activeRouteTimeZoneId = getActiveRouteTimeZoneId(arguments.monitoringRow);
            var referenceUtc = structKeyExists(arguments.options, "baseAt") ? normalizeUtcSqlTimestamp(arguments.options.baseAt) : "";
            var allowSameDayFuture = structKeyExists(arguments.options, "allowSameDayFuture") AND booleanValue(arguments.options.allowSameDayFuture);
            var localReference = "";
            var targetLocal = "";
            var localDayStartRule = resolveMonitoringRowLocalDayStartRule(arguments.monitoringRow);
            var todayTarget = "";
            var referenceOffset = {};
            var targetOffset = {};

            if (!len(activeRouteTimeZoneId)) {
                return "";
            }
            if (!len(referenceUtc)) {
                referenceUtc = getCurrentUtcSqlTimestamp();
            }
            if (!len(referenceUtc)) {
                return "";
            }

            referenceOffset = resolveScheduleOffsetMinutesForUtcReference(arguments.monitoringRow, referenceUtc);
            if (!referenceOffset.success) {
                return "";
            }

            localReference = shiftSqlTimestampByMinutes(referenceUtc, -referenceOffset.minutes);
            if (!isUtcSqlTimestamp(localReference)) {
                return "";
            }

            if (allowSameDayFuture) {
                todayTarget = buildLocalSqlDateTime(localReference, localDayStartRule);
                if (isUtcSqlTimestamp(todayTarget) AND compare(todayTarget, localReference) GT 0) {
                    targetLocal = todayTarget;
                }
            }

            if (!isUtcSqlTimestamp(targetLocal)) {
                targetLocal = buildLocalSqlDateTime(shiftSqlTimestampByDays(localReference, 1), localDayStartRule);
            }
            if (!isUtcSqlTimestamp(targetLocal)) {
                return "";
            }

            targetOffset = resolveScheduleOffsetMinutesForLocalTarget(arguments.monitoringRow, targetLocal);
            if (!targetOffset.success) {
                return "";
            }
            return shiftSqlTimestampByMinutes(targetLocal, targetOffset.minutes);
        </cfscript>
    </cffunction>

    <cffunction name="isOvernightSuppressed" access="private" returntype="boolean" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfargument name="nowTs" required="true">
        <cfscript>
            return (
                structKeyExists(arguments.monitoringRow, "monitoring_mode")
                AND arguments.monitoringRow.monitoring_mode EQ "active_route"
                AND booleanValue(structKeyExists(arguments.monitoringRow, "secure_for_night") ? arguments.monitoringRow.secure_for_night : 0)
                AND structKeyExists(arguments.monitoringRow, "secure_for_night_until")
                AND isDate(arguments.monitoringRow.secure_for_night_until)
                AND isDate(arguments.nowTs)
                AND dateCompare(arguments.nowTs, arguments.monitoringRow.secure_for_night_until, "s") LTE 0
            );
        </cfscript>
    </cffunction>

    <cffunction name="transitionMonitorState" access="private" returntype="struct" output="false">
        <cfargument name="monitoringId" type="numeric" required="true">
        <cfargument name="fromState" type="string" required="true">
        <cfargument name="toState" type="string" required="true">
        <cfargument name="meta" type="struct" required="false" default="#structNew()#">
        <cfscript>
            var result = { SUCCESS = false };
            var eventAt = structKeyExists(arguments.meta, "eventAt") AND isDate(arguments.meta.eventAt) ? arguments.meta.eventAt : getCurrentUtcTimestamp();
            var qIdentity = queryNew("");
            var updateSql = "";
            var transitionUpdateResult = {};
            var fromStateVal = uCase(trim(arguments.fromState));
            var toStateVal = uCase(trim(arguments.toState));

            if (arguments.monitoringId LTE 0) {
                result.ERROR = "INVALID_ID";
                result.MESSAGE = "Monitoring id is required.";
                return result;
            }
            if (!listFindNoCase(variables.allowedMonitorStates, fromStateVal)) {
                result.ERROR = "INVALID_MONITOR_STATE";
                result.MESSAGE = "Source monitor state is invalid.";
                return result;
            }
            if (!listFindNoCase(variables.allowedMonitorStates, toStateVal)) {
                result.ERROR = "INVALID_MONITOR_STATE";
                result.MESSAGE = "Target monitor state is invalid.";
                return result;
            }

            qIdentity = queryExecute(
                "SELECT float_plan_id, user_id
                 FROM floatplan_monitoring
                 WHERE id = :monitoringId
                 LIMIT 1",
                {
                    monitoringId = { value = arguments.monitoringId, cfsqltype = "cf_sql_integer" }
                },
                { datasource = variables.datasource }
            );
            if (qIdentity.recordCount EQ 0) {
                result.ERROR = "MONITORING_NOT_FOUND";
                result.MESSAGE = "No monitoring row exists for this id.";
                return result;
            }

            updateSql = "UPDATE floatplan_monitoring SET monitor_state = :toState";
            if (toStateVal EQ "MISSED") {
                updateSql &= ", missed_at = COALESCE(missed_at, :eventAt)";
            } else if (toStateVal EQ "ESCALATED") {
                updateSql &= ", escalated_at = COALESCE(escalated_at, :eventAt)";
            } else if (toStateVal EQ "RESOLVED") {
                updateSql &= ", resolved_at = :eventAt";
            } else if (toStateVal EQ "CLOSED") {
                updateSql &= ", closed_at = COALESCE(closed_at, :eventAt)";
            }
            updateSql &= " WHERE id = :monitoringId AND monitor_state = :fromState";

            queryExecute(
                updateSql,
                {
                    toState = { value = toStateVal, cfsqltype = "cf_sql_varchar" },
                    fromState = { value = fromStateVal, cfsqltype = "cf_sql_varchar" },
                    eventAt = { value = eventAt, cfsqltype = "cf_sql_timestamp" },
                    monitoringId = { value = arguments.monitoringId, cfsqltype = "cf_sql_integer" }
                },
                { datasource = variables.datasource, result = "local.transitionUpdateResult" }
            );

            if (!structKeyExists(transitionUpdateResult, "recordCount") OR val(transitionUpdateResult.recordCount) NEQ 1) {
                result.SUCCESS = true;
                result.UPDATED = false;
                result.REASON = "STATE_CHANGED_BEFORE_UPDATE";
                result.FROM_STATE = fromStateVal;
                result.TO_STATE = toStateVal;
                return result;
            }

            appendMonitorEvent(arguments.monitoringId, val(qIdentity.float_plan_id[1]), val(qIdentity.user_id[1]), "STATE_CHANGED", {
                actorType = structKeyExists(arguments.meta, "actorType") ? arguments.meta.actorType : "system",
                eventAt = eventAt,
                fromState = fromStateVal,
                toState = toStateVal,
                checkinStatus = structKeyExists(arguments.meta, "checkinStatus") ? arguments.meta.checkinStatus : ""
            });

            result.SUCCESS = true;
            result.UPDATED = true;
            result.FROM_STATE = fromStateVal;
            result.TO_STATE = toStateVal;
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="appendMonitorEvent" access="private" returntype="struct" output="false">
        <cfargument name="monitoringId" type="numeric" required="true">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfargument name="userId" type="numeric" required="true">
        <cfargument name="eventType" type="string" required="true">
        <cfargument name="meta" type="struct" required="false" default="#structNew()#">
        <cfscript>
            var result = { SUCCESS = false };
            var eventTypeVal = trim(arguments.eventType);
            var actorTypeVal = structKeyExists(arguments.meta, "actorType") ? trim(toString(arguments.meta.actorType)) : "system";
            var eventAtVal = structKeyExists(arguments.meta, "eventAt") AND isDate(arguments.meta.eventAt) ? arguments.meta.eventAt : getCurrentUtcTimestamp();
            var fromStateVal = structKeyExists(arguments.meta, "fromState") ? trim(toString(arguments.meta.fromState)) : "";
            var toStateVal = structKeyExists(arguments.meta, "toState") ? trim(toString(arguments.meta.toState)) : "";
            var checkinStatusVal = structKeyExists(arguments.meta, "checkinStatus") ? normalizeCheckinStatus(arguments.meta.checkinStatus) : "";
            var metaCopy = duplicate(arguments.meta);
            var metaJsonVal = "";

            if (!listFindNoCase(variables.allowedMonitorEvents, eventTypeVal)) {
                result.ERROR = "INVALID_EVENT_TYPE";
                result.MESSAGE = "Monitoring event type is invalid.";
                return result;
            }
            if (listFindNoCase("system,captain,admin", actorTypeVal) EQ 0) {
                actorTypeVal = "system";
            }

            structDelete(metaCopy, "actorType", false);
            structDelete(metaCopy, "eventAt", false);
            structDelete(metaCopy, "fromState", false);
            structDelete(metaCopy, "toState", false);
            structDelete(metaCopy, "checkinStatus", false);
            metaJsonVal = structIsEmpty(metaCopy) ? "" : serializeJSON(metaCopy);

            queryExecute(
                "INSERT INTO floatplan_monitor_events (
                    monitoring_id,
                    float_plan_id,
                    user_id,
                    event_type,
                    from_state,
                    to_state,
                    event_at,
                    checkin_status,
                    actor_type,
                    meta_json,
                    created_at
                ) VALUES (
                    :monitoringId,
                    :floatPlanId,
                    :userId,
                    :eventType,
                    :fromState,
                    :toState,
                    :eventAt,
                    :checkinStatus,
                    :actorType,
                    :metaJson,
                    UTC_TIMESTAMP()
                )",
                {
                    monitoringId = { value = arguments.monitoringId, cfsqltype = "cf_sql_integer" },
                    floatPlanId = { value = arguments.floatPlanId, cfsqltype = "cf_sql_integer" },
                    userId = { value = arguments.userId, cfsqltype = "cf_sql_integer" },
                    eventType = { value = eventTypeVal, cfsqltype = "cf_sql_varchar" },
                    fromState = { value = fromStateVal, cfsqltype = "cf_sql_varchar", null = NOT len(fromStateVal) },
                    toState = { value = toStateVal, cfsqltype = "cf_sql_varchar", null = NOT len(toStateVal) },
                    eventAt = { value = eventAtVal, cfsqltype = "cf_sql_timestamp" },
                    checkinStatus = { value = checkinStatusVal, cfsqltype = "cf_sql_varchar", null = NOT len(checkinStatusVal) },
                    actorType = { value = actorTypeVal, cfsqltype = "cf_sql_varchar" },
                    metaJson = { value = metaJsonVal, cfsqltype = "cf_sql_longvarchar", null = NOT len(metaJsonVal) }
                },
                { datasource = variables.datasource }
            );

            result.SUCCESS = true;
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="resetMonitoringCycleFields" access="private" returntype="void" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfscript>
            queryExecute(
                "UPDATE floatplan_monitoring
                 SET missed_at = NULL,
                     escalated_at = NULL,
                     last_captain_alert_at = NULL,
                     last_contact_alert_at = NULL
                 WHERE id = :monitoringId",
                {
                    monitoringId = { value = arguments.monitoringRow.id, cfsqltype = "cf_sql_integer" }
                },
                { datasource = variables.datasource }
            );
        </cfscript>
    </cffunction>

    <cffunction name="markCaptainAlertEligible" access="private" returntype="void" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfargument name="nowTs" required="true">
        <cfscript>
            var alertService = createObject("component", "fpw.api.v1.OverdueAlertService").init();
            queryExecute(
                "UPDATE floatplan_monitoring
                 SET last_captain_alert_at = :alertAt
                 WHERE id = :monitoringId",
                {
                    alertAt = { value = arguments.nowTs, cfsqltype = "cf_sql_timestamp" },
                    monitoringId = { value = arguments.monitoringRow.id, cfsqltype = "cf_sql_integer" }
                },
                { datasource = variables.datasource }
            );
            appendMonitorEvent(arguments.monitoringRow.id, arguments.monitoringRow.float_plan_id, arguments.monitoringRow.user_id, "CAPTAIN_ALERTED", {
                actorType = "system",
                eventAt = arguments.nowTs
            });
            try {
                alertService.sendMonitoringMissedOwnerEmail(
                    arguments.monitoringRow.float_plan_id,
                    arguments.monitoringRow.id,
                    arguments.nowTs
                );
            } catch (any ignoredAlertError) {}
        </cfscript>
    </cffunction>

    <cffunction name="markContactAlertEligible" access="private" returntype="void" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfargument name="nowTs" required="true">
        <cfscript>
            var alertService = createObject("component", "fpw.api.v1.OverdueAlertService").init();
            queryExecute(
                "UPDATE floatplan_monitoring
                 SET last_contact_alert_at = :alertAt
                 WHERE id = :monitoringId",
                {
                    alertAt = { value = arguments.nowTs, cfsqltype = "cf_sql_timestamp" },
                    monitoringId = { value = arguments.monitoringRow.id, cfsqltype = "cf_sql_integer" }
                },
                { datasource = variables.datasource }
            );
            appendMonitorEvent(arguments.monitoringRow.id, arguments.monitoringRow.float_plan_id, arguments.monitoringRow.user_id, "CONTACT_ALERTED", {
                actorType = "system",
                eventAt = arguments.nowTs
            });
            try {
                alertService.sendMonitoringEscalatedContactEmail(
                    arguments.monitoringRow.float_plan_id,
                    arguments.monitoringRow.id,
                    arguments.nowTs
                );
            } catch (any ignoredAlertError) {}
        </cfscript>
    </cffunction>

    <cffunction name="computeActiveRouteCheckpoint" access="private" returntype="struct" output="false">
        <cfargument name="referenceUtc" required="true">
        <cfargument name="timeZoneId" type="string" required="true">
        <cfargument name="forceNextMorning" type="boolean" required="false" default="false">
        <cfargument name="monitoringRow" type="struct" required="false" default="#structNew()#">
        <cfscript>
            var localReference = convertUtcToLocal(arguments.referenceUtc, arguments.timeZoneId);
            var targetLocal = "";
            var kind = "DAILY_START";
            var localDayStartRule = resolveMonitoringRowLocalDayStartRule(arguments.monitoringRow);
            if (!isDate(localReference) OR !len(trim(arguments.timeZoneId))) {
                return {kind="", at=""};
            }
            if (arguments.forceNextMorning) {
                targetLocal = buildLocalDateTime(
                    dateAdd("d", 1, localReference),
                    localDayStartRule.local_day_start_hour,
                    localDayStartRule.local_day_start_minute,
                    localDayStartRule.local_day_start_second
                );
            } else if (isBeforeEveningCheckpoint(localReference)) {
                kind = "EVENING";
                targetLocal = buildLocalDateTime(
                    localReference,
                    variables.activeRouteEveningHour,
                    variables.activeRouteEveningMinute,
                    variables.activeRouteEveningSecond
                );
            } else {
                targetLocal = buildLocalDateTime(
                    dateAdd("d", 1, localReference),
                    localDayStartRule.local_day_start_hour,
                    localDayStartRule.local_day_start_minute,
                    localDayStartRule.local_day_start_second
                );
            }
            return {kind=kind, at=convertLocalToUtc(targetLocal, arguments.timeZoneId)};
        </cfscript>
    </cffunction>

    <cffunction name="selectEarlierPlannedReturnCheckpoint" access="private" returntype="struct" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfargument name="anchorUtc" required="true">
        <cfargument name="normalCheckpoint" type="struct" required="true">
        <cfscript>
            var modeVal = normalizeMonitoringMode(structKeyExists(arguments.monitoringRow, "monitoring_mode") ? arguments.monitoringRow.monitoring_mode : "");
            var plannedReturnUtc = structKeyExists(arguments.monitoringRow, "return_time") ? arguments.monitoringRow.return_time : "";
            var monitorState = structKeyExists(arguments.monitoringRow, "monitor_state") ? uCase(trim(toString(arguments.monitoringRow.monitor_state))) : "";

            if (modeVal NEQ "active_route") {
                return arguments.normalCheckpoint;
            }
            if (structKeyExists(arguments.monitoringRow, "is_monitoring_enabled") AND !booleanValue(arguments.monitoringRow.is_monitoring_enabled)) {
                return arguments.normalCheckpoint;
            }
            if (monitorState EQ "CLOSED") {
                return arguments.normalCheckpoint;
            }
            if (structKeyExists(arguments.monitoringRow, "secure_for_night") AND booleanValue(arguments.monitoringRow.secure_for_night)) {
                return arguments.normalCheckpoint;
            }
            if (!isDate(plannedReturnUtc) OR !isDate(arguments.anchorUtc) OR !isDate(arguments.normalCheckpoint.at)) {
                return arguments.normalCheckpoint;
            }
            if (dateCompare(plannedReturnUtc, arguments.anchorUtc, "s") LTE 0) {
                return arguments.normalCheckpoint;
            }
            var comparison = dateCompare(plannedReturnUtc, arguments.normalCheckpoint.at, "s");
            if (comparison LT 0 OR (comparison EQ 0 AND arguments.normalCheckpoint.kind EQ "EVENING")) {
                return {kind="PLANNED_RETURN", at=plannedReturnUtc};
            }
            return arguments.normalCheckpoint;
        </cfscript>
    </cffunction>

    <cffunction name="refreshActiveRouteCheckpointFromLegStart" access="public" returntype="struct" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfargument name="routeInstanceId" type="numeric" required="false" default="0">
        <cfargument name="legOrder" type="numeric" required="false" default="0">
        <cfscript>
            var result = { SUCCESS = false, UPDATED = false };
            var monitoringRow = {};
            var qLegStart = queryNew("");
            var checkpoint = {};
            var expectedCheckinAt = "";
            var graceExpiresAt = "";

            if (arguments.floatPlanId LTE 0) {
                result.ERROR = "INVALID_ID";
                result.MESSAGE = "Float plan id is required.";
                return result;
            }

            monitoringRow = getMonitoringRowByFloatPlanId(arguments.floatPlanId);
            if (!monitoringRow.SUCCESS) {
                result.SUCCESS = true;
                result.UPDATED = false;
                result.MESSAGE = "No monitoring row exists for this float plan.";
                return result;
            }
            if (!booleanValue(monitoringRow.is_monitoring_enabled) OR uCase(trim(toString(monitoringRow.monitor_state))) EQ "CLOSED") {
                result.SUCCESS = true;
                result.UPDATED = false;
                result.MESSAGE = "Monitoring is not active for this float plan.";
                return result;
            }
            if (normalizeMonitoringMode(monitoringRow.monitoring_mode) NEQ "active_route") {
                result.SUCCESS = true;
                result.UPDATED = false;
                result.MESSAGE = "Monitoring mode is not active_route.";
                return result;
            }

            qLegStart = queryExecute(
                "SELECT rilp.leg_order, rilp.leg_started_at
                 FROM route_instance_leg_progress rilp
                 INNER JOIN floatplans fp
                    ON fp.route_instance_id = rilp.route_instance_id
                   AND fp.userId = rilp.user_id
                 WHERE fp.floatplanId = :floatPlanId
                   AND fp.userId = :userId
                   AND rilp.leg_started_at IS NOT NULL
                   AND (:routeInstanceId <= 0 OR rilp.route_instance_id = :routeInstanceId)
                   AND (:legOrder <= 0 OR rilp.leg_order = :legOrder)
                 ORDER BY rilp.leg_order DESC, rilp.id DESC
                 LIMIT 1",
                {
                    floatPlanId = { value = arguments.floatPlanId, cfsqltype = "cf_sql_integer" },
                    userId = { value = monitoringRow.user_id, cfsqltype = "cf_sql_integer" },
                    routeInstanceId = { value = val(arguments.routeInstanceId), cfsqltype = "cf_sql_integer" },
                    legOrder = { value = val(arguments.legOrder), cfsqltype = "cf_sql_integer" }
                },
                { datasource = variables.datasource }
            );

            if (qLegStart.recordCount EQ 0 OR isNull(qLegStart.leg_started_at[1]) OR !isDate(qLegStart.leg_started_at[1])) {
                result.ERROR = "LEG_START_NOT_FOUND";
                result.MESSAGE = "No actual started leg timestamp was available for monitoring refresh.";
                return result;
            }

            transaction {
                monitoringRow = lockMonitoringRowByFloatPlanId(arguments.floatPlanId);
                if (!monitoringRow.SUCCESS) {
                    result.SUCCESS = true;
                    result.UPDATED = false;
                    result.MESSAGE = "No monitoring row exists for this float plan.";
                    return result;
                }
                if (!booleanValue(monitoringRow.is_monitoring_enabled) OR uCase(trim(toString(monitoringRow.monitor_state))) EQ "CLOSED") {
                    result.SUCCESS = true;
                    result.UPDATED = false;
                    result.MESSAGE = "Monitoring is not active for this float plan.";
                    return result;
                }
                if (normalizeMonitoringMode(monitoringRow.monitoring_mode) NEQ "active_route") {
                    result.SUCCESS = true;
                    result.UPDATED = false;
                    result.MESSAGE = "Monitoring mode is not active_route.";
                    return result;
                }

                checkpoint = computeNextExpectedCheckin(monitoringRow, "", {
                    baseAt = qLegStart.leg_started_at[1],
                    considerPlannedReturn = true
                });
                expectedCheckinAt = checkpoint.at;
                if (!isDate(expectedCheckinAt) AND checkpoint.kind NEQ "NO_EVENING") {
                    result.ERROR = "EXPECTED_CHECKIN_UNAVAILABLE";
                    result.MESSAGE = "Unable to compute the updated active-route checkpoint.";
                    return result;
                }
                graceExpiresAt = computeGraceExpiresAt(expectedCheckinAt, monitoringRow.grace_window_minutes);

                if (checkpoint.kind EQ "NO_EVENING") {
                    replaceRoutineCheckpoint(monitoringRow, checkpoint, qLegStart.leg_started_at[1]);
                } else {
                    queryExecute(
                        "UPDATE floatplan_monitoring
                         SET expected_checkin_at = :expectedCheckinAt,
                             checkpoint_kind = :checkpointKind,
                             grace_expires_at = :graceExpiresAt,
                             secure_for_night = 0,
                             secure_for_night_until = NULL,
                             next_monitor_eval_at = :nextMonitorEvalAt
                         WHERE id = :monitoringId",
                        {
                            checkpointKind = checkpoint.kind,
                            expectedCheckinAt = checkpointTimeParam(expectedCheckinAt),
                            graceExpiresAt = checkpointTimeParam(graceExpiresAt),
                            nextMonitorEvalAt = checkpointTimeParam(expectedCheckinAt),
                            monitoringId = { value = monitoringRow.id, cfsqltype = "cf_sql_integer" }
                        },
                        { datasource = variables.datasource }
                    );
                }
            }

            result.SUCCESS = true;
            result.UPDATED = true;
            result.FLOAT_PLAN_ID = monitoringRow.float_plan_id;
            result.MONITORING_ID = monitoringRow.id;
            result.LEG_ORDER = val(qLegStart.leg_order[1]);
            result.ANCHOR_LEG_STARTED_AT = qLegStart.leg_started_at[1];
            result.EXPECTED_CHECKIN_AT = expectedCheckinAt;
            result.GRACE_EXPIRES_AT = graceExpiresAt;
            result.NEXT_MONITOR_EVAL_AT = expectedCheckinAt;
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="refreshActiveRouteCheckpointFromLegCompletion" access="public" returntype="struct" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfargument name="routeInstanceId" type="numeric" required="false" default="0">
        <cfargument name="legOrder" type="numeric" required="false" default="0">
        <cfscript>
            var result = { SUCCESS = false, UPDATED = false };
            var monitoringRow = {};
            var qLegCompletion = queryNew("");
            var qPendingLegs = queryNew("");
            var completedAt = "";
            var monitorStateVal = "";
            var transitionResult = {};

            if (arguments.floatPlanId LTE 0) {
                result.ERROR = "INVALID_ID";
                result.MESSAGE = "Float plan id is required.";
                return result;
            }

            monitoringRow = getMonitoringRowByFloatPlanId(arguments.floatPlanId);
            if (!monitoringRow.SUCCESS) {
                result.SUCCESS = true;
                result.UPDATED = false;
                result.MESSAGE = "No monitoring row exists for this float plan.";
                return result;
            }
            if (!booleanValue(monitoringRow.is_monitoring_enabled) OR uCase(trim(toString(monitoringRow.monitor_state))) EQ "CLOSED") {
                result.SUCCESS = true;
                result.UPDATED = false;
                result.MESSAGE = "Monitoring is not active for this float plan.";
                return result;
            }
            if (normalizeMonitoringMode(monitoringRow.monitoring_mode) NEQ "active_route") {
                result.SUCCESS = true;
                result.UPDATED = false;
                result.MESSAGE = "Monitoring mode is not active_route.";
                return result;
            }

            qLegCompletion = queryExecute(
                "SELECT rilp.route_instance_id, rilp.leg_order, rilp.completed_at
                 FROM route_instance_leg_progress rilp
                 INNER JOIN floatplans fp
                    ON fp.route_instance_id = rilp.route_instance_id
                   AND fp.userId = rilp.user_id
                 WHERE fp.floatplanId = :floatPlanId
                   AND fp.userId = :userId
                   AND rilp.completed_at IS NOT NULL
                   AND (:routeInstanceId <= 0 OR rilp.route_instance_id = :routeInstanceId)
                   AND (:legOrder <= 0 OR rilp.leg_order = :legOrder)
                 ORDER BY rilp.leg_order DESC, rilp.id DESC
                 LIMIT 1",
                {
                    floatPlanId = { value = arguments.floatPlanId, cfsqltype = "cf_sql_integer" },
                    userId = { value = monitoringRow.user_id, cfsqltype = "cf_sql_integer" },
                    routeInstanceId = { value = val(arguments.routeInstanceId), cfsqltype = "cf_sql_integer" },
                    legOrder = { value = val(arguments.legOrder), cfsqltype = "cf_sql_integer" }
                },
                { datasource = variables.datasource }
            );

            if (qLegCompletion.recordCount EQ 0 OR isNull(qLegCompletion.completed_at[1]) OR !isDate(qLegCompletion.completed_at[1])) {
                result.ERROR = "LEG_COMPLETION_NOT_FOUND";
                result.MESSAGE = "No actual completed leg timestamp was available for monitoring refresh.";
                return result;
            }

            completedAt = qLegCompletion.completed_at[1];
            qPendingLegs = queryExecute(
                "SELECT COUNT(*) AS pending_count
                 FROM route_instance_legs ril
                 INNER JOIN floatplans fp
                    ON fp.route_instance_id = ril.route_instance_id
                 LEFT JOIN route_instance_leg_progress rilp
                    ON rilp.route_instance_id = ril.route_instance_id
                   AND rilp.user_id = fp.userId
                   AND rilp.leg_order = ril.leg_order
                 WHERE fp.floatplanId = :floatPlanId
                   AND fp.userId = :userId
                   AND ril.route_instance_id = :routeInstanceId
                   AND ril.leg_order > :legOrder
                   AND (rilp.status IS NULL OR UPPER(TRIM(rilp.status)) <> 'COMPLETED')",
                {
                    floatPlanId = { value = arguments.floatPlanId, cfsqltype = "cf_sql_integer" },
                    userId = { value = monitoringRow.user_id, cfsqltype = "cf_sql_integer" },
                    routeInstanceId = { value = val(qLegCompletion.route_instance_id[1]), cfsqltype = "cf_sql_integer" },
                    legOrder = { value = val(qLegCompletion.leg_order[1]), cfsqltype = "cf_sql_integer" }
                },
                { datasource = variables.datasource }
            );

            transaction {
                monitoringRow = lockMonitoringRowByFloatPlanId(arguments.floatPlanId);
                if (!monitoringRow.SUCCESS) {
                    result.SUCCESS = true;
                    result.UPDATED = false;
                    result.MESSAGE = "No monitoring row exists for this float plan.";
                    return result;
                }
                if (!booleanValue(monitoringRow.is_monitoring_enabled) OR uCase(trim(toString(monitoringRow.monitor_state))) EQ "CLOSED") {
                    result.SUCCESS = true;
                    result.UPDATED = false;
                    result.MESSAGE = "Monitoring is not active for this float plan.";
                    return result;
                }
                if (normalizeMonitoringMode(monitoringRow.monitoring_mode) NEQ "active_route") {
                    result.SUCCESS = true;
                    result.UPDATED = false;
                    result.MESSAGE = "Monitoring mode is not active_route.";
                    return result;
                }

                monitorStateVal = uCase(trim(toString(monitoringRow.monitor_state)));
                if (monitorStateVal NEQ "ACTIVE") {
                    transitionResult = transitionMonitorState(monitoringRow.id, monitorStateVal, "ACTIVE", {
                        actorType = "captain",
                        eventAt = completedAt,
                        checkinStatus = "",
                        completed_leg_order = val(qLegCompletion.leg_order[1])
                    });
                    if (
                        !structKeyExists(transitionResult, "SUCCESS")
                        OR transitionResult.SUCCESS NEQ true
                        OR !structKeyExists(transitionResult, "UPDATED")
                        OR transitionResult.UPDATED NEQ true
                    ) {
                        throw(message = "Monitoring state changed before leg-completion refresh could be recorded.");
                    }
                }

                queryExecute(
                    "UPDATE floatplan_monitoring
                     SET monitor_state = 'ACTIVE',
                         expected_checkin_at = NULL,
                         checkpoint_kind = NULL,
                         grace_expires_at = NULL,
                         secure_for_night = 0,
                         secure_for_night_until = NULL,
                         next_monitor_eval_at = NULL,
                         missed_at = NULL,
                         escalated_at = NULL,
                         last_captain_alert_at = NULL,
                         last_contact_alert_at = NULL,
                         last_monitor_eval_at = :lastMonitorEvalAt
                     WHERE id = :monitoringId",
                    {
                        lastMonitorEvalAt = { value = completedAt, cfsqltype = "cf_sql_timestamp" },
                        monitoringId = { value = monitoringRow.id, cfsqltype = "cf_sql_integer" }
                    },
                    { datasource = variables.datasource }
                );
            }

            result.SUCCESS = true;
            result.UPDATED = true;
            result.FLOAT_PLAN_ID = monitoringRow.float_plan_id;
            result.MONITORING_ID = monitoringRow.id;
            result.LEG_ORDER = val(qLegCompletion.leg_order[1]);
            result.ANCHOR_COMPLETED_AT = completedAt;
            result.AWAITING_NEXT_LEG = (qPendingLegs.recordCount EQ 1 AND val(qPendingLegs.pending_count[1]) GT 0);
            result.PENDING_LEG_COUNT = qPendingLegs.recordCount EQ 1 ? val(qPendingLegs.pending_count[1]) : 0;
            result.MONITOR_STATE = "ACTIVE";
            result.EXPECTED_CHECKIN_AT = "";
            result.GRACE_EXPIRES_AT = "";
            result.NEXT_MONITOR_EVAL_AT = "";
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="refreshSecureForNightCheckpoint" access="public" returntype="struct" output="false">
        <cfargument name="floatPlanId" type="numeric" required="true">
        <cfargument name="options" type="struct" required="false" default="#structNew()#">
        <cfscript>
            if (arguments.floatPlanId LTE 0) return {SUCCESS=false,UPDATED=false,ERROR="INVALID_ID",MESSAGE="Float plan id is required."};
            // A Daily Start preference change may observe the checkpoint. Only a captain's check-in may replace it.
            var row = getMonitoringRowByFloatPlanId(arguments.floatPlanId);
            var result = {SUCCESS=true,UPDATED=false};
            if (row.SUCCESS AND row.secure_for_night) {
                result.FLOAT_PLAN_ID = row.float_plan_id;
                result.EXPECTED_CHECKIN_AT = row.expected_checkin_utc_raw;
                result.SECURE_FOR_NIGHT_UNTIL = row.secure_until_raw;
            }
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="resolveMonitoringRowLocalDayStartRule" access="private" returntype="struct" output="false">
        <cfargument name="monitoringRow" type="struct" required="false" default="#structNew()#">
        <cfscript>
            var dailyStartLocalTime = "";
            if (structKeyExists(arguments.monitoringRow, "daily_start_local_time")) {
                dailyStartLocalTime = trim(toString(arguments.monitoringRow.daily_start_local_time));
            }
            if (len(dailyStartLocalTime) AND structKeyExists(variables, "overnightTimingService")) {
                return variables.overnightTimingService.getLocalDayStartRule(dailyStartLocalTime);
            }
            return variables.localDayStartRule;
        </cfscript>
    </cffunction>

    <cffunction name="convertUtcToLocal" access="private" returntype="any" output="false">
        <cfargument name="utcDateTime" required="true">
        <cfargument name="timeZoneId" type="string" required="true">
        <cfscript>
            var normalizedTz = normalizeMonitorTimeZoneId(arguments.timeZoneId);
            var localStamp = "";
            if (!isDate(arguments.utcDateTime) OR !len(normalizedTz)) {
                return "";
            }

            localStamp = formatUtcWallTimeForMonitorZone(arguments.utcDateTime, normalizedTz);
            if (!len(localStamp)) {
                return "";
            }

            return parseMonitorDateTime(localStamp);
        </cfscript>
    </cffunction>

    <cffunction name="convertLocalToUtc" access="private" returntype="any" output="false">
        <cfargument name="localDateTime" required="true">
        <cfargument name="timeZoneId" type="string" required="true">
        <cfscript>
            var normalizedTz = normalizeMonitorTimeZoneId(arguments.timeZoneId);
            var targetLocalStamp = normalizeMonitorTimestamp(arguments.localDateTime);
            var targetLocal = "";
            var matches = [];
            var matchKeys = {};
            var offsetMinutes = 0;
            var candidateUtc = "";
            var candidateKey = "";
            var candidateLocalStamp = "";

            if (!len(targetLocalStamp) OR !len(normalizedTz)) {
                return "";
            }

            targetLocal = parseMonitorDateTime(targetLocalStamp);
            if (!isDate(targetLocal)) {
                return "";
            }

            if (normalizedTz EQ "UTC") {
                return targetLocal;
            }

            for (offsetMinutes = -840; offsetMinutes <= 840; offsetMinutes += 15) {
                candidateUtc = dateAdd("n", -offsetMinutes, targetLocal);
                candidateKey = normalizeMonitorTimestamp(candidateUtc);
                candidateLocalStamp = formatUtcWallTimeForMonitorZone(candidateUtc, normalizedTz);
                if (len(candidateLocalStamp) AND candidateLocalStamp EQ targetLocalStamp AND !structKeyExists(matchKeys, candidateKey)) {
                    matchKeys[candidateKey] = true;
                    arrayAppend(matches, candidateUtc);
                }
            }

            if (arrayLen(matches) NEQ 1) {
                return "";
            }

            return matches[1];
        </cfscript>
    </cffunction>

    <cffunction name="resolveScheduleOffsetMinutesForUtcReference" access="private" returntype="struct" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfargument name="referenceUtcSql" type="string" required="true">
        <cfscript>
            var result = { success = false, minutes = 0, source = "" };
            var rawUtc = normalizeUtcSqlTimestamp(arguments.referenceUtcSql);
            var departureLocal = getMonitoringRowRawTimestamp(arguments.monitoringRow, "departure_time_local_raw");
            var returnLocal = getMonitoringRowRawTimestamp(arguments.monitoringRow, "return_time_local_raw");
            var departureOffset = getMonitoringRowOffsetMinutes(arguments.monitoringRow, "departure_utc_offset_minutes");
            var returnOffset = getMonitoringRowOffsetMinutes(arguments.monitoringRow, "return_utc_offset_minutes");
            var departureCandidateLocal = "";
            var returnCandidateLocal = "";
            var matchCount = 0;

            if (!len(rawUtc)) {
                return result;
            }
            if (departureOffset.success AND returnOffset.success AND departureOffset.minutes EQ returnOffset.minutes) {
                result.success = true;
                result.minutes = departureOffset.minutes;
                result.source = "shared_schedule_offset";
                return result;
            }

            if (departureOffset.success AND len(departureLocal)) {
                departureCandidateLocal = shiftSqlTimestampByMinutes(rawUtc, -departureOffset.minutes);
                if (isUtcSqlTimestamp(departureCandidateLocal) AND left(departureCandidateLocal, 10) EQ left(departureLocal, 10)) {
                    result.success = true;
                    result.minutes = departureOffset.minutes;
                    result.source = "departure_schedule_offset";
                    matchCount++;
                }
            }
            if (returnOffset.success AND len(returnLocal)) {
                returnCandidateLocal = shiftSqlTimestampByMinutes(rawUtc, -returnOffset.minutes);
                if (isUtcSqlTimestamp(returnCandidateLocal) AND left(returnCandidateLocal, 10) EQ left(returnLocal, 10)) {
                    result.success = true;
                    result.minutes = returnOffset.minutes;
                    result.source = "return_schedule_offset";
                    matchCount++;
                }
            }

            if (matchCount EQ 1) {
                return result;
            }
            return { success = false, minutes = 0, source = "" };
        </cfscript>
    </cffunction>

    <cffunction name="resolveScheduleOffsetMinutesForLocalTarget" access="private" returntype="struct" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfargument name="targetLocalSql" type="string" required="true">
        <cfscript>
            var result = { success = false, minutes = 0, source = "" };
            var targetLocal = normalizeUtcSqlTimestamp(arguments.targetLocalSql);
            var targetLocalDate = "";
            var departureLocal = getMonitoringRowRawTimestamp(arguments.monitoringRow, "departure_time_local_raw");
            var returnLocal = getMonitoringRowRawTimestamp(arguments.monitoringRow, "return_time_local_raw");
            var departureOffset = getMonitoringRowOffsetMinutes(arguments.monitoringRow, "departure_utc_offset_minutes");
            var returnOffset = getMonitoringRowOffsetMinutes(arguments.monitoringRow, "return_utc_offset_minutes");

            if (!len(targetLocal)) {
                return result;
            }
            targetLocalDate = left(targetLocal, 10);

            if (departureOffset.success AND len(departureLocal) AND left(departureLocal, 10) EQ targetLocalDate) {
                result.success = true;
                result.minutes = departureOffset.minutes;
                result.source = "departure_schedule_offset";
                return result;
            }
            if (returnOffset.success AND len(returnLocal) AND left(returnLocal, 10) EQ targetLocalDate) {
                result.success = true;
                result.minutes = returnOffset.minutes;
                result.source = "return_schedule_offset";
                return result;
            }
            if (departureOffset.success AND returnOffset.success AND departureOffset.minutes EQ returnOffset.minutes) {
                result.success = true;
                result.minutes = departureOffset.minutes;
                result.source = "shared_schedule_offset";
                return result;
            }
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="getMonitoringRowRawTimestamp" access="private" returntype="string" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfargument name="keyName" type="string" required="true">
        <cfscript>
            if (!structKeyExists(arguments.monitoringRow, arguments.keyName)) {
                return "";
            }
            return normalizeUtcSqlTimestamp(arguments.monitoringRow[arguments.keyName]);
        </cfscript>
    </cffunction>

    <cffunction name="getMonitoringRowOffsetMinutes" access="private" returntype="struct" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfargument name="keyName" type="string" required="true">
        <cfscript>
            var result = { success = false, minutes = 0 };
            var raw = "";
            if (!structKeyExists(arguments.monitoringRow, arguments.keyName)) {
                return result;
            }
            raw = trim(toString(arguments.monitoringRow[arguments.keyName]));
            if (!len(raw) OR !isNumeric(raw)) {
                return result;
            }
            result.success = true;
            result.minutes = int(val(raw));
            return result;
        </cfscript>
    </cffunction>

    <cffunction name="buildLocalSqlDateTime" access="private" returntype="string" output="false">
        <cfargument name="localReferenceSql" type="string" required="true">
        <cfargument name="localDayStartRule" type="struct" required="true">
        <cfscript>
            var localReference = normalizeUtcSqlTimestamp(arguments.localReferenceSql);
            if (!len(localReference)) {
                return "";
            }
            return left(localReference, 10) & " "
                & twoDigitClockPart(arguments.localDayStartRule.local_day_start_hour) & ":"
                & twoDigitClockPart(arguments.localDayStartRule.local_day_start_minute) & ":"
                & twoDigitClockPart(arguments.localDayStartRule.local_day_start_second);
        </cfscript>
    </cffunction>

    <cffunction name="twoDigitClockPart" access="private" returntype="string" output="false">
        <cfargument name="value" type="numeric" required="true">
        <cfscript>
            return right("0" & int(val(arguments.value)), 2);
        </cfscript>
    </cffunction>

    <cffunction name="shiftSqlTimestampByDays" access="private" returntype="string" output="false">
        <cfargument name="sqlValue" required="true">
        <cfargument name="days" type="numeric" required="true">
        <cfscript>
            return shiftSqlTimestampByMinutes(arguments.sqlValue, int(val(arguments.days)) * 1440);
        </cfscript>
    </cffunction>

    <cffunction name="shiftSqlTimestampByMinutes" access="private" returntype="string" output="false">
        <cfargument name="sqlValue" required="true">
        <cfargument name="minutes" type="numeric" required="true">
        <cfscript>
            var raw = normalizeUtcSqlTimestamp(arguments.sqlValue);
            var minutesVal = int(val(arguments.minutes));
            var qShifted = queryNew("");
            if (!len(raw)) {
                return "";
            }
            qShifted = queryExecute(
                "SELECT DATE_FORMAT(DATE_ADD(CAST(:raw AS DATETIME), INTERVAL #minutesVal# MINUTE), '%Y-%m-%d %H:%i:%s') AS shifted_at",
                {
                    raw = { value = raw, cfsqltype = "cf_sql_varchar" }
                },
                { datasource = variables.datasource }
            );
            if (qShifted.recordCount EQ 0 OR isNull(qShifted.shifted_at[1])) {
                return "";
            }
            return trim(toString(qShifted.shifted_at[1]));
        </cfscript>
    </cffunction>

    <cffunction name="addMinutesToUtcSql" access="private" returntype="string" output="false">
        <cfargument name="utcSqlValue" required="true">
        <cfargument name="minutes" type="numeric" required="true">
        <cfscript>
            return shiftSqlTimestampByMinutes(arguments.utcSqlValue, arguments.minutes);
        </cfscript>
    </cffunction>

    <cffunction name="normalizeUtcSqlTimestamp" access="private" returntype="string" output="false">
        <cfargument name="value" required="true">
        <cfscript>
            var raw = trim(toString(arguments.value));
            if (!len(raw)) {
                return "";
            }
            raw = replace(raw, "T", " ", "one");
            raw = reReplace(raw, "Z$", "", "one");
            raw = reReplace(raw, "\.[0-9]+$", "", "one");
            raw = reReplace(raw, "([+-]\d{2}:?\d{2})$", "", "one");
            if (reFind("^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$", raw)) {
                raw &= ":00";
            }
            if (!reFind("^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$", raw)) {
                return "";
            }
            return left(raw, 19);
        </cfscript>
    </cffunction>

    <cffunction name="isUtcSqlTimestamp" access="private" returntype="boolean" output="false">
        <cfargument name="value" required="true">
        <cfscript>
            return len(normalizeUtcSqlTimestamp(arguments.value)) EQ 19;
        </cfscript>
    </cffunction>

    <cffunction name="normalizeMonitorTimeZoneId" access="private" returntype="string" output="false">
        <cfargument name="timeZoneId" type="string" required="true">
        <cfscript>
            var tz = trim(arguments.timeZoneId);
            if (!len(tz)) {
                return "";
            }
            if (listFindNoCase("UTC,Etc/UTC,GMT,+00:00", tz)) {
                return "UTC";
            }
            if (compareNoCase(tz, "US/Eastern") EQ 0) {
                return "America/New_York";
            }
            if (compareNoCase(tz, "US/Central") EQ 0) {
                return "America/Chicago";
            }
            if (compareNoCase(tz, "US/Mountain") EQ 0) {
                return "America/Denver";
            }
            if (compareNoCase(tz, "US/Pacific") EQ 0) {
                return "America/Los_Angeles";
            }
            if (compareNoCase(tz, "US/Alaska") EQ 0) {
                return "America/Anchorage";
            }
            if (compareNoCase(tz, "US/Hawaii") EQ 0) {
                return "Pacific/Honolulu";
            }
            return tz;
        </cfscript>
    </cffunction>

    <cffunction name="normalizeMonitorTimestamp" access="private" returntype="string" output="false">
        <cfargument name="value" required="true">
        <cfscript>
            var normalized = trim(toString(arguments.value));
            if (isDate(arguments.value)) {
                return dateFormat(arguments.value, "yyyy-mm-dd") & " " & timeFormat(arguments.value, "HH:mm:ss");
            }
            if (!len(normalized)) {
                return "";
            }
            normalized = replace(normalized, "T", " ", "all");
            normalized = reReplace(normalized, "Z$", "", "one");
            normalized = reReplace(normalized, "([+-]\d{2}:?\d{2})$", "", "one");
            normalized = reReplace(normalized, "\.\d+$", "", "one");
            if (reFind("^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$", normalized)) {
                normalized &= ":00";
            }
            if (!isDate(normalized)) {
                return "";
            }
            return dateFormat(parseDateTime(normalized), "yyyy-mm-dd") & " " & timeFormat(parseDateTime(normalized), "HH:mm:ss");
        </cfscript>
    </cffunction>

    <cffunction name="parseMonitorDateTime" access="private" returntype="any" output="false">
        <cfargument name="value" required="true">
        <cfscript>
            var normalized = normalizeMonitorTimestamp(arguments.value);
            if (!len(normalized)) {
                return "";
            }
            try {
                return parseDateTime(normalized);
            } catch (any parseError) {
                return "";
            }
        </cfscript>
    </cffunction>

    <cffunction name="formatUtcWallTimeForMonitorZone" access="private" returntype="string" output="false">
        <cfargument name="utcDateTime" required="true">
        <cfargument name="timeZoneId" type="string" required="true">
        <cfscript>
            var normalizedTz = normalizeMonitorTimeZoneId(arguments.timeZoneId);
            var utcWallTime = parseMonitorDateTime(arguments.utcDateTime);
            var formattingInstant = "";
            if (!isDate(utcWallTime) OR !len(normalizedTz)) {
                return "";
            }
            if (normalizedTz EQ "UTC") {
                return normalizeMonitorTimestamp(utcWallTime);
            }
            try {
                formattingInstant = dateConvert("utc2local", utcWallTime);
                return dateTimeFormat(formattingInstant, "yyyy-mm-dd HH:nn:ss", normalizedTz);
            } catch (any formatError) {
                return "";
            }
        </cfscript>
    </cffunction>

    <cffunction name="getActiveRouteTimeZoneId" access="private" returntype="string" output="false">
        <cfargument name="monitoringRow" type="struct" required="true">
        <cfscript>
            if (structKeyExists(arguments.monitoringRow, "departure_timezone") AND len(trim(toString(arguments.monitoringRow.departure_timezone)))) {
                return trim(toString(arguments.monitoringRow.departure_timezone));
            }
            return "";
        </cfscript>
    </cffunction>

    <cffunction name="normalizeMonitoringMode" access="private" returntype="string" output="false">
        <cfargument name="value" required="true">
        <cfscript>
            var normalized = lCase(trim(toString(arguments.value)));
            if (listFindNoCase(variables.allowedMonitoringModes, normalized)) {
                return normalized;
            }
            return "";
        </cfscript>
    </cffunction>

    <cffunction name="getMemberAccessGateService" access="private" returntype="any" output="false">
        <cfscript>
            try {
                return createObject("component", "fpw.api.v1.MemberAccessGateService").init(variables.datasource);
            } catch (any e1) {
                return createObject("component", "api.v1.MemberAccessGateService").init(variables.datasource);
            }
        </cfscript>
    </cffunction>

    <cffunction name="normalizeCheckinStatus" access="private" returntype="string" output="false">
        <cfargument name="value" required="true">
        <cfscript>
            var normalized = uCase(trim(toString(arguments.value)));
            if (listFindNoCase(variables.allowedCheckinStatuses, normalized)) {
                return normalized;
            }
            return "";
        </cfscript>
    </cffunction>

    <cffunction name="isBeforeEveningCheckpoint" access="private" returntype="boolean" output="false">
        <cfargument name="localReference" required="true">
        <cfscript>
            var eveningCheckpoint = "";
            if (!isDate(arguments.localReference)) {
                return false;
            }
            eveningCheckpoint = buildLocalDateTime(arguments.localReference, variables.activeRouteEveningHour, variables.activeRouteEveningMinute, variables.activeRouteEveningSecond);
            return dateCompare(arguments.localReference, eveningCheckpoint, "s") LT 0;
        </cfscript>
    </cffunction>

    <cffunction name="buildLocalDateTime" access="private" returntype="any" output="false">
        <cfargument name="baseDate" required="true">
        <cfargument name="hourVal" type="numeric" required="true">
        <cfargument name="minuteVal" type="numeric" required="true">
        <cfargument name="secondVal" type="numeric" required="true">
        <cfscript>
            if (!isDate(arguments.baseDate)) {
                return "";
            }
            return createDateTime(
                year(arguments.baseDate),
                month(arguments.baseDate),
                day(arguments.baseDate),
                arguments.hourVal,
                arguments.minuteVal,
                arguments.secondVal
            );
        </cfscript>
    </cffunction>

    <cffunction name="booleanValue" access="private" returntype="boolean" output="false">
        <cfargument name="value" required="true">
        <cfscript>
            var stringValue = "";
            if (isBoolean(arguments.value)) {
                return arguments.value;
            }
            if (isNumeric(arguments.value)) {
                return val(arguments.value) NEQ 0;
            }
            stringValue = lCase(trim(toString(arguments.value)));
            return listFindNoCase("true,1,yes,on", stringValue) GT 0;
        </cfscript>
    </cffunction>

    <cffunction name="getCurrentUtcTimestamp" access="private" returntype="any" output="false">
        <cfscript>
            var qNow = queryExecute(
                "SELECT UTC_TIMESTAMP() AS nowUtc",
                {},
                { datasource = variables.datasource }
            );
            if (qNow.recordCount EQ 0 OR isNull(qNow.nowUtc[1])) {
                return now();
            }
            return qNow.nowUtc[1];
        </cfscript>
    </cffunction>

    <cffunction name="getCurrentUtcSqlTimestamp" access="private" returntype="string" output="false">
        <cfscript>
            var qNow = queryExecute(
                "SELECT DATE_FORMAT(UTC_TIMESTAMP(), '%Y-%m-%d %H:%i:%s') AS nowUtcRaw",
                {},
                { datasource = variables.datasource }
            );
            if (qNow.recordCount EQ 0 OR isNull(qNow.nowUtcRaw[1])) {
                return "";
            }
            return trim(toString(qNow.nowUtcRaw[1]));
        </cfscript>
    </cffunction>

</cfcomponent>
