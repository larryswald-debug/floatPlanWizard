component extends="testbox.system.BaseSpec" output="false" {
  function run() {
    describe("Web check-in delivery and location",function() {
      beforeEach(function(){variables.f=createTrip();variables.c=login(f);});
      afterEach(function(){removeTrips();});
      it("commits one GPS check-in, canonical receipt and position and returns its exact response",function(){
        var b=withGPS(body());var first=send(b);
        expect(first.body.SUCCESS).toBeTrue(serializeJSON(first.body));expect(first.body.gpsDisposition).toBe("ACCEPTED");
        var before=tally();one(before,1);var retry=send(b);
        expect(retry.body).toBe(first.body);expect(tally()).toBe(before);
      });
      it("maintains the previous shared position when acquisition fails or the captain omits GPS",function(){
        var success=send(withGPS(body()));expect(success.body.SUCCESS).toBeTrue(serializeJSON(success.body));
        var next=body();expect(send(next).body.SUCCESS).toBeTrue();
        var s=tally();expect(s.events).toBe(2);expect(s.posts).toBe(2);expect(s.gpsEvents).toBe(1);
      });
      it("records an otherwise valid status when a location is unavailable or out of range",function(){
        var b=withGPS(body()); b.location.longitude=181;
        expect(send(b).body.SUCCESS).toBeTrue(); one(tally());
      });
      it("retains the original web report and GPS timestamps through a delayed retry",function(){
        var b=withGPS(body());b.offlineCreatedAtUtc="2026-03-07T05:12:01.123-05:00";
        b.location.capturedAtUtc="2026-03-07T05:12:04.456-05:00";
        var first=send(b);expect(first.body.SUCCESS).toBeTrue();expect(send(b).body).toBe(first.body);
        var stored=sql("SELECT payload_json FROM floatplan_events WHERE idempotency_key=:key",{key="fpw:web-checkin:" & b.webSubmissionId});
        var payload=deserializeJSON(stored.payload_json[1]);expect(payload.reported_at_utc).toBe("2026-03-07T10:12:01.123Z");
        expect(payload.location.capturedAtUtc).toBe("2026-03-07T10:12:04.456Z");
      });
      it("rejects conflicting payloads, another trip and another captain without touching their records",function(){
        var b=body();expect(send(b).body.SUCCESS).toBeTrue();var previous=tally();
        var conflict=duplicate(b);conflict.note="Different intentional report";expect(send(conflict).body.ERROR).toBe("SUBMISSION_PAYLOAD_CONFLICT");
        var other=createTrip();var otherClient=login(other);expect(send(b,otherClient).status).toBe(403);
        conflict.floatPlanId=other.planId;expect(send(conflict).status).toBe(403);expect(send(conflict,otherClient).status).toBe(403);
        expect(tally()).toBe(previous);
      });
      it("creates two records for two distinct intentional check-ins",function(){
        var a=send(body());var b=send(body());expect(a.body.SUCCESS).toBeTrue();expect(b.body.SUCCESS).toBeTrue();
        expect(tally().events).toBe(2);expect(tally().posts).toBe(2);
      });
      it("rolls back a GPS receipt when a later monitoring operation fails; the same request can then succeed",function(){
        var b=withGPS(body());sql("UPDATE floatplan_monitoring SET is_monitoring_enabled=0 WHERE float_plan_id=:t",{t=f.planId});
        var failed=send(b);expect(failed.body.SUCCESS).toBeFalse();var s=tally();expect(s.events+s.posts+s.gpsEvents).toBe(0);
        sql("UPDATE floatplan_monitoring SET is_monitoring_enabled=1 WHERE float_plan_id=:t",{t=f.planId});
        expect(send(b).body.SUCCESS).toBeTrue();one(tally(),1);
      });
      it("excludes a voided event without resurrecting it on retry",function(){
        var b=withGPS(body());var a=send(b);expect(a.body.SUCCESS).toBeTrue();
        sql("UPDATE floatplan_events SET voided_at_utc=UTC_TIMESTAMP() WHERE floatplan_id=:t AND event_type='CHECKIN_RECEIVED'",{t=f.planId});
        expect(new fpw.api.v1.FollowGpsSharingService().init().forInvite(f.stream,f.invite).hasLocation).toBeFalse();
        expect(send(b).body).toBe(a.body);one(tally(),1);
      });
      it("reconciles an already committed operation after the trip closes",function(){
        var b=body();var a=send(b);expect(a.body.SUCCESS).toBeTrue();var old=tally();
        sql("UPDATE floatplans SET status='CLOSED' WHERE floatPlanId=:t",{t=f.planId});
        expect(send(b).body).toBe(a.body);expect(send(body()).body.SUCCESS).toBeFalse();expect(tally()).toBe(old);
      });
      it("requires the authenticated CSRF token and a valid origin",function(){
        var b=body();var path="floatplan.cfc?method=handle&action=checkin";
        expect(callHttp(c,path,"POST",b).status).toBe(403);
        expect(callHttp(c,path,"POST",b,{"Origin"="https://example.invalid","X-CSRF-Token"=c.csrf}).status).toBe(403);expect(tally().events).toBe(0);
      });
      it("preserves delay and overnight monitoring effects on a repeated request",function(){
        for (var kind in ["Delayed","Secure for the Night"]) {
          var b=body(kind);var a=send(b);expect(a.body.SUCCESS).toBeTrue(serializeJSON(a.body));
          var old=tally();expect(send(b).body).toBe(a.body);expect(tally()).toBe(old);
        }
      });
      it("deduplicates simultaneous GPS deliveries, monitoring and captain activity",function(){
        var b=withGPS(body());var names=[];var synchronization=createObject("java","java.util.concurrent.CountDownLatch").init(2);
        for(var i=1;i<=2;i++){
          var name="webcheck_"&replace(uuid(),"-","","all");arrayAppend(names,name);
          thread name=name action="run" payload=duplicate(b) client=duplicate(c) barrier=synchronization {
            attributes.barrier.countDown();attributes.barrier.await(5,createObject("java","java.util.concurrent.TimeUnit").SECONDS);
            thread.outcome=send(attributes.payload,attributes.client);
          }
        }
        thread action="join" name=arrayToList(names) timeout=30000;
        var first=cfthread[names[1]].outcome.body;var second=cfthread[names[2]].outcome.body;
        expect(first.SUCCESS).toBeTrue(serializeJSON(first));expect(second).toBe(first);one(tally(),1);
      });
      it("dispatches assistance once and retains the original alert acknowledgement after a lost response",function(){
        var b=body("Assistance Needed");var a=send(b);expect(a.body.SUCCESS).toBeTrue(serializeJSON(a.body));
        expect(a.body.notificationStatus).toBe("SUBMITTED",serializeJSON(a.body));var after=tally();one(after);
        expect(after.alerts).toBe(1);expect(send(b).body).toBe(a.body);expect(tally()).toBe(after);
      });
      it("holds an ambiguous assistance handoff through a retry",function(){
        var b=body("Assistance Needed");var a=send(b);expect(a.body.SUCCESS).toBeTrue();
        sql("UPDATE floatplan_events SET payload_json=JSON_SET(payload_json,'$.web_receipt.notification','HANDOFF_UNCONFIRMED',
           '$.web_receipt.result.notificationStatus','HANDOFF_UNCONFIRMED','$.web_receipt.claimTime',0) WHERE idempotency_key=:k",
           {k="fpw:web-checkin:"&b.webSubmissionId});
        var before=tally();expect(send(b).body.notificationStatus).toBe("HANDOFF_UNCONFIRMED");expect(tally()).toBe(before);
      });

      it("performs owner-scoped receipt lookup without reapplying or accepting a conflicting body",function(){
        var b=body();var lookup={floatPlanId=b.floatPlanId,webSubmissionId=b.webSubmissionId,reconcileOnly=true};
        expect(send(lookup).body.ERROR).toBe("WEB_CHECKIN_NOT_RECEIVED");var first=send(b);
        expect(first.body.SUCCESS).toBeTrue();var before=tally();expect(send(lookup).body).toBe(first.body);
        var other=createTrip();expect(send(lookup,login(other)).status).toBe(403);
        lookup.status="Delayed";expect(send(lookup).status).toBe(400);expect(tally()).toBe(before);
      });
      it("orders two reports when writing the first check-in spans a clock-second boundary",function(){
        var first=body();
        first.offlineCreatedAtUtc=createObject("java","java.time.Instant").now().minusSeconds(15).toString();
        var accepted=send(first).body;
        expect(accepted.SUCCESS).toBeTrue();
        expect(accepted.historyOnly ?: false).toBeFalse();
        // Model the plan write occurring one second before the monitoring write for this same submission.
        var args={plan=f.planId,key="fpw:web-checkin:" & first.webSubmissionId};
        sql("UPDATE floatplan_events e JOIN floatplan_monitoring m ON m.float_plan_id=e.floatplan_id
             SET e.occurred_at_utc=m.last_checkin_at - INTERVAL 1 SECOND
             WHERE e.floatplan_id=:plan AND e.idempotency_key=:key",args);
        var second=body("Changed Plan");
        second.offlineCreatedAtUtc=sql("SELECT DATE_FORMAT(last_checkin_at,'%Y-%m-%dT%H:%i:%sZ') reported
             FROM floatplan_monitoring WHERE float_plan_id=:plan",args).reported[1];
        var next=send(second).body;
        expect(next.SUCCESS).toBeTrue();
        expect(next.historyOnly ?: false).toBeFalse("The original reported times establish the order.");
        expect(sql("SELECT last_checkin_status FROM floatplan_monitoring WHERE float_plan_id=:plan",args).last_checkin_status[1]).toBe("CHANGED_PLAN");
      });

      it("requires a stable ID for all five web status actions",function(){
        for(var kind in ["On Track","Delayed","Changed Plan","Assistance Needed","Secure for the Night"]){
          var b=body(kind);structDelete(b,"webSubmissionId");expect(send(b).status).toBe(400);
        }
        var padded=body("  On Track  ");var missingId=duplicate(padded);structDelete(missingId,"webSubmissionId");
        expect(send(missingId).status).toBe(400);
        var first=send(padded);expect(first.body.SUCCESS).toBeTrue();
        var normalized=duplicate(padded);normalized.status="On Track";
        expect(send(normalized).body).toBe(first.body);one(tally());
      });
    });
  }
  public struct function createTrip() {
    if (createObject("java","java.lang.System").getenv("FPW_GPS01_ISOLATED")!="true") throw(message="Isolated GPS stack required");
    if (!structKeyExists(variables,"fix")) {
      variables.fix=new fpw.tests.specs.CompanionTrackingSpec();
      makePublic(fix,"createFixture","createTrip");makePublic(fix,"cleanupFixtures","removeTrips");
      variables.trips=[];
    }
    var f=fix.createTrip();arrayAppend(trips,f);
    sql("UPDATE floatplan_monitoring SET is_monitoring_enabled=1,monitor_state='ACTIVE' WHERE float_plan_id=:id",{id=f.planId});
    sql("UPDATE floatplans SET activatedAt=UTC_TIMESTAMP()-INTERVAL 2 HOUR,departureTime=UTC_TIMESTAMP()-INTERVAL 1 HOUR,departureTimeUTC=UTC_TIMESTAMP()-INTERVAL 1 HOUR,returnTime=UTC_TIMESTAMP()+INTERVAL 1 DAY,dailyStartLocalTime='08:00:00',departureTZ='UTC',departTimezone='UTC',route_day_number=1,returnTimeUTC=UTC_TIMESTAMP()+INTERVAL 1 DAY WHERE floatPlanId=:id",{id=f.planId});
    sql("UPDATE route_instances SET status='ACTIVE',started_at=UTC_TIMESTAMP()-INTERVAL 1 HOUR WHERE id=:r",{r=f.routeId});
    sql("INSERT INTO route_instance_legs(route_instance_id,leg_order,start_name,end_name,base_dist_nm,lock_count) VALUES(:r,1,'Test marina','Test anchorage',5,0)",{r=f.routeId});
    sql("INSERT INTO route_instance_leg_progress(user_id,route_instance_id,leg_order,status,leg_started_at) VALUES(:u,:r,1,'STARTED',UTC_TIMESTAMP()-INTERVAL 1 HOUR)",{u=f.userId,r=f.routeId});
    f.invite=uuid();
    sql("INSERT INTO voyage_streams(floatplan_id,owner_user_id,slug,share_token,privacy_mode) VALUES(:t,:u,:s,:i,'invite')",{t=f.planId,u=f.userId,s=f.marker,i=f.invite});
    f.stream=sql("SELECT id FROM voyage_streams WHERE slug=:s",{s=f.marker}).id[1];
    f.password=uuid();
    sql("UPDATE users SET password=:p WHERE userId=:u",{p=new fpw.api.v1.PasswordHashService().init().hashPassword(f.password),u=f.userId});
    return f;
  }

  public void function removeTrips() {
    for (var f in variables.trips) {
      sql("DELETE FROM voyage_posts WHERE stream_id=:s",{s=f.stream});
      sql("DELETE FROM voyage_streams WHERE id=:s",{s=f.stream});
      sql("DELETE FROM route_instance_leg_progress WHERE route_instance_id=:r",{r=f.routeId});
      sql("DELETE FROM route_instance_legs WHERE route_instance_id=:r",{r=f.routeId});
      sql("DELETE FROM floatplan_alert_history WHERE floatPlanId=:p",{p=f.planId});
    }
    variables.fix.removeTrips();structDelete(variables,"fix");
  }
  private struct function login(required struct f) {
    var c={cookies={}};
    var b=callHttp(c,"auth.cfc?method=bootstrap").body;
    var auth=callHttp(c,"auth.cfc?method=handle","POST",{action="login",email=f.email,password=f.password,csrfToken=b.CSRF_TOKEN});
    expect(auth.body.AUTH).toBeTrue();c.csrf=auth.body.CSRF_TOKEN;return c;
  }
  private struct function body(string kind="On Track"){return {floatPlanId=f.planId,status=arguments.kind,offlineCreatedAtUtc=createObject("java","java.time.Instant").now().toString(),webSubmissionId=uuid()};}
  private struct function withGPS(required struct b) {
    b.location={source="ACTIVE_CRUISE_WEB",latitude=36.5,longitude=-75.5,accuracyMeters=14,capturedAtUtc=stamp()};
    return b;
  }
  private struct function send(required struct b,struct client=c) {
    return callHttp(arguments.client,"floatplan.cfc?method=handle&action=checkin","POST",b,{"X-CSRF-Token"=arguments.client.csrf});
  }
  private struct function tally() {
    var q=sql("SELECT
      (SELECT COUNT(*) FROM floatplan_events WHERE floatplan_id=:t AND event_type='CHECKIN_RECEIVED') events,
      (SELECT COUNT(*) FROM voyage_posts WHERE stream_id=:s AND event_type='checkin') posts,
      (SELECT COUNT(*) FROM floatplan_events WHERE floatplan_id=:t AND event_type='CHECKIN_RECEIVED'
        AND COALESCE(JSON_EXTRACT(payload_json,'$.location.latitude'),JSON_EXTRACT(payload_json,'$.LOCATION.latitude')) IS NOT NULL) gpsEvents,
      (SELECT CONCAT_WS('|',monitor_state,last_checkin_at,expected_checkin_at,grace_expires_at) FROM floatplan_monitoring WHERE float_plan_id=:t) monitor,
      (SELECT COUNT(*) FROM floatplan_monitor_events WHERE float_plan_id=:t AND event_type='CHECKIN_RECEIVED') monitorEvents,
      (SELECT overnight_pause_minutes_total FROM floatplans WHERE floatPlanId=:t) pauseMinutes,
      (SELECT COALESCE(SUM(attemptCount),0) FROM floatplan_alert_history WHERE floatPlanId=:t AND alertType='ASSISTANCE_NEEDED') alerts",
       {t=f.planId,s=f.stream});
    return {events=val(q.events[1]),posts=val(q.posts[1]),gpsEvents=val(q.gpsEvents[1]),monitorEvents=val(q.monitorEvents[1]),monitor=q.monitor[1],pauseMinutes=val(q.pauseMinutes[1]),alerts=val(q.alerts[1])};
  }
  private void function one(required struct snap,numeric gps=0) {
    expect(snap.events).toBe(1);expect(snap.monitorEvents).toBe(1);expect(snap.posts).toBe(1);expect(snap.gpsEvents).toBe(gps);
  }

  private struct function callHttp(required struct client,required string path,string method="GET",struct body={},struct headers={}) {
    var endpointUrl="http://127.0.0.1:8500/fpw/api/v1/" & arguments.path;
    var resp={};
    cfhttp(url=endpointUrl,method=arguments.method,timeout=15,result="local.resp",redirect=false) {
      for (var name in arguments.client.cookies) cfhttpparam(type="cookie",name=name,value=arguments.client.cookies[name]);
      for (var key in arguments.headers) cfhttpparam(type="header",name=key,value=arguments.headers[key]);
      if (arguments.method=="POST") {
        cfhttpparam(type="header",name="Content-Type",value="application/json");
        cfhttpparam(type="body",value=serializeJSON(arguments.body));
      }
    }
    if (structKeyExists(resp.responseHeader,"Set-Cookie")) {
      var setCookies=resp.responseHeader["Set-Cookie"];
      if (isStruct(setCookies)) setCookies=structValueArray(setCookies);
      else if (!isArray(setCookies)) setCookies=[setCookies];
      for (var lineValue in setCookies) {
        var pair=listFirst(lineValue,";");var divider=find("=",pair);
        if (divider>1) arguments.client.cookies[left(pair,divider-1)]=mid(pair,divider+1,len(pair));
      }
    }
    return {status=val(resp.statusCode),cache=resp.responseHeader["Cache-Control"] ?: "",body=isJSON(resp.fileContent) ? deserializeJSON(resp.fileContent) : {}};
  }
  private any function sql(required string statement,struct args={}) { return queryExecute(arguments.statement,arguments.args,{datasource="fpw"}); }
  private string function uuid() { return lCase(createObject("java","java.util.UUID").randomUUID().toString()); }
  private string function stamp(numeric offset=0) {
    var raw=sql("SELECT DATE_FORMAT(TIMESTAMPADD(SECOND,:delta,UTC_TIMESTAMP(3)),'%Y-%m-%dT%H:%i:%s.%fZ') v",{delta=arguments.offset}).v[1];
    return left(raw,23)&"Z";
  }
}
