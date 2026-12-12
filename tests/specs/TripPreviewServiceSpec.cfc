component extends="testbox.system.BaseSpec" output=false {
  variables.datasource="fpw";

  function run() {
    describe("Owner trip preview read-only contract",function() {
      it("provides an isolated normal scheduled Active renderer fixture without sending or starting",function() {
        transaction {
          try {
            var f=createFixture(false,true);
            var before=fixtureSnapshot(f);
            var active=new fpw.api.v1.ActiveCruiseViewModelService().init("fpw").getActiveCruiseViewModel(f.ownerId,f.floatPlanId);
            expect(active.success).toBeTrue(active.message);
            expect(active.tripState).toBe("scheduled");
            expect(active.actions.checkIn.enabled).toBeTrue();
            expect(active.actions.pace.updatePace.enabled).toBeTrue();
            expect(active.routeTimeline.authority).toBe("scheduled_projection");
            expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_REQUIRES_DRAFT");
            var stream=q("SELECT privacy_mode,allow_interactions,share_token FROM voyage_streams WHERE id=:s",{s=num(f.streamId)});
            expect(stream.privacy_mode[1]).toBe("invite");
            expect(val(stream.allow_interactions[1])).toBe(0);
            expect(stream.share_token[1]).toBe(f.followToken);
            expect(before.operational.floatplans_tosend.count).toBe(0);
            expect(before.operational.floatplan_alert_history.count).toBe(0);
            expect(before.operational.floatplan_events.count).toBe(0);
            expect(before.generatedFiles).toBeEmpty();
            expect(serializeJSON(fixtureSnapshot(f).operational)).toBe(serializeJSON(before.operational));
          } finally { transaction action="rollback"; }
        }
      });
      it("accepts a free member's clean route Draft with optional details absent",function() {
        withFixture(function(f) {
          var context=preview().getContext(f.ownerId,f.floatPlanId);
          expect(context.eligible).toBeTrue();
          expect(context.reasonCode).toBe("PREVIEW_READY");
          expect(context.routeInstanceId).toBe(f.routeInstanceId);
          expect(q("SELECT COUNT(*) n FROM member_entitlements WHERE user_id=:u",{u=num(f.ownerId)}).n[1]).toBe(0);
          expect(q("SELECT COUNT(*) n FROM premium_send_credits WHERE user_id=:u AND status='AVAILABLE'",{u=num(f.ownerId)}).n[1]).toBe(0);
        });
      });
      it("rejects noncanonical identifiers and another member without returning their route",function() {
        withFixture(function(f) {
          for(var id in ["0","-1","01","1.0","1e2","2147483648","1,2","abc"," 1","1 ","1"&chr(10),"1"&chr(9),"1"&chr(13),{},[]]) {
            expect(preview().getContext(f.ownerId,id).reasonCode).toBe("INVALID_FLOAT_PLAN_ID");
          }
          expect(preview().getContext(0,f.floatPlanId).reasonCode).toBe("AUTH_REQUIRED");
          var foreign=preview().getContext(f.otherId,f.floatPlanId);
          expect(foreign.eligible).toBeFalse();
          expect(foreign.reasonCode).toBe("PREVIEW_NOT_FOUND");
          expect(foreign.routeInstanceId).toBe(0);
          expect(preview().getContext(f.ownerId,2147483647).reasonCode).toBe("PREVIEW_NOT_FOUND");
        });
      });
      it("requires a Draft, an owned vessel, a saved owned route and ordered meaningful endpoints",function() {
        withFixture(function(f) {
          for(var state in ["ACTIVE","CLOSED","CANCELLED"]) {
            q("UPDATE floatplans SET status=:s WHERE floatPlanId=:p",{s=txt(state),p=num(f.floatPlanId)});
            expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_REQUIRES_DRAFT");
          }
          q("UPDATE floatplans SET status='DRAFT',vesselId=NULL WHERE floatPlanId=:p",{p=num(f.floatPlanId)});
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_VESSEL_REQUIRED");
          q("UPDATE floatplans SET vesselId=:v WHERE floatPlanId=:p",{v=num(f.vesselId),p=num(f.floatPlanId)});
          q("UPDATE route_instances SET user_id=:u WHERE id=:r",{u=txt(f.otherId),r=num(f.routeInstanceId)});
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_ROUTE_REQUIRED");
          q("UPDATE route_instances SET user_id=:u WHERE id=:r",{u=txt(f.ownerId),r=num(f.routeInstanceId)});
          q("UPDATE route_instance_legs SET start_name='Unknown Start' WHERE route_instance_id=:r AND leg_order=1",{r=num(f.routeInstanceId)});
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_ENDPOINTS_REQUIRED");
          q("DELETE FROM route_instance_leg_progress WHERE route_instance_id=:r",{r=num(f.routeInstanceId)});
          q("DELETE FROM route_instance_legs WHERE route_instance_id=:r",{r=num(f.routeInstanceId)});
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_LEGS_REQUIRED");
        });
      });
      it("rejects foreign optional resources without requiring absent selections",function() {
        withFixture(function(f) {
          q("UPDATE floatplans SET operatorId=:o WHERE floatPlanId=:p",{o=num(f.otherOperatorId),p=num(f.floatPlanId)});
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_RESOURCE_OWNERSHIP_INVALID");
          q("UPDATE floatplans SET operatorId=NULL WHERE floatPlanId=:p",{p=num(f.floatPlanId)});
          q("INSERT INTO floatplan_contacts(floatPlanId,contactId) VALUES(:p,:c)",{p=num(f.floatPlanId),c=num(f.otherContactId)});
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_RESOURCE_OWNERSHIP_INVALID");
          q("DELETE FROM floatplan_contacts WHERE floatPlanId=:p",{p=num(f.floatPlanId)});
          q("INSERT INTO floatplan_passengers(floatPlanId,passId,hasPdf) VALUES(:p,:s,0)",{p=num(f.floatPlanId),s=num(f.otherPassengerId)});
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_RESOURCE_OWNERSHIP_INVALID");
        });
      });
      it("rejects operational timestamps, delays and route progress",function() {
        withFixture(function(f) {
          for(var field in ["activatedAt","initialSentAt","checkedInAt","closedAt","overdueNotifiedAt","lastMonitoredAt","monitorLockUntil"]) {
            q("UPDATE floatplans SET "&field&"=UTC_TIMESTAMP() WHERE floatPlanId=:p",{p=num(f.floatPlanId)});
            expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_OPERATIONAL_HISTORY");
            q("UPDATE floatplans SET "&field&"=NULL WHERE floatPlanId=:p",{p=num(f.floatPlanId)});
          }
          q("UPDATE floatplans SET manual_delay_minutes_total=5 WHERE floatPlanId=:p",{p=num(f.floatPlanId)});
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_OPERATIONAL_HISTORY");
          q("UPDATE floatplans SET manual_delay_minutes_total=0 WHERE floatPlanId=:p",{p=num(f.floatPlanId)});
          q("UPDATE route_instance_leg_progress SET status='COMPLETED',completed_at=UTC_TIMESTAMP() WHERE route_instance_id=:r AND leg_order=1",{r=num(f.routeInstanceId)});
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_OPERATIONAL_HISTORY");
        });
      });
      it("rejects monitoring, event and prior-plan history",function() {
        withFixture(function(f) {
          q("INSERT INTO floatplan_monitoring(float_plan_id,user_id,is_monitoring_enabled) VALUES(:p,:u,0)",{p=num(f.floatPlanId),u=num(f.ownerId)});
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_OPERATIONAL_HISTORY");
          q("DELETE FROM floatplan_monitoring WHERE float_plan_id=:p",{p=num(f.floatPlanId)});
          q("INSERT INTO floatplan_events(floatplan_id,user_id,route_instance_id,event_type,occurred_at_utc,source) VALUES(:p,:u,:r,'CHECK_IN',UTC_TIMESTAMP(),'manual')",
            {p=num(f.floatPlanId),u=num(f.ownerId),r=num(f.routeInstanceId)});
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_OPERATIONAL_HISTORY");
          q("DELETE FROM floatplan_events WHERE floatplan_id=:p",{p=num(f.floatPlanId)});
          q("UPDATE floatplans SET route_instance_id=:r WHERE floatPlanId=:p",{r=num(f.routeInstanceId),p=num(f.dueFloatPlanId)});
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_OPERATIONAL_HISTORY");
        });
      });
      it("rejects saved stream, captain log, companion, alert and isolated monitor-event history",function() {
        withFixture(function(f) {
          var params={p=num(f.floatPlanId),u=num(f.ownerId),r=num(f.routeInstanceId),token=txt(f.fixture)};
          var entries=[
            {sql="INSERT INTO voyage_streams(floatplan_id,owner_user_id,slug,share_token) VALUES(:p,:u,:token,:token)",table="voyage_streams",column="floatplan_id"},
            {sql="INSERT INTO floatplan_captain_log_entries(floatplan_id,user_id,route_instance_id,note_body) VALUES(:p,:u,:r,'Previous captain note')",table="floatplan_captain_log_entries",column="floatplan_id"},
            {sql="INSERT INTO floatplan_companion_events(mobile_submission_id,floatplan_id,user_id,route_instance_id,event_type,canonical_status) VALUES(:token,:p,:u,:r,'CHECK_IN','Underway')",table="floatplan_companion_events",column="floatplan_id"},
            {sql="INSERT INTO floatplan_alert_history(floatPlanId,alertType,status) VALUES(:p,'OVERDUE','SENT')",table="floatplan_alert_history",column="floatPlanId"}
          ];
          for(var entry in entries) {
            expect(preview().getContext(f.ownerId,f.floatPlanId).eligible).toBeTrue();
            q(entry.sql,params);
            expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_OPERATIONAL_HISTORY");
            q("DELETE FROM "&entry.table&" WHERE "&entry.column&"=:p",params);
          }
          // Isolate event-history admission from the separately checked monitoring record.
          params.monitor=num(q("SELECT id FROM floatplan_monitoring WHERE float_plan_id=:p",{p=num(f.dueFloatPlanId)}).id[1]);
          q("INSERT INTO floatplan_monitor_events(monitoring_id,float_plan_id,user_id,event_type) VALUES(:monitor,:p,:u,'MONITORING_STARTED')",params);
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_OPERATIONAL_HISTORY");
          q("DELETE FROM floatplan_monitor_events WHERE float_plan_id=:p",params);
          expect(preview().getContext(f.ownerId,f.floatPlanId).eligible).toBeTrue();
          q("INSERT INTO premium_send_credits(user_id,source,status,consumed_float_plan_id,idempotency_key,granted_at_utc,consumed_at_utc,created_at_utc,updated_at_utc)
             VALUES(:u,'complimentary_signup','CONSUMED',:p,:token,UTC_TIMESTAMP(6),UTC_TIMESTAMP(6),UTC_TIMESTAMP(6),UTC_TIMESTAMP(6))",params);
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_OPERATIONAL_HISTORY");
          q("INSERT INTO premium_send_receipts(user_id,float_plan_id,credit_id,access_source,access_started_at_utc,access_expires_at_utc,recipient_count,original_response_json,committed_at_utc,created_at_utc)
             SELECT user_id,consumed_float_plan_id,id,'premium_send_credit',consumed_at_utc,DATE_ADD(consumed_at_utc,INTERVAL 21 DAY),1,'{""SUCCESS"":true}',consumed_at_utc,consumed_at_utc
             FROM premium_send_credits WHERE idempotency_key=:token",params);
          expect(preview().getContext(f.ownerId,f.floatPlanId).reasonCode).toBe("PREVIEW_OPERATIONAL_HISTORY");
        });
      });
      it("builds real planned Active and Follow models without mutating any fixture state",function() {
        withFixture(function(f) {
          var before=fixtureSnapshot(f);
          var active=new fpw.api.v1.ActiveCruiseViewModelService().init("fpw").getPreviewViewModel(f.ownerId,f.floatPlanId);
          expect(active.success).toBeTrue();
          expect(active.mode).toBe("preview");
          expect(active.floatPlan.id).toBe(f.floatPlanId);
          expect(active.routeTimeline.authority).toBe("planned_preview");
          expect(arrayLen(active.routeTimeline.legs)).toBe(2);
          expect(active.monitoring.isEnabled).toBeFalse();
          expect(active.floatPlan.scheduledDepartureAtUtc).toBe("");
          expect(active.currentLeg.etaUtc).toBe("");
          expect(active.routeTimeline.summary.finalArrivalUtc).toBe("");
          expect(active.pace.effectiveSpeedKn).toBe(0);
          for(var leg in active.routeTimeline.legs) {
            expect(leg.departureUtc).toBe("");
            expect(leg.arrivalUtc).toBe("");
            expect(leg.etaUtc).toBe("");
            expect(leg.estimatedDurationLabel).toBe("");
            expect(leg.remainingDurationLabel).toBe("");
          }
          expect(active.weather.lookup.available).toBeFalse();
          expect(active.weather.lookup.endpoint).toBe("");
          expect(active.weather.apply.available).toBeFalse();
          assertNoEnabledActions(active.actions);
          var follow=new fpw.api.v1.voyage().getOwnerPreviewViewModel(preview().getContext(f.ownerId,f.floatPlanId),active);
          expect(follow.SUCCESS).toBeTrue();
          expect(follow.view_mode).toBe("owner_preview");
          var text=lcase(serializeJSON(follow));
          for(var key in ['"share_token"','"access_token"','"slug"','"followers"','"owner_user_id"'])
            expect(find(key,text)).toBe(0);
          expect(serializeJSON(fixtureSnapshot(f))).toBe(serializeJSON(before));
          expect(q("SELECT status FROM floatplans WHERE floatPlanId=:p",{p=num(f.dueFloatPlanId)}).status[1]).toBe("ACTIVE");
        });
      });
      it("uses saved departure and speed for planned timing while keeping operational state off",function() {
        withFixture(function(f) {
          q("UPDATE floatplans SET departureTimeUTC='2026-10-07 12:00:00',operatorId=:o WHERE floatPlanId=:p",{o=num(f.ownerOperatorId),p=num(f.floatPlanId)});
          q("INSERT INTO floatplan_contacts(floatPlanId,contactId) VALUES(:p,:c)",{p=num(f.floatPlanId),c=num(f.ownerContactId)});
          q("UPDATE route_instances SET routegen_inputs_json=:j WHERE id=:r",{j=txt(serializeJSON({effective_speed_kn=10,pace="BALANCED"})),r=num(f.routeInstanceId)});
          var before=fixtureSnapshot(f);
          var model=new fpw.api.v1.ActiveCruiseViewModelService().init("fpw").getPreviewViewModel(f.ownerId,f.floatPlanId);
          expect(model.success).toBeTrue();
          expect(model.routeTimeline.authority).toBe("planned_preview");
          expect(find("2026-10-07",model.routeTimeline.legs[1].departureUtc)).toBeGT(0);
          expect(model.routeTimeline.legs[1].estimatedDurationSeconds).toBe(1800);
          expect(model.routeTimeline.legs[2].estimatedDurationSeconds).toBe(2520);
          expect(model.routeTimeline.legs[2].departureUtc).toBe(model.routeTimeline.legs[1].arrivalUtc);
          expect(model.routeTimeline.summary.finalArrivalUtc).toBe(model.routeTimeline.legs[2].arrivalUtc);
          expect(len(model.routeTimeline.summary.finalArrivalUtc)).toBeGT(0);
          expect(arrayLen(model.contacts.items)).toBe(1);
          expect(model.monitoring.isEnabled).toBeFalse();
          expect(model.map.currentPosition.available).toBeFalse();
          expect(model.route.streamId).toBe(0);
          assertNoEnabledActions(model.actions);
          expect(serializeJSON(fixtureSnapshot(f))).toBe(serializeJSON(before));
        });
      });
      it("exposes preview readiness on the canonical saved-route dashboard response",function() {
        withFixture(function(f) {
          var builder=new fpw.api.v1.routeBuilder();
          makePublic(builder,"listUserRoutes","previewRoutesForTest");
          var listed=builder.previewRoutesForTest(f.ownerId);
          expect(listed.SUCCESS).toBeTrue();
          expect(arrayLen(listed.ROUTES)).toBe(1);
          expect(listed.ROUTES[1].SHORT_CODE).toBe(f.routeCode);
          expect(listed.ROUTES[1].HAS_CURRENT_GROUP).toBeTrue();
          expect(listed.ROUTES[1].CURRENT_GROUP.FLOATPLAN_ID).toBe(f.floatPlanId);
          expect(listed.ROUTES[1].CURRENT_GROUP.PREVIEW_READY).toBeTrue();
        },false);
      });
      it("rejects missing foreign and Draft operational targets with exact gate envelopes",function() {
        withFixture(function(f) {
          var before=fixtureSnapshot(f);
          var gate=new fpw.api.v1.MemberAccessGateService().init("fpw");
          var cases=[
            {userId=f.ownerId,planId=f.floatPlanId,code="TRIP_ACCESS_RECORD_MISSING",message="Premium access for this float plan is unavailable."},
            {userId=f.ownerId,planId=2147483647,code="TRIP_ACCESS_RECORD_MISSING",message="This float plan access record is unavailable."},
            {userId=f.otherId,planId=f.floatPlanId,code="TRIP_ACCESS_BINDING_INVALID",message="This float plan access record is invalid."}
          ];
          for(var item in cases) {
            var result=gate.requireTripOperationalAccess(item.userId,item.planId);
            assertDenial(result,item.code,item.message);
            var updated=gate.requireTripOperationalAccessForUpdate(item.userId,item.planId);
            assertDenial(updated,"TRIP_ACCESS_RECORD_MISSING","Premium access for this float plan is unavailable.");
          }
          expect(gate.requireTripOperationalAccess(0,f.floatPlanId).response.errorCode).toBe("AUTH_REQUIRED");
          expect(gate.requireTripOperationalAccess(f.ownerId,0).response.errorCode).toBe("FLOAT_PLAN_REQUIRED");
          assertDenial(gate.requireTripOperationalAccessForUpdate(f.ownerId,0),"TRIP_ACCESS_RECORD_MISSING","Premium access for this float plan is unavailable.");
          expect(serializeJSON(fixtureSnapshot(f))).toBe(serializeJSON(before));
        });
      });
      it("preserves receipt-backed Draft and mismatched owner denials without expiration",function() {
        withFixture(function(f) {
          q("UPDATE floatplans SET status='DRAFT' WHERE floatPlanId=:p",{p=num(f.dueFloatPlanId)});
          expect(preview().getContext(f.ownerId,f.dueFloatPlanId).reasonCode).toBe("PREVIEW_OPERATIONAL_HISTORY");
          var before=fixtureSnapshot(f);
          var gate=new fpw.api.v1.MemberAccessGateService().init("fpw");
          assertDenial(gate.requireTripOperationalAccess(f.ownerId,f.dueFloatPlanId),"TRIP_NOT_ACTIVE","This float plan is not active.");
          assertDenial(gate.requireTripOperationalAccessForUpdate(f.ownerId,f.dueFloatPlanId),"TRIP_NOT_ACTIVE","This float plan is not active.");
          expect(serializeJSON(fixtureSnapshot(f))).toBe(serializeJSON(before));
          q("UPDATE floatplans SET userId=:u WHERE floatPlanId=:p",{u=txt(f.otherId),p=num(f.dueFloatPlanId)});
          before=fixtureSnapshot(f);
          assertDenial(gate.requireTripOperationalAccess(f.ownerId,f.dueFloatPlanId),"TRIP_ACCESS_BINDING_INVALID","This float plan access record is invalid.");
          assertDenial(gate.requireTripOperationalAccessForUpdate(f.ownerId,f.dueFloatPlanId),"TRIP_ACCESS_BINDING_INVALID","This float plan access record is invalid.");
          expect(serializeJSON(fixtureSnapshot(f))).toBe(serializeJSON(before));
        });
      });
      it("lets existing owned ACTIVE and terminal targets continue to their existing gate",function() {
        withFixture(function(f) {
          var gate=new fpw.api.v1.MemberAccessGateService().init("fpw");
          for(var state in ["ACTIVE","CLOSED","CANCELLED"]) {
            q("UPDATE floatplans SET status=:s WHERE floatPlanId=:p",{s=txt(state),p=num(f.floatPlanId)});
            expect(gate.preflightOperationalTarget(f.ownerId,f.floatPlanId).rejected).toBeFalse();
            expect(gate.preflightOperationalTarget(f.ownerId,f.floatPlanId,true).rejected).toBeFalse();
          }
          q("UPDATE floatplans SET status='EXPIRED',expiredAt=UTC_TIMESTAMP(6),end_reason='SINGLE_TRIP_LIMIT' WHERE floatPlanId=:p",{p=num(f.floatPlanId)});
          expect(gate.preflightOperationalTarget(f.ownerId,f.floatPlanId).rejected).toBeFalse();
          expect(gate.preflightOperationalTarget(f.ownerId,f.floatPlanId,true).rejected).toBeFalse();
        });
      });
      it("weather rejects a Draft before canonical normalization or external lookup",function() {
        withFixture(function(f) {
          var before=fixtureSnapshot(f);
          var voyage=new fpw.api.v1.voyage();
          makePublic(voyage,"getActiveCruiseWeatherCanonical","previewWeatherForTest");
          var result=voyage.previewWeatherForTest(f.ownerId,f.floatPlanId,"start");
          expect(result.SUCCESS).toBeFalse();
          expect(result.errorCode).toBe("TRIP_ACCESS_RECORD_MISSING");
          expect(serializeJSON(fixtureSnapshot(f))).toBe(serializeJSON(before));
        });
      });
      it("marks preview lifecycle hooks and analytics suppression without changing normal callbacks",function() {
        var base=getDirectoryFromPath(getCurrentTemplatePath()) & "../../";
        var app=fileRead(base & "Application.cfc");
        var ga=fileRead(base & "includes/analytics_ga4.cfm");
        var clarity=fileRead(base & "includes/analytics_clarity.cfm");
        expect(find('request.fpwTripPreview',app)).toBeGT(0);
        expect(find('name="onAbort"',app)).toBeGT(0);
        expect(find('getPageContext().getResponse()',app)).toBeGT(0);
        expect(find('window.FPWAnalytics.track = function() {};',ga)).toBeGT(0);
        expect(find('NOT fpwGaIsTripPreview AND NOT structKeyExists(request, "fpwPlausibleTagRendered")',ga)).toBeGT(0);
        expect(find('NOT fpwGaIsTripPreview AND fpwGaIsProductionHost',ga)).toBeGT(0);
        expect(find('request.fpwTripPreview',clarity)).toBeGT(0);
      });
    });
    describe("Route-backed return suggestion",function() {
      it("returns each zero-delay leg, preserves seconds and crosses both Eastern clock changes by elapsed time",function() {
        withFixture(function(f) {
          for(var scenario in [
            ["2026-12-07T08:00",10,"2026-12-07 10:00:00","2026-12-07T15:00:00Z"],
            ["2026-12-07T08:00",10.1,"2026-12-07 10:00:36","2026-12-07T15:00:36Z"],
            ["2027-03-14T00:30",10,"2027-03-14 03:30:00","2027-03-14T07:30:00Z"],
            ["2027-11-07T00:30",10,"2027-11-07 01:30:00","2027-11-07T06:30:00Z"]
          ]) {
            prepareSuggestionRoute(f,10,scenario[2]);
            expectReturn(routeSuggestion(f,scenario[1]),2,scenario[3],scenario[4]);
          }
          prepareSuggestionRoute(f,10.01,10.01);
          expectReturn(routeSuggestion(f,"2026-12-07T08:00"),2,"2026-12-07 10:00:07","2026-12-07T15:00:07Z");
        },false);
      });
      it("reopens saved delays and previews their removal without writing the declared return or operational records",function() {
        withFixture(function(f) {
          prepareSuggestionRoute(f,10,10);
          var delay=[{"legOrder"=1,"startName"="Preview Harbor","endName"="Preview Lock","minutes"=300}];
          q("UPDATE floatplans SET planned_leg_delays_json=:d, returnTime='2026-12-15 17:00:00',returnTimeUTC='2026-12-15 22:00:00',
            returnTimezone='US/Eastern',returnTZ='US/Eastern' WHERE floatPlanId=:p",{d=txt(serializeJSON(delay)),p=num(f.floatPlanId)});
          var before=fixtureSnapshot(f);
          var saved=routeSuggestion(f,"2026-12-07T08:00");
          expectReturn(saved,2,"2026-12-07 15:00:00","2026-12-07T20:00:00Z");
          expect(saved.SCHEDULED_LEGS[1].arrivalUtc).toBe("2026-12-07T14:00:00Z");
          expect(saved.SCHEDULED_LEGS[2].departureUtc).toBe("2026-12-07T19:00:00Z");
          expectReturn(routeSuggestion(f,"2026-12-07T08:00",{PLANNED_LEG_DELAYS=delay}),2,"2026-12-07 15:00:00","2026-12-07T20:00:00Z");
          expectReturn(routeSuggestion(f,"2026-12-07T08:00",{PLANNED_LEG_DELAYS=[]}),2,"2026-12-07 10:00:00","2026-12-07T15:00:00Z");
          expect(serializeJSON(fixtureSnapshot(f))).toBe(serializeJSON(before));
        });
      });
      it("continues past the daily budget while retaining weather adjustment and modeled lock cycle and wait",function() {
        withFixture(function(f) {
          prepareSuggestionRoute(f,40,40);
          var passage=routeSuggestion(f,"2026-12-07T08:00");
          expectReturn(passage,2,"2026-12-07 16:00:00","2026-12-07T21:00:00Z");
          expect(passage.TOTAL_DAYS).toBe(1);
          expect(passage.FINAL_DAY_EST_HOURS).toBe(8);
          prepareSuggestionRoute(f,8.8,8.8,20);
          expectReturn(routeSuggestion(f,"2026-12-07T08:00"),2,"2026-12-07 10:00:00","2026-12-07T15:00:00Z");
          prepareSuggestionRoute(f,10,10);
          var lockCode="preview-"&f.fixture;
          q("INSERT INTO canonical_locks(lock_code,name) VALUES(:c,'Preview Lock')",{c=txt(lockCode)});
          q("INSERT INTO lock_delay_model(lock_code,base_cycle_min,typical_wait_min,best_wait_min,worst_wait_min) VALUES(:c,20,10,0,20)",{c=txt(lockCode)});
          q("INSERT INTO route_leg_locks(route_code,leg,lock_code) VALUES(:r,1,:c)",{r=txt(f.routeCode),c=txt(lockCode)});
          expectReturn(routeSuggestion(f,"2026-12-07T08:00"),2,"2026-12-07 10:30:00","2026-12-07T15:30:00Z");
          q("UPDATE floatplans SET departureTimeUTC='2026-12-07 13:00:00',departureTZ='US/Eastern' WHERE floatPlanId=:p",{p=num(f.floatPlanId)});
          var pdf=new fpw.api.api_assets.FloatPlanPdfItineraryService().init("fpw").getItinerary(f.floatPlanId);
          expect(pdf.legs[1].arrivalUtc).toBe("2026-12-07T14:30:00Z");
          expect(pdf.legs[2].departureUtc).toBe(pdf.legs[1].arrivalUtc);
          expect(pdf.legs[2].arrivalUtc).toBe("2026-12-07T15:30:00Z");
        },false);
      });
      it("uses the same continuous legs and captain-defined overnight stays in the draft PDF and wizard",function() {
        withFixture(function(f) {
          prepareSuggestionRoute(f,65,10.1);
          q("UPDATE floatplans SET departureTime='2026-12-07 18:00:00', departureTimeUTC='2026-12-07 23:00:00',
              departureTZ='US/Eastern', departTimezone='US/Eastern' WHERE floatPlanId=:p",{p=num(f.floatPlanId)});
          var pdf=new fpw.api.api_assets.FloatPlanPdfItineraryService().init("fpw");
          for(var scenario in [
            {minutes=0, nextUtc="2026-12-08T05:30:00Z", finalUtc="2026-12-08T06:30:36Z", finalLocal="2026-12-08 01:30:36"},
            {minutes=480, nextUtc="2026-12-08T13:30:00Z", finalUtc="2026-12-08T14:30:36Z", finalLocal="2026-12-08 09:30:36"},
            {minutes=3360, nextUtc="2026-12-10T13:30:00Z", finalUtc="2026-12-10T14:30:36Z", finalLocal="2026-12-10 09:30:36"}
          ]) {
            if(scenario.minutes GT 0) {
              var stays=[{legOrder=1,startName="Preview Harbor",endName="Preview Lock",minutes=scenario.minutes}];
              q("UPDATE floatplans SET planned_leg_delays_json=:d WHERE floatPlanId=:p",{d=txt(serializeJSON(stays)),p=num(f.floatPlanId)});
            }
            var suggestion=routeSuggestion(f,"2026-12-07T18:00");
            expectReturn(suggestion,2,scenario.finalLocal,scenario.finalUtc);
            expect(suggestion.SCHEDULED_LEGS[1].arrivalUtc).toBe("2026-12-08T05:30:00Z");
            expect(suggestion.SCHEDULED_LEGS[2].departureUtc).toBe(scenario.nextUtc);
            var itinerary=pdf.getItinerary(f.floatPlanId);
            expect(arrayLen(itinerary.legs)).toBe(2);
            for(var i=1;i LTE 2;i++) {
              expect(itinerary.legs[i].departureUtc).toBe(suggestion.SCHEDULED_LEGS[i].departureUtc);
              expect(itinerary.legs[i].arrivalUtc).toBe(suggestion.SCHEDULED_LEGS[i].arrivalUtc);
            }
            if (scenario.minutes EQ 480) {
              // The same saved itinerary outside the wizard still observes its daily cruising limit.
              var projection=new fpw.api.v1.TripProgressProjectionService().init("fpw").getPlannedProjection(f.ownerId,f.floatPlanId);
              expect(projection.routeTimeline.legs[2].departureUtc).toBe("2026-12-08T23:00:00Z");
            }
          }
        },false);
      });
      it("uses the plan's single-leg instance with a newer route owned by the same captain and preserves unlinked manual plans",function() {
        withFixture(function(f) {
          prepareSuggestionRoute(f,20,0);
          q("DELETE FROM route_instance_leg_progress WHERE route_instance_id=:r AND leg_order=2",{r=num(f.routeInstanceId)});
          q("DELETE FROM route_instance_legs WHERE route_instance_id=:r AND leg_order=2",{r=num(f.routeInstanceId)});
          var otherRouteCode=f.routeCode&"-copy";
          q("INSERT INTO loop_routes(code,name,short_code,description,is_active,total_nm,total_locks)
             VALUES(:c,'Other Route',:c,'Return preview test',1,0,0)",{c=txt(otherRouteCode)});
          q("INSERT INTO route_instances(user_id,template_route_code,generated_route_id,generated_route_code,direction,trip_type,start_location,end_location,routegen_inputs_json,status)
             SELECT ri.user_id,ri.template_route_code,lr.id,lr.code,ri.direction,ri.trip_type,ri.start_location,ri.end_location,ri.routegen_inputs_json,ri.status
             FROM route_instances ri INNER JOIN loop_routes lr ON lr.code=:c WHERE ri.id=:r",{r=num(f.routeInstanceId),c=txt(otherRouteCode)});
          var single=routeSuggestion(f,"2026-12-07T08:00");
          expectReturn(single,1,"2026-12-07 10:00:00","2026-12-07T15:00:00Z");
          expect(single.ROUTE_INSTANCE_ID).toBe(f.routeInstanceId);
          q("UPDATE floatplans SET route_instance_id=NULL WHERE floatPlanId=:p",{p=num(f.floatPlanId)});
          var before=fixtureSnapshot(f);
          var manual=routeSuggestion(f,"2026-12-07T08:00");
          expect(manual.SUCCESS).toBeFalse();
          expect(manual.ERROR).toBe("ROUTE_LINK_NOT_FOUND");
          expect(serializeJSON(fixtureSnapshot(f))).toBe(serializeJSON(before));
        },false);
      });
    });

    describe("Secure Vessel", function() {
      it("keeps older and tied reports in history without clearing an overdue resume checkpoint", function() {
        withFixture(function(f) {
          var p={p=num(f.floatPlanId),r=num(f.routeInstanceId),u=num(f.ownerId)};
          q("UPDATE floatplans SET activatedAt=UTC_TIMESTAMP()-INTERVAL 3 DAY WHERE floatplanId=:p",p);
          q("UPDATE route_instances SET status='ACTIVE' WHERE id=:r",p);
          q("UPDATE route_instance_leg_progress SET status='STARTED',leg_started_at=UTC_TIMESTAMP()-INTERVAL 2 DAY WHERE route_instance_id=:r AND leg_order=1",p);
          q("UPDATE floatplan_monitoring SET is_monitoring_enabled=1,monitor_state='MISSED',secure_for_night=1,
              secure_for_night_until=UTC_TIMESTAMP()-INTERVAL 2 HOUR,expected_checkin_at=UTC_TIMESTAMP()-INTERVAL 2 HOUR,
              missed_at=UTC_TIMESTAMP()-INTERVAL 1 HOUR WHERE float_plan_id=:p",p);
          var before=q("SELECT DATE_FORMAT(missed_at,'%Y-%m-%dT%H:%i:%s') barrier, expected_checkin_at,missed_at FROM floatplan_monitoring WHERE float_plan_id=:p",p);
          var companion=new fpw.api.v1.CompanionCheckinService().init("fpw");
          var reported=before.barrier[1] & ".051Z";
          var data={floatPlanId=f.floatPlanId,mobileSubmissionId="qa-" & createUUID(),status="Assistance Needed",
            offlineCreatedAtUtc=reported,location={latitude=41.25,longitude=-87.75,capturedAtUtc=reported}};
          var first=companion.submitCheckin(f.ownerId,data);
          expect(first.SUCCESS).toBeTrue(serializeJSON(first));
          expect(first.historyOnly).toBeTrue();
          var retry=companion.submitCheckin(f.ownerId,data);
          expect(retry.duplicate).toBeTrue();
          expect(retry.eventId).toBe(first.eventId);
          data.mobileSubmissionId="qa-" & createUUID();
          data.offlineCreatedAtUtc=before.barrier[1] & "Z";
          expect(companion.submitCheckin(f.ownerId,data).historyOnly).toBeTrue();
          data.mobileSubmissionId="qa-" & createUUID();
          structDelete(data,"offlineCreatedAtUtc");
          expect(companion.submitCheckin(f.ownerId,data).historyOnly).toBeTrue();
          var after=q("SELECT monitor_state,secure_for_night,expected_checkin_at,missed_at FROM floatplan_monitoring WHERE float_plan_id=:p",p);
          expect(after.monitor_state[1]).toBe("MISSED");
          expect(after.expected_checkin_at[1]).toBe(before.expected_checkin_at[1]);
          expect(after.missed_at[1]).toBe(before.missed_at[1]);
          expect(val(after.secure_for_night[1])).toBe(1);
          expect(q("SELECT id FROM floatplan_monitor_events WHERE float_plan_id=:p",p).recordCount).toBe(0);
          expect(q("SELECT id FROM floatplan_activity_segments WHERE floatplan_id=:p",p).recordCount).toBe(0);
          var records=q("SELECT id,leg_order,canonical_status,latitude,longitude FROM floatplan_companion_events
             WHERE floatplan_id=:p AND process_status='HISTORICAL' ORDER BY id",p);
          expect(records.recordCount).toBe(3);
          expect(records.canonical_status[1]).toBe("Assistance Needed");
          expect(records.latitude[1]).toBe(41.25);
          expect(records.longitude[1]).toBe(-87.75);
          var event=q("SELECT payload_json FROM floatplan_events WHERE floatplan_id=:p ORDER BY id LIMIT 1",p);
          var detail=deserializeJSON(event.payload_json[1]);
          expect(detail.reported_at_utc).toBe(reported);
          expect(detail.gps_captured_at_utc).toBe(reported);
          expect(detail.web_receipt.notification).toBe("NONE");
          data.mobileSubmissionId="qa-" & createUUID();
          data.status="Secure for the Night";
          data.offlineCreatedAtUtc=createObject("java","java.time.Instant").now().toString();
          var newReport=companion.submitCheckin(f.ownerId,data);
          expect(newReport.SUCCESS).toBeTrue(serializeJSON(newReport));
          expect(newReport.historyOnly ?: false).toBeFalse();
          expect(q("SELECT expected_checkin_at FROM floatplan_monitoring WHERE float_plan_id=:p",p).expected_checkin_at[1]).toBe(before.expected_checkin_at[1]);
        },false,true);
      });

      it("uses the selected resume instant for grace and escalation without starting the pending leg or moving final arrival",function() {
        withFixture(function(f) {
          var p={p=num(f.floatPlanId),r=num(f.routeInstanceId),u=num(f.ownerId)};
          q("UPDATE route_instances SET status='ACTIVE' WHERE id=:r",p);
          q("UPDATE route_instance_leg_progress SET status='COMPLETED',leg_started_at=UTC_TIMESTAMP()-INTERVAL 2 DAY,
               completed_at=UTC_TIMESTAMP()-INTERVAL 1 DAY WHERE route_instance_id=:r AND leg_order=1",p);
          q("UPDATE floatplan_monitoring SET is_monitoring_enabled=1,monitor_state='ACTIVE' WHERE float_plan_id=:p",p);
          var monitor=new fpw.api.v1.monitor().init("fpw");
          var due=q("SELECT DATE_FORMAT(UTC_TIMESTAMP()+INTERVAL 2 DAY,'%Y-%m-%d %H:%i:%s') stamp,returnTimeUTC FROM floatplans WHERE floatplanId=:p",p);
          var secured=monitor.recordMonitoringCheckin(f.floatPlanId,"SECURE_FOR_NIGHT",{expectedResumeUtc=due.stamp[1]});
          expect(secured.SUCCESS).toBeTrue();
          var preferenceRefresh=monitor.refreshSecureForNightCheckpoint(f.floatPlanId);
          expect(preferenceRefresh.UPDATED).toBeFalse();
          expect(preferenceRefresh.SECURE_FOR_NIGHT_UNTIL).toBe(due.stamp[1]);
          expect(monitor.evaluateMonitoringCycle(f.floatPlanId).SUCCESS).toBeTrue();
          var row=q("SELECT TIMESTAMPDIFF(MINUTE,expected_checkin_at,grace_expires_at) gap,grace_window_minutes,monitor_state FROM floatplan_monitoring WHERE float_plan_id=:p",p);
          expect(row.gap[1]).toBe(row.grace_window_minutes[1]);
          expect(row.monitor_state[1]).toBe("ACTIVE");
          // Advance only this disposable fixture across the existing evaluator thresholds.
          q("UPDATE floatplan_monitoring SET expected_checkin_at=UTC_TIMESTAMP()-INTERVAL 1 MINUTE,secure_for_night_until=UTC_TIMESTAMP()-INTERVAL 1 MINUTE,
             grace_expires_at=UTC_TIMESTAMP()+INTERVAL 59 MINUTE WHERE float_plan_id=:p",p);
          expect(monitor.evaluateMonitoringCycle(f.floatPlanId).MONITOR_STATE).toBe("LATE");
          q("UPDATE floatplan_monitoring SET expected_checkin_at=UTC_TIMESTAMP()-INTERVAL 65 MINUTE,
             secure_for_night_until=UTC_TIMESTAMP()-INTERVAL 65 MINUTE,grace_expires_at=UTC_TIMESTAMP()-INTERVAL 5 MINUTE WHERE float_plan_id=:p",p);
          expect(monitor.evaluateMonitoringCycle(f.floatPlanId).MONITOR_STATE).toBe("MISSED");
          q("UPDATE floatplan_monitoring SET missed_at=DATE_SUB(UTC_TIMESTAMP(),INTERVAL (escalation_delay_minutes+1) MINUTE) WHERE float_plan_id=:p",p);
          expect(monitor.evaluateMonitoringCycle(f.floatPlanId).MONITOR_STATE).toBe("ESCALATED");
          expect(q("SELECT status FROM route_instance_leg_progress WHERE route_instance_id=:r AND leg_order=2",p).status[1]).toBe("NOT_STARTED");
          expect(q("SELECT returnTimeUTC FROM floatplans WHERE floatplanId=:p",p).returnTimeUTC[1]).toBe(due.returnTimeUTC[1]);
        },false,true);
      });
    });

    describe("Active Cruise planned waypoint departures", function() {
      it("counts down filed sailing and lock time once and preserves downstream departures after a late start", function() {
        withFixture(function(f) {
          var p={p=num(f.floatPlanId),r=num(f.routeInstanceId),u=num(f.ownerId),code=txt(f.routeCode)};
          var inputs={pace="AGGRESSIVE",cruising_speed=12,effective_cruising_speed=12,weather_factor_pct=20};
          p.inputs=txt(serializeJSON(inputs));
          q("UPDATE route_instances SET template_route_code=:code,routegen_inputs_json=:inputs,status='ACTIVE',
             started_at='2026-12-11 19:36:08' WHERE id=:r",p);
          q("UPDATE route_instance_legs SET base_dist_nm=CASE leg_order WHEN 1 THEN 35.4 ELSE 39.9 END WHERE route_instance_id=:r",p);
          q("INSERT INTO route_instance_legs(route_instance_id,leg_order,start_name,end_name,base_dist_nm,lock_count)
             VALUES(:r,3,'Preview Cove','Peoria',65.3,3),(:r,4,'Peoria','Grafton',137.2,1)",p);
          q("INSERT INTO route_instance_leg_progress(user_id,route_instance_id,leg_order,status)
             VALUES(:u,:r,3,'NOT_STARTED'),(:u,:r,4,'NOT_STARTED')",p);
          var locksByLeg=[[30,40],[40,40,40],[40,40,40],[40]];
          for (var leg=1;leg LTE arrayLen(locksByLeg);leg++) {
            for (var idx=1;idx LTE arrayLen(locksByLeg[leg]);idx++) {
              p.lock=txt("qa-" & f.fixture & "-" & leg & "-" & idx);
              p.waitMinutes=num(locksByLeg[leg][idx]-20);
              p.leg=num(leg);
              q("INSERT INTO canonical_locks(lock_code,name) VALUES(:lock,'QA lock')",p);
              q("INSERT INTO lock_delay_model(lock_code,base_cycle_min,typical_wait_min,best_wait_min,worst_wait_min)
                 VALUES(:lock,20,:waitMinutes,0,30)",p);
              q("INSERT INTO route_leg_locks(route_code,leg,lock_code) VALUES(:code,:leg,:lock)",p);
            }
          }
          p.stays=txt(serializeJSON([
            {legOrder=1,startName="Preview Harbor",endName="Preview Lock",minutes=928,plannedDepartureUtc="2026-12-12T15:00:08Z"},
            {legOrder=2,startName="Preview Lock",endName="Preview Cove",minutes=1094,plannedDepartureUtc="2026-12-13T15:00:50Z"},
            {legOrder=3,startName="Preview Cove",endName="Peoria",minutes=949,plannedDepartureUtc="2026-12-14T15:00:52Z"}]));
          q("UPDATE floatplans SET departureTimeUTC='2026-12-11 19:01:00',departureTZ='US/Central',
             returnTimeUTC='2026-12-15 04:40:25',planned_leg_delays_json=:stays WHERE floatplanId=:p",p);
          q("UPDATE route_instance_leg_progress SET status='STARTED',leg_started_at='2026-12-11 19:36:08'
             WHERE route_instance_id=:r AND leg_order=1",p);
          q("INSERT INTO floatplan_events(floatplan_id,user_id,route_instance_id,route_leg_order,event_type,event_status,occurred_at_utc,source)
             VALUES(:p,:u,:r,1,'LEG_STARTED','UNDERWAY','2026-12-11 19:36:08','manual'),
                   (:p,:u,:r,1,'CHECKIN_RECEIVED','ON_TRACK','2026-12-11 22:36:08','manual')",p);
          q("INSERT INTO floatplan_activity_segments(floatplan_id,user_id,route_instance_id,route_leg_order,local_timezone,segment_type,started_at_utc,source_start_event_id)
             SELECT :p,:u,:r,1,'US/Central','UNDERWAY',occurred_at_utc,id FROM floatplan_events WHERE floatplan_id=:p AND event_type='LEG_STARTED'",p);
          var svc=new fpw.api.v1.TripProgressProjectionService().init("fpw");
          // 12 * (1 - 0.20 * 0.60) = 10.56 knots; add 70, 120, 120 and 40 lock minutes.
          var expected=["2026-12-12T00:07:16Z","2026-12-12T20:46:50Z","2026-12-13T23:11:52Z","2026-12-15T04:40:25Z"];
          for (var asOf in ["2026-12-11T19:36:08Z","2026-12-11T23:06:08Z"]) {
            var projection=svc.getProjection(f.floatPlanId,asOf);
            for (leg=1;leg LTE 4;leg++) {
              expect(projection.routeTimeline.legs[leg].arrivalUtc).toBe(expected[leg]);
              expect(projection.routeTimeline.legs[leg].effectiveSpeedKn).toBe(10.56);
            }
          }
          expect(projection.etaProjection.remainingDurationSeconds).toBe(3668);
          var followAuthority=new fpw.api.v1.ActiveCruiseViewModelService().init("fpw")
            .getPublicFollowAuthority(f.ownerId,f.floatPlanId,projection);
          expect(followAuthority.currentLeg.etaUtc).toBe(expected[1]);
          expect(followAuthority.timing.finalArrivalUtc).toBe(expected[4]);
          var voyage=new fpw.api.v1.voyage();
          makePublic(voyage,"getStreamBootstrap","openFollow");
          var follow=voyage.openFollow(f.followSlug,f.followToken);
          expect(follow.SUCCESS).toBeTrue(follow.MESSAGE);
          expect(follow.timeline.summary.effective_speed_kn).toBe(10.56);
          expect(follow.timeline.summary.total_hours).toBe(32.14);
          var expectedHours=[4.52,5.78,8.18,13.66];
          for (leg=1;leg LTE 4;leg++) expect(follow.timeline.legs[leg].hours).toBe(expectedHours[leg]);
          q("UPDATE floatplans SET manual_delay_minutes_total=30 WHERE floatPlanId=:p",p);
          var delayed=svc.getProjectionForStream(f.streamId,"2026-12-11T23:06:08Z");
          expect(delayed.etaProjection.etaUtc).toBe("2026-12-12T00:37:16Z");
          expect(delayed.routeTimeline.legs[2].departureUtc).toBe("2026-12-12T15:00:08Z");
          expect(delayed.routeTimeline.summary.finalArrivalUtc).toBe(expected[4]);
          expect(svc.getProjection(f.floatPlanId,"2026-12-12T00:08:00Z").etaProjection.remainingDurationSeconds).toBe(1800);
          q("UPDATE floatplans SET manual_delay_minutes_total=0 WHERE floatPlanId=:p",p);
          expect(svc.getProjectionForStream(f.streamId,"2026-12-11T23:06:08Z").etaProjection.etaUtc).toBe(expected[1]);
          var expired=svc.getProjection(f.floatPlanId,"2026-12-12T00:08:00Z");
          expect(expired.etaProjection.remainingDurationSeconds).toBe(0);
          expect(expired.currentLeg.status).toBe("STARTED");
          expect(expired.routeTimeline.legs[2].status).toBe("NOT_STARTED");

          // After one hour at 10.56 kn, 24.84 NM remain. At 5.28 kn plus 70 lock minutes the ETA is 02:28:24.
          inputs.active_trip_floatplan_id=f.floatPlanId;
          inputs.active_trip_pace="BALANCED";
          inputs.active_trip_updated_at_utc="2026-12-11T20:36:08Z";
          p.inputs=txt(serializeJSON(inputs));
          q("UPDATE route_instances SET routegen_inputs_json=:inputs WHERE id=:r",p);
          for (asOf in ["2026-12-11T20:36:08Z","2026-12-11T23:06:08Z"]) {
            projection=svc.getProjection(f.floatPlanId,asOf);
            expect(projection.etaProjection.etaUtc).toBe("2026-12-12T02:28:24Z");
          }

          // Resume the filed pace. 35.4 / 10.56 hours + 70 lock minutes - 3.5 underway hours = 3,668 seconds.
          structDelete(inputs,"active_trip_floatplan_id");
          structDelete(inputs,"active_trip_pace");
          structDelete(inputs,"active_trip_updated_at_utc");
          p.inputs=txt(serializeJSON(inputs));
          q("UPDATE route_instances SET routegen_inputs_json=:inputs WHERE id=:r",p);
          var writer=new fpw.api.v1.TripActivityWriterService().init("fpw");
          expect(writer.recordActiveCruiseCheckin(floatPlanId=f.floatPlanId,userId=f.ownerId,status="SECURE_FOR_NIGHT",
            occurredAtUtc="2026-12-11 23:06:08",payload={expected_resume_at_utc="2026-12-12 15:00:00"}).SUCCESS).toBeTrue();
          for (asOf in ["2026-12-12T02:00:00Z","2026-12-12T15:10:00Z"]) {
            var secured=svc.getProjection(f.floatPlanId,asOf);
            expect(secured.etaProjection.paused).toBeTrue();
            expect(secured.etaProjection.remainingDurationSeconds).toBe(3668);
            expect(secured.etaProjection.etaUtc).toBe("2026-12-12T16:01:08Z");
            expect(secured.currentLeg.status).toBe("STARTED");
          }
          expect(writer.recordActiveCruiseCheckin(floatPlanId=f.floatPlanId,userId=f.ownerId,status="ON_TRACK",
            occurredAtUtc="2026-12-12 15:15:00").SUCCESS).toBeTrue();
          var resumed=svc.getProjectionForStream(f.streamId,"2026-12-12T15:35:00Z");
          expect(resumed.etaProjection.paused).toBeFalse();
          expect(resumed.etaProjection.remainingDurationSeconds).toBe(2468);
          expect(resumed.etaProjection.etaUtc).toBe("2026-12-12T16:16:08Z");
          expect(resumed.routeTimeline.legs[2].status).toBe("NOT_STARTED");
        },false,true);
      });
      it("absorbs early and late starts against each original departure without starting the next leg", function() {
        withFixture(function(f) {
          prepareSuggestionRoute(f,60,30);
          var p={p=num(f.floatPlanId),r=num(f.routeInstanceId),u=num(f.ownerId)};
          q("INSERT INTO route_instance_legs(route_instance_id,leg_order,start_name,end_name,base_dist_nm,lock_count)
             VALUES(:r,3,'Preview Cove','Channel Marina',10,0),(:r,4,'Channel Marina','Home Port',20,0)",p);
          q("INSERT INTO route_instance_leg_progress(user_id,route_instance_id,leg_order,status)
             VALUES(:u,:r,3,'NOT_STARTED'),(:u,:r,4,'NOT_STARTED')",p);
          var stays=[{legOrder=1,startName="Preview Harbor",endName="Preview Lock",minutes=1080},
                     {legOrder=2,startName="Preview Lock",endName="Preview Cove",minutes=1260}];
          p.stays=txt(serializeJSON(stays));
          q("UPDATE floatplans SET departureTime='2026-12-11 09:00:00',departureTimeUTC='2026-12-11 14:00:00',
             departureTZ='US/Eastern',departTimezone='US/Eastern',planned_leg_delays_json=:stays WHERE floatPlanId=:p",p);
          var originalStays=q("SELECT planned_leg_delays_json FROM floatplans WHERE floatPlanId=:p",p).planned_leg_delays_json[1];
          q("INSERT INTO floatplan_events(floatplan_id,user_id,route_instance_id,route_leg_order,event_type,event_status,occurred_at_utc,source)
             VALUES(:p,:u,:r,1,'LEG_STARTED','UNDERWAY','2026-12-11 14:00:00','manual')",p);
          q("INSERT INTO floatplan_activity_segments(floatplan_id,user_id,route_instance_id,route_leg_order,local_timezone,segment_type,started_at_utc,source_start_event_id)
             SELECT :p,:u,:r,1,'US/Eastern','UNDERWAY',occurred_at_utc,id FROM floatplan_events WHERE floatplan_id=:p AND event_type='LEG_STARTED'",p);
          var svc=new fpw.api.v1.TripProgressProjectionService().init("fpw");
          // At 10 knots these legs take 6, 3, 1 and 2 hours. Scheduled stops end at 14:00 UTC (09:00 EST).
          for (var sample in [
            ["2026-12-11 14:35:00","2026-12-11T20:35:00Z","2026-12-12T14:00:00Z","2026-12-12T17:00:00Z"],
            ["2026-12-11 13:30:00","2026-12-11T19:30:00Z","2026-12-12T14:00:00Z","2026-12-12T17:00:00Z"],
            ["2026-12-12 08:00:00","2026-12-12T14:00:00Z","2026-12-12T14:00:00Z","2026-12-12T17:00:00Z"],
            ["2026-12-12 09:15:00","2026-12-12T15:15:00Z","2026-12-12T15:15:00Z","2026-12-12T18:15:00Z"]
          ]) {
            p.started=txt(sample[1]);
            q("UPDATE route_instances SET status='ACTIVE',started_at=:started WHERE id=:r",p);
            q("UPDATE route_instance_leg_progress SET status='STARTED',leg_started_at=:started WHERE route_instance_id=:r AND leg_order=1",p);
            q("UPDATE floatplan_events SET occurred_at_utc=:started WHERE floatplan_id=:p AND event_type='LEG_STARTED'",p);
            q("UPDATE floatplan_activity_segments SET started_at_utc=:started WHERE floatplan_id=:p",p);
            var asOf=replace(sample[1]," ","T") & "Z";
            var route=svc.getProjection(f.floatPlanId,asOf).routeTimeline;
            expect(route.available).toBeTrue(route.reason ?: "Expected an operational route timeline");
            expect(route.legs[1].departureUtc).toBe(asOf);
            expect(route.legs[1].arrivalUtc).toBe(sample[2]);
            expect(route.legs[2].departureUtc).toBe(sample[3]);
            expect(route.legs[2].arrivalUtc).toBe(sample[4]);
            expect(route.legs[3].departureUtc).toBe("2026-12-13T14:00:00Z");
            expect(route.legs[3].arrivalUtc).toBe("2026-12-13T15:00:00Z");
            expect(route.legs[4].departureUtc).toBe(route.legs[3].arrivalUtc);
            expect(route.summary.finalArrivalUtc).toBe("2026-12-13T17:00:00Z");
            expect(route.legs[2].state).toBe("future");
          }
          expect(q("SELECT planned_leg_delays_json FROM floatplans WHERE floatPlanId=:p",p).planned_leg_delays_json[1]).toBe(originalStays);
          expect(q("SELECT COUNT(*) n FROM route_instance_leg_progress WHERE route_instance_id=:r AND status='NOT_STARTED'",p).n[1]).toBe(3);

          stays[1].minutes=3960; // Friday 15:00 to Monday 09:00 in the original itinerary.
          p.stays=txt(serializeJSON(stays));
          q("UPDATE floatplans SET planned_leg_delays_json=:stays WHERE floatPlanId=:p",p);
          route=svc.getProjection(f.floatPlanId,asOf).routeTimeline;
          expect(route.legs[2].departureUtc).toBe("2026-12-14T14:00:00Z");
          expect(route.legs[3].departureUtc).toBe("2026-12-15T14:00:00Z");
          expect(route.summary.finalArrivalUtc).toBe("2026-12-15T17:00:00Z");

          p.stays=txt(originalStays);
          q("UPDATE floatplans SET planned_leg_delays_json=:stays WHERE floatPlanId=:p",p);
          q("UPDATE route_instance_leg_progress SET status='COMPLETED',completed_at='2026-12-12 15:15:00'
             WHERE route_instance_id=:r AND leg_order=1",p);
          q("UPDATE floatplan_activity_segments SET ended_at_utc='2026-12-12 15:15:00' WHERE floatplan_id=:p",p);
          route=svc.getProjection(f.floatPlanId,"2026-12-12T15:30:00Z").routeTimeline;
          expect(route.legs[1].completedAtUtc).toBe("2026-12-12T15:15:00Z");
          expect(route.legs[2].departureUtc).toBe("2026-12-12T15:15:00Z");
          expect(route.legs[2].status).toBe("NOT_STARTED");
          expect(route.legs[3].departureUtc).toBe("2026-12-13T14:00:00Z");
        },false,true);
      });
      it("keeps filed departure anchors when route inputs change and ignores a stay that no longer matches its leg", function() {
        withFixture(function(f) {
          prepareSuggestionRoute(f,60,30);
          var timing={departureUtc="2026-12-11T14:00:00Z",timezone="US/Eastern",routeInstanceId=f.routeInstanceId,
            delays=[{legOrder=1,startName="Preview Harbor",endName="Preview Lock",minutes=1080}]};
          var service=new fpw.api.v1.RouteTimelineService().init("fpw");
          var anchors=service.plannedStayDepartures(f.ownerId,f.generatedRouteId,timing);
          expect(anchors["1"]).toBe("2026-12-12T14:00:00Z");
          timing.delays[1]["plannedDepartureUtc"]=anchors["1"];
          prepareSuggestionRoute(f,80,30);
          timing.fixedStayDepartures=service.plannedStayDepartures(f.ownerId,f.generatedRouteId,timing);
          timing.includeScheduledLegs=true;
          timing.captainPlannedStaysOnly=true;
          var legs=[{legOrder=1,startName="Preview Harbor",endName="Preview Lock",durationSeconds=8*3600},
                    {legOrder=2,startName="Preview Lock",endName="Preview Cove",durationSeconds=3*3600}];
          expect(service.schedulePlanLegs(legs,timing,6.5)[2].departureUtc).toBe("2026-12-12T14:00:00Z");
          legs[1].endName="Different port";
          expect(service.schedulePlanLegs(legs,timing,6.5)[2].departureUtc).toBe("2026-12-11T22:00:00Z");
        },false);
      });
    });

    describe("Private wizard leg notes", function() {
      it("keeps multiline notes independent per plan and physical leg, including the final leg", function() {
        withFixture(function(f) {
          var api = new fpw.api.v1.floatplan();
          makePublic(api, "getBootstrapData", "openNotesPlan");
          makePublic(api, "saveFloatPlan", "saveNotesPlan");
          var draft = api.openNotesPlan(f.ownerId, f.floatPlanId);
          var legs = draft.ROUTE_DEFAULTS.LEGS;
          expect(arrayLen(draft.LEG_NOTES)).toBe(0);
          expect(arrayLen(legs)).toBe(2);
          var beforeRoute = q("SELECT * FROM route_instance_legs WHERE route_instance_id=:r ORDER BY id", {r=num(f.routeInstanceId)});
          var firstText = "Reservation <Pier A>" & chr(10) & "Bring boat's papers ⚓";
          var finalText = repeatString("🛟", 1000);
          draft.FLOATPLAN.LEG_NOTES = [
            {routeInstanceLegId=legs[1].routeInstanceLegId, noteText=firstText},
            {routeInstanceLegId=legs[2].routeInstanceLegId, noteText=finalText}
          ];
          var saved = api.saveNotesPlan(f.ownerId, {FLOATPLAN=draft.FLOATPLAN});
          expect(saved.SUCCESS).toBeTrue(saved.MESSAGE ?: "");
          expect(saved.LEG_NOTES[1].noteText).toBe(firstText);
          expect(saved.LEG_NOTES[2].noteText).toBe(finalText);
          expect(structKeyExists(saved.FLOATPLAN, "LEG_NOTES")).toBeFalse();
          var reopened = api.openNotesPlan(f.ownerId, f.floatPlanId);
          expect(reopened.LEG_NOTES[1].noteText).toBe(firstText);
          expect(reopened.LEG_NOTES[2].noteText).toBe(finalText);
          expect(api.saveNotesPlan(f.ownerId, {FLOATPLAN=reopened.FLOATPLAN}).LEG_NOTES[1].noteText).toBe(firstText);
          reopened.FLOATPLAN.LEG_NOTES = [{routeInstanceLegId=legs[1].routeInstanceLegId, noteText=""}];
          var cleared = api.saveNotesPlan(f.ownerId, {FLOATPLAN=reopened.FLOATPLAN});
          expect(cleared.SUCCESS).toBeTrue(cleared.MESSAGE ?: "");
          expect(arrayLen(cleared.LEG_NOTES)).toBe(1);
          expect(cleared.LEG_NOTES[1].routeInstanceLegId).toBe(legs[2].routeInstanceLegId);
          expect(cleared.LEG_NOTES[1].noteText).toBe(finalText);
          // The existing save workflow permits one current draft for a route at a time.
          q("UPDATE floatplans SET status='CLOSED' WHERE floatPlanId=:p", {p=num(f.floatPlanId)});
          q("INSERT INTO floatplans (userId, floatPlanName, vesselId, status, dateCreated, lastUpdate, route_instance_id)
             SELECT userId, 'Second notes draft', vesselId, 'DRAFT', UTC_TIMESTAMP(), UTC_TIMESTAMP(), route_instance_id
             FROM floatplans WHERE floatPlanId=:p", {p=num(f.floatPlanId)});
          var siblingId = q("SELECT floatPlanId FROM floatplans WHERE route_instance_id=:r AND floatPlanId<>:p",
                            {r=num(f.routeInstanceId),p=num(f.floatPlanId)}).floatPlanId[1];
          var sibling = api.openNotesPlan(f.ownerId, siblingId);
          expect(arrayLen(sibling.LEG_NOTES)).toBe(0);
          sibling.FLOATPLAN.LEG_NOTES = [{routeInstanceLegId=legs[2].routeInstanceLegId, noteText="Second draft only"}];
          var siblingSave = api.saveNotesPlan(f.ownerId, {FLOATPLAN=sibling.FLOATPLAN});
          expect(siblingSave.SUCCESS).toBeTrue(siblingSave.MESSAGE ?: "");
          expect(api.openNotesPlan(f.ownerId, siblingId).LEG_NOTES[1].noteText).toBe("Second draft only");
          expect(api.openNotesPlan(f.ownerId, f.floatPlanId).LEG_NOTES[1].noteText).toBe(finalText);
          expect(serializeJSON(q("SELECT * FROM route_instance_legs WHERE route_instance_id=:r ORDER BY id",
                                {r=num(f.routeInstanceId)}))).toBe(serializeJSON(beforeRoute));
        }, false);
      });

      it("rejects unauthorized and invalid note patches without applying any edits in the batch", function() {
        withFixture(function(f) {
          var api = new fpw.api.v1.floatplan();
          makePublic(api, "getBootstrapData", "openNotesPlan");
          makePublic(api, "saveFloatPlan", "saveNotesPlan");
          var draft = api.openNotesPlan(f.ownerId, f.floatPlanId);
          var ownLeg = draft.ROUTE_DEFAULTS.LEGS[1].routeInstanceLegId;
          var seed = {routeInstanceLegId=ownLeg, noteText="Keep this note"};
          draft.FLOATPLAN.LEG_NOTES = [seed];
          expect(api.saveNotesPlan(f.ownerId, {FLOATPLAN=draft.FLOATPLAN}).SUCCESS).toBeTrue();
          var privateRead = api.openNotesPlan(f.otherId, f.floatPlanId);
          expect(privateRead.SUCCESS).toBeFalse();
          expect(structKeyExists(privateRead, "LEG_NOTES")).toBeFalse();
          var edit = {routeInstanceLegId=ownLeg, noteText="Must not be written"};
          draft.FLOATPLAN.LEG_NOTES = [edit];
          expect(api.saveNotesPlan(f.otherId, {FLOATPLAN=draft.FLOATPLAN}).SUCCESS).toBeFalse();
          var other = createFixture(false);
          var differentLeg = q("SELECT id FROM route_instance_legs WHERE route_instance_id=:r AND leg_order=1",
                               {r=num(other.routeInstanceId)}).id[1];
          var finalLeg = draft.ROUTE_DEFAULTS.LEGS[2].routeInstanceLegId;
          for (var invalid in [
            {routeInstanceLegId=differentLeg, noteText="Wrong route"},
            {routeInstanceLegId=finalLeg, noteText=repeatString("🛟", 1001)},
            {routeInstanceLegId=ownLeg, noteText="Duplicate leg"}
          ]) {
            draft.FLOATPLAN.LEG_NOTES = [edit, invalid];
            var rejected = api.saveNotesPlan(f.ownerId, {FLOATPLAN=draft.FLOATPLAN});
            expect(rejected.SUCCESS).toBeFalse();
            expect(rejected.ERROR).toBe("INVALID_LEG_NOTE");
            var unchanged = api.openNotesPlan(f.ownerId, f.floatPlanId);
            expect(arrayLen(unchanged.LEG_NOTES)).toBe(1);
            expect(unchanged.LEG_NOTES[1].noteText).toBe(seed.noteText);
          }
        }, false);
      });
    });
  }

  private struct function routeSuggestion(required struct f,required string departure,struct extra={}) {
    var api=new fpw.api.v1.floatplan();
    makePublic(api,"suggestRouteReturnTime","previewReturnForTest");
    var body={DEPARTURE_TIME=arguments.departure,DEPARTURE_TIMEZONE="US/Eastern"};
    structAppend(body,arguments.extra);
    return api.previewReturnForTest(f.ownerId,f.floatPlanId,body);
  }

  private void function prepareSuggestionRoute(required struct f,required numeric firstNm,required numeric secondNm,numeric weather=0) {
    var inputs={pace="AGGRESSIVE",cruising_speed=10,effective_cruising_speed=10,underway_hours_per_day=6.5,weather_factor_pct=arguments.weather};
    q("UPDATE route_instances SET template_route_code=:c, routegen_inputs_json=:i WHERE id=:r",
      {c=txt(f.routeCode),i=txt(serializeJSON(inputs)),r=num(f.routeInstanceId)});
    q("UPDATE route_instance_legs SET base_dist_nm=CASE WHEN leg_order=1 THEN :a ELSE :b END,lock_count=0 WHERE route_instance_id=:r",
      {a=txt(arguments.firstNm),b=txt(arguments.secondNm),r=num(f.routeInstanceId)});
  }

  private void function expectReturn(required struct suggestion,required numeric count,required string localTime,required string utc) {
    expect(suggestion.SUCCESS).toBeTrue(suggestion.MESSAGE);
    expect(arrayLen(suggestion.SCHEDULED_LEGS)).toBe(arguments.count);
    expect(suggestion.SUGGESTED_RETURN_TIME).toBe(arguments.localTime);
    expect(suggestion.SUGGESTED_RETURN_TIME_UTC).toBe(arguments.utc);
    expect(suggestion.SCHEDULED_LEGS[arguments.count].arrivalUtc).toBe(arguments.utc);
  }

  private void function withFixture(required any assertion,boolean withDueTrip=true,boolean activeScheduled=false) {
    transaction {
      try {
        var f=createFixture(arguments.withDueTrip,arguments.activeScheduled);
        arguments.assertion(f);
      } finally { transaction action="rollback"; }
    }
  }
  private any function preview() { return new fpw.api.v1.TripPreviewService().init("fpw"); }
  private any function q(required string sql,struct params={}) {
    return queryExecute(arguments.sql,arguments.params,{datasource=variables.datasource});
  }
  private struct function num(required numeric value) {return {value=arguments.value,cfsqltype="cf_sql_integer"};}
  private struct function txt(required any value) {return {value=toString(arguments.value),cfsqltype="cf_sql_varchar"};}
  private void function assertDenial(required struct gate,required string code,required string message) {
    expect(arguments.gate.allowed).toBeFalse();
    expect(arguments.gate.response.SUCCESS).toBeFalse();
    expect(arguments.gate.response.success).toBeFalse();
    expect(arguments.gate.response.AUTH).toBeTrue();
    expect(arguments.gate.response.STATUS_CODE).toBe(403);
    expect(arguments.gate.response.errorCode).toBe(arguments.code);
    expect(arguments.gate.response.ERROR.CODE).toBe(arguments.code);
    expect(arguments.gate.response.MESSAGE).toBe(arguments.message);
    expect(arguments.gate.response.tripAccess.allowed).toBeFalse();
  }
  private void function assertNoEnabledActions(required struct actions) {
    for(var key in arguments.actions) if(isStruct(arguments.actions[key])) {
      var action=arguments.actions[key];
      if(structKeyExists(action,"enabled")) expect(action.enabled).toBeFalse();
      if(structKeyExists(action,"endpoint")) expect(action.endpoint).toBe("");
    }
  }

  // Shared only by the gated local runner; public is intentionally nonremote.
  public struct function createFixture(boolean withDueTrip=false,boolean activeScheduled=false) {
    if(arguments.withDueTrip AND arguments.activeScheduled)
      throw(type="FPW.PreviewFixture.Mode",message="Scheduled Active fixtures cannot include an unrelated due trip.");
    var token=lcase(replace(createUUID(),"-","","all"));
    var f={"fixture"=token,"marker"="codex-trip-preview-"&token,"ownerId"=0,"otherId"=0,
      "floatPlanId"=0,"routeInstanceId"=0,"dueFloatPlanId"=0,"routeCode"=""};
    for(var member in ["owner","other"]) {
      var email=f.marker&"-"&member&"@example.test";
      q("INSERT INTO users(fName,lName,email,password,passwordCreated,created,welcomeOnboardingSeenAt,gettingStartedHidden)
         VALUES('Preview',:name,:email,:password,UTC_TIMESTAMP(),UTC_TIMESTAMP(),UTC_TIMESTAMP(),1)",
        {name=txt(member),email=txt(email),password=txt(hash(token&member,"SHA-256"))});
      var id=val(q("SELECT userId FROM users WHERE email=:e",{e=txt(email)}).userId[1]);
      f[member&"Id"]=id; f[member&"Email"]=email;
      q("INSERT INTO operators(userId,name) VALUES(:u,'Preview Operator')",{u=txt(id)});
      f[member&"OperatorId"]=val(q("SELECT opId FROM operators WHERE userId=:u ORDER BY opId DESC LIMIT 1",{u=txt(id)}).opId[1]);
      q("INSERT INTO contacts(userId,name,phone,email) VALUES(:u,'Preview Contact','2025550100',:e)",{u=txt(id),e=txt(email)});
      f[member&"ContactId"]=val(q("SELECT contactId FROM contacts WHERE userId=:u ORDER BY contactId DESC LIMIT 1",{u=txt(id)}).contactId[1]);
      q("INSERT INTO passengers(userId,name,phone) VALUES(:u,'Preview Passenger','2025550101')",{u=txt(id)});
      f[member&"PassengerId"]=val(q("SELECT passId FROM passengers WHERE userId=:u ORDER BY passId DESC LIMIT 1",{u=txt(id)}).passId[1]);
    }
    q("INSERT INTO vessels(userId,vesselName,hailingPort,timezone) VALUES(:u,'Preview Vessel','Test Harbor','America/New_York')",{u=txt(f.ownerId)});
    f.vesselId=val(q("SELECT vesselID FROM vessels WHERE userId=:u ORDER BY vesselID DESC LIMIT 1",{u=txt(f.ownerId)}).vesselID[1]);
    for(var waypoint in [{name="Preview Harbor",lat="27.760000",lng="-82.640000"},{name="Preview Cove",lat="27.820000",lng="-82.680000"}])
      q("INSERT INTO waypoints(userId,name,latitude,longitude) VALUES(:u,:n,:lat,:lng)",{u=txt(f.ownerId),n=txt(waypoint.name),lat=txt(waypoint.lat),lng=txt(waypoint.lng)});
    f.routeCode="USER_ROUTE_"&f.ownerId&"_"&left(token,12);
    q("INSERT INTO loop_routes(code,name,short_code,description,is_active,total_nm,total_locks)
       VALUES(:c,'Preview Test Route',:c,:d,1,12,1)",{c=txt(f.routeCode),d=txt(f.marker)});
    f.generatedRouteId=val(q("SELECT id FROM loop_routes WHERE code=:c",{c=txt(f.routeCode)}).id[1]);
    var routeInputs=serializeJSON({startName="Preview Harbor",endName="Preview Cove",startLat=27.76,startLng=-82.64,endLat=27.82,endLng=-82.68});
    q("INSERT INTO route_instances(user_id,template_route_code,generated_route_id,generated_route_code,direction,trip_type,start_location,end_location,routegen_inputs_json,status)
       VALUES(:u,'GREAT_LOOP_CCW',:r,:c,'CCW','POINT_TO_POINT','Preview Harbor','Preview Cove',:inputs,'PLANNED')",
      {u=txt(f.ownerId),r=num(f.generatedRouteId),c=txt(f.routeCode),inputs=txt(routeInputs)});
    f.routeInstanceId=val(q("SELECT id FROM route_instances WHERE user_id=:u AND generated_route_code=:c",{u=txt(f.ownerId),c=txt(f.routeCode)}).id[1]);
    q("INSERT INTO route_instance_legs(route_instance_id,leg_order,start_name,end_name,start_lat,start_lng,end_lat,end_lng,base_dist_nm,lock_count)
       VALUES(:r,1,'Preview Harbor','Preview Lock',27.76,-82.64,27.79,-82.66,5,1),
             (:r,2,'Preview Lock','Preview Cove',27.79,-82.66,27.82,-82.68,7,0)",{r=num(f.routeInstanceId)});
    q("INSERT INTO route_instance_leg_progress(user_id,route_instance_id,leg_order,status) VALUES(:u,:r,1,'NOT_STARTED'),(:u,:r,2,'NOT_STARTED')",
      {u=num(f.ownerId),r=num(f.routeInstanceId)});
    q("INSERT INTO floatplans(userId,floatPlanName,vesselId,dateCreated,lastUpdate,status,lastUpdateStatus,route_instance_id,route_day_number,departing,returning)
       VALUES(:u,:n,:v,UTC_TIMESTAMP(),UTC_TIMESTAMP(),'DRAFT',UTC_TIMESTAMP(),:r,1,'Preview Harbor','Preview Cove')",
      {u=txt(f.ownerId),n=txt("Preview "&left(token,8)),v=num(f.vesselId),r=num(f.routeInstanceId)});
    f["floatPlanName"]="Preview "&left(token,8);
    f.floatPlanId=val(q("SELECT floatPlanId FROM floatplans WHERE userId=:u ORDER BY floatPlanId DESC LIMIT 1",{u=txt(f.ownerId)}).floatPlanId[1]);
    f["activeScheduled"]=arguments.activeScheduled;
    if(arguments.activeScheduled) {
      // Renderer regression only: create isolated state directly; never invoke signup, send, activation or mail.
      var activeInputs=deserializeJSON(routeInputs);
      activeInputs.effective_speed_kn=10;
      activeInputs.pace="BALANCED";
      q("UPDATE route_instances SET routegen_inputs_json=:inputs WHERE id=:r",
        {inputs=txt(serializeJSON(activeInputs)),r=num(f.routeInstanceId)});
      q("UPDATE floatplans SET status='ACTIVE',activatedAt=UTC_TIMESTAMP(),initialSentAt=UTC_TIMESTAMP(),
           operatorId=:o,departureTime=DATE_ADD(UTC_TIMESTAMP(),INTERVAL 36 HOUR),
           departureTimeUTC=DATE_ADD(UTC_TIMESTAMP(),INTERVAL 36 HOUR),departTimezone='UTC',departureTZ='UTC',
           returnTime=DATE_ADD(UTC_TIMESTAMP(),INTERVAL 3 DAY),returnTimeUTC=DATE_ADD(UTC_TIMESTAMP(),INTERVAL 3 DAY),
           returnTimezone='UTC',returnTZ='UTC',dailyStartLocalTime='08:00:00'
         WHERE floatPlanId=:p",{o=num(f.ownerOperatorId),p=num(f.floatPlanId)});
      q("INSERT INTO floatplan_contacts(floatPlanId,contactId) VALUES(:p,:c)",
        {p=num(f.floatPlanId),c=num(f.ownerContactId)});
      q("INSERT INTO premium_send_credits(user_id,source,status,consumed_float_plan_id,idempotency_key,granted_at_utc,consumed_at_utc,created_at_utc,updated_at_utc)
         VALUES(:u,'complimentary_signup','CONSUMED',:p,:key,UTC_TIMESTAMP(6),UTC_TIMESTAMP(6),UTC_TIMESTAMP(6),UTC_TIMESTAMP(6))",
        {u=num(f.ownerId),p=num(f.floatPlanId),key=txt(f.marker&"-active")});
      q("INSERT INTO premium_send_receipts(user_id,float_plan_id,credit_id,access_source,access_started_at_utc,access_expires_at_utc,recipient_count,original_response_json,committed_at_utc,created_at_utc)
         SELECT user_id,consumed_float_plan_id,id,'premium_send_credit',consumed_at_utc,DATE_ADD(consumed_at_utc,INTERVAL 21 DAY),1,'{""SUCCESS"":true}',consumed_at_utc,consumed_at_utc
         FROM premium_send_credits WHERE idempotency_key=:key",{key=txt(f.marker&"-active")});
      q("INSERT INTO floatplan_monitoring(float_plan_id,user_id,monitoring_mode,is_monitoring_enabled) VALUES(:p,:u,'active_route',0)",
        {p=num(f.floatPlanId),u=num(f.ownerId)});
      f["followSlug"]="trip-"&token;
      f["followToken"]=token&token;
      q("INSERT INTO voyage_streams(floatplan_id,owner_user_id,slug,share_token,privacy_mode,allow_interactions,created_utc,updated_utc)
         VALUES(:p,:u,:slug,:token,'invite',0,UTC_TIMESTAMP(),UTC_TIMESTAMP())",
        {p=num(f.floatPlanId),u=num(f.ownerId),slug=txt(f.followSlug),token=txt(f.followToken)});
      f["streamId"]=val(q("SELECT id FROM voyage_streams WHERE owner_user_id=:u AND slug=:slug",
        {u=num(f.ownerId),slug=txt(f.followSlug)}).id[1]);
      f["followPath"]="/app/follow.cfm?slug="&urlEncodedFormat(f.followSlug)&"&t="&urlEncodedFormat(f.followToken);
    }
    if(arguments.withDueTrip) {
      q("INSERT INTO floatplans(userId,floatPlanName,vesselId,dateCreated,lastUpdate,status,lastUpdateStatus,activatedAt,initialSentAt)
         VALUES(:u,:n,:v,UTC_TIMESTAMP(),UTC_TIMESTAMP(),'ACTIVE',UTC_TIMESTAMP(),DATE_SUB(UTC_TIMESTAMP(),INTERVAL 22 DAY),DATE_SUB(UTC_TIMESTAMP(),INTERVAL 22 DAY))",
        {u=txt(f.ownerId),n=txt(f.marker&"-due"),v=num(f.vesselId)});
      f.dueFloatPlanId=val(q("SELECT floatPlanId FROM floatplans WHERE userId=:u ORDER BY floatPlanId DESC LIMIT 1",{u=txt(f.ownerId)}).floatPlanId[1]);
      q("INSERT INTO premium_send_credits(user_id,source,status,consumed_float_plan_id,idempotency_key,granted_at_utc,consumed_at_utc,created_at_utc,updated_at_utc)
         VALUES(:u,'complimentary_signup','CONSUMED',:p,:key,DATE_SUB(UTC_TIMESTAMP(6),INTERVAL 23 DAY),DATE_SUB(UTC_TIMESTAMP(6),INTERVAL 22 DAY),UTC_TIMESTAMP(6),UTC_TIMESTAMP(6))",
        {u=num(f.ownerId),p=num(f.dueFloatPlanId),key=txt(f.marker)});
      q("INSERT INTO premium_send_receipts(user_id,float_plan_id,credit_id,access_source,access_started_at_utc,access_expires_at_utc,recipient_count,original_response_json,committed_at_utc,created_at_utc)
         SELECT user_id,consumed_float_plan_id,id,'premium_send_credit',consumed_at_utc,DATE_ADD(consumed_at_utc,INTERVAL 21 DAY),1,'{""SUCCESS"":true}',consumed_at_utc,consumed_at_utc
         FROM premium_send_credits WHERE idempotency_key=:key",{key=txt(f.marker)});
      q("INSERT INTO floatplan_monitoring(float_plan_id,user_id,monitoring_mode,is_monitoring_enabled) VALUES(:p,:u,'active_route',0)",
        {p=num(f.dueFloatPlanId),u=num(f.ownerId)});
    }
    return f;
  }

  public struct function fixtureSnapshot(required struct fixture) {
    var f=arguments.fixture;
    var params={owner=num(f.ownerId),other=num(f.otherId),ownerText=txt(f.ownerId),otherText=txt(f.otherId),route=num(f.routeInstanceId),generated=num(f.generatedRouteId)};
    var ownedUsers=" IN (:owner,:other)";
    var plans=" IN (SELECT floatPlanId FROM floatplans WHERE userId IN (:ownerText,:otherText))";
    var streams=" IN (SELECT id FROM voyage_streams WHERE owner_user_id IN (:owner,:other))";
    var specs=[
      {table="users",where="userId"&ownedUsers},{table="vessels",where="userId IN (:ownerText,:otherText)"},
      {table="floatplans",where="userId IN (:ownerText,:otherText)"},{table="route_instances",where="user_id IN (:ownerText,:otherText)"},
      {table="route_instance_legs",where="route_instance_id=:route"},{table="route_instance_leg_progress",where="route_instance_id=:route"},
      {table="route_instance_geometry_snapshots",where="route_instance_id=:route"},
      {table="route_instance_sections",where="route_instance_id=:route"},{table="loop_routes",where="id=:generated"},
      {table="contacts",where="userId IN (:ownerText,:otherText)"},{table="operators",where="userId IN (:ownerText,:otherText)"},
      {table="passengers",where="userId IN (:ownerText,:otherText)"},{table="waypoints",where="userId IN (:ownerText,:otherText)"},
      {table="floatplan_contacts",where="floatPlanId"&plans},{table="floatplan_passengers",where="floatPlanId"&plans},
      {table="floatplan_waypoints",where="floatPlanId"&plans},{table="floatplan_operators",where="floatPlanId"&plans},
      {table="floatplan_vessels",where="floatPlanId"&plans},
      {table="premium_send_credits",where="user_id"&ownedUsers},{table="premium_send_receipts",where="user_id"&ownedUsers},
      {table="member_entitlements",where="user_id"&ownedUsers},
      {table="floatplan_monitoring",where="user_id"&ownedUsers},{table="floatplan_monitor_events",where="user_id"&ownedUsers},
      {table="floatplan_events",where="user_id"&ownedUsers},{table="floatplan_activity_segments",where="user_id"&ownedUsers},
      {table="floatplan_captain_log_entries",where="user_id"&ownedUsers},{table="floatplan_companion_events",where="user_id"&ownedUsers},
      {table="floatplan_alert_history",where="floatPlanId"&plans},{table="floatplans_tosend",where="floatPlanId"&plans},
      {table="voyage_streams",where="owner_user_id"&ownedUsers},{table="voyage_followers",where="stream_id"&streams},
      {table="voyage_posts",where="stream_id"&streams},
      {table="voyage_comments",where="post_id IN (SELECT id FROM voyage_posts WHERE stream_id"&streams&")"},
      {table="voyage_reactions",where="post_id IN (SELECT id FROM voyage_posts WHERE stream_id"&streams&")"},
      {table="product_events",where="user_id"&ownedUsers},{table="inactive_member_recovery_messages",where="user_id"&ownedUsers}
    ];
    var snapshot=structNew("ordered");
    snapshot["operational"]={};snapshot["attribution"]={};
    for(var item in specs) {
      var rows=q("SELECT * FROM "&item.table&" WHERE "&item.where&" ORDER BY 1",params);
      var bucket=listFindNoCase("users,product_events,inactive_member_recovery_messages",item.table) ? "attribution" : "operational";
      snapshot[bucket][item.table]={"count"=rows.recordCount,"digest"=hash(serializeJSON(rows),"SHA-256")};
    }
    snapshot["availableCredits"]=val(q("SELECT COUNT(*) n FROM premium_send_credits WHERE user_id=:owner AND status='AVAILABLE'",params).n[1]);
    snapshot["generatedFiles"]=[];
    var directory=getDirectoryFromPath(getCurrentTemplatePath())&"../../api/api_assets/floatPlans/user_float_plans";
    if(directoryExists(directory)) for(var file in directoryList(directory,false,"query")) {
      if(findNoCase(left(f.fixture,8),file.name))
        arrayAppend(snapshot.generatedFiles,{name=file.name,size=file.size});
    }
    return snapshot;
  }

  public void function cleanupFixture(required struct fixture) {
    var f=arguments.fixture;
    var params={owner=num(f.ownerId),other=num(f.otherId),ownerText=txt(f.ownerId),otherText=txt(f.otherId),route=num(f.routeInstanceId),generated=num(f.generatedRouteId)};
    var owners=" IN (:owner,:other)";
    var plans=" IN (SELECT floatPlanId FROM floatplans WHERE userId IN (:ownerText,:otherText))";
    var streams=" IN (SELECT id FROM voyage_streams WHERE owner_user_id IN (:owner,:other))";
    var existing=q("SELECT COUNT(*) n FROM users WHERE userId IN (:owner,:other) AND email LIKE :prefix",
      {owner=num(f.ownerId),other=num(f.otherId),prefix=txt(f.marker&"-%@example.test")});
    if(val(existing.n[1]) NEQ 2) throw(type="FPW.PreviewFixture.Scope",message="Fixture identity verification failed.");
    for(var table in ["voyage_reactions","voyage_comments"])
      q("DELETE FROM "&table&" WHERE post_id IN (SELECT id FROM voyage_posts WHERE stream_id"&streams&")",params);
    q("DELETE FROM voyage_posts WHERE stream_id"&streams,params);
    q("DELETE FROM voyage_followers WHERE stream_id"&streams,params);
    q("DELETE FROM voyage_streams WHERE owner_user_id"&owners,params);
    q("DELETE FROM floatplan_activity_segments WHERE user_id"&owners,params);
    for(var table in ["floatplan_captain_log_entries","floatplan_companion_events","floatplan_events","floatplan_monitor_events","floatplan_monitoring"])
      q("DELETE FROM "&table&" WHERE user_id"&owners,params);
    q("DELETE FROM premium_send_receipts WHERE user_id"&owners,params);
    q("DELETE FROM premium_send_credits WHERE user_id"&owners,params);
    for(var table in ["floatplan_contacts","floatplan_passengers","floatplan_waypoints","floatplan_operators","floatplan_vessels","floatplan_alert_history","floatplans_tosend"])
      q("DELETE FROM "&table&" WHERE floatPlanId"&plans,params);
    q("DELETE FROM floatplans WHERE userId IN (:ownerText,:otherText)",params);
    for(var table in ["route_instance_geometry_snapshots","route_instance_leg_progress","route_instance_legs","route_instance_sections"])
      q("DELETE FROM "&table&" WHERE route_instance_id=:route",params);
    q("DELETE FROM route_instances WHERE id=:route",params);
    q("DELETE FROM loop_routes WHERE id=:generated",params);
    q("DELETE FROM inactive_member_recovery_messages WHERE user_id"&owners,params);
    q("DELETE FROM product_events WHERE user_id"&owners,params);
    q("DELETE FROM member_entitlements WHERE user_id"&owners,params);
    for(var table in ["waypoints","passengers","operators","contacts","vessels"])
      q("DELETE FROM "&table&" WHERE userId IN (:ownerText,:otherText)",params);
    q("DELETE FROM users WHERE userId"&owners,params);
  }
}
