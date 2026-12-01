component extends="testbox.system.BaseSpec" output="false" {
  function run() {
    describe("GPS-02 web publication and check-in delivery",function() {
      beforeEach(function(){variables.f=createTrip();variables.c=login(f);});
      afterEach(function(){removeTrips();});
      it("creates an opaque, retryable intent without a durable decision",function() {
        var b=body();var a=requestIntent(b);var again=requestIntent(b);
        expect(a.status).toBe(200);expect(again.body.publicationIntent).toBe(a.body.publicationIntent);
        expect(tally().receipts).toBe(0);expect(tally().periods).toBe(0);expect(state().confirmed).toBeFalse();
      });
      it("commits one GPS check-in, receipt, period and source and returns its exact response",function(){
        var b=withGPS(body());var first=send(b);
        expect(first.body.SUCCESS).toBeTrue(serializeJSON(first.body));expect(first.body.gpsDisposition).toBe("ACCEPTED");
        var before=tally();one(before,1);var retry=send(b);
        expect(retry.body).toBe(first.body);expect(tally()).toBe(before);
      });
      it("maintains the previous shared position when acquisition fails or the captain omits GPS",function(){
        var success=send(withGPS(body()));expect(success.body.SUCCESS).toBeTrue(serializeJSON(success.body));
        var next=body();requestIntent(next);expect(send(next).body.SUCCESS).toBeTrue();
        var s=tally();expect(s.events).toBe(2);expect(s.posts).toBe(2);expect(s.receipts).toBe(1);expect(s.periods).toBe(1);expect(s.sources).toBe(1);
      });
      it("does not use an altered intent or another operation's token",function(){
        var b=withGPS(body());var other=duplicate(b);other.webSubmissionId=uuid();
        expect(send(other).body.ERROR).toBe("PUBLICATION_INTENT_INVALID");
        b.publicationIntent=uuid();expect(send(b).body.ERROR).toBe("PUBLICATION_INTENT_INVALID");
        expect(tally().events).toBe(0);expect(tally().receipts).toBe(0);
      });
      it("rejects stale and unreasonable future fixes and rolls back all provisional consent",function(){
        var b=withGPS(body());b.location.capturedAtUtc=stamp(-8);
        expect(send(b).body.ERROR).toBe("CAPTURE_BEFORE_INTENT");b.location.capturedAtUtc=stamp(150);
        expect(send(b).body.ERROR).toBe("CAPTURE_IN_FUTURE");var s=tally();expect(s.periods+s.receipts+s.sources+s.events+s.posts).toBe(0);
      });
      it("invalidates an intent across Off and a subsequent On",function(){
        var b=withGPS(body());expect(choice(false).enabled).toBeFalse();
        expect(send(b).body.SUCCESS).toBeFalse();expect(choice(true).enabled).toBeTrue();
        expect(send(b).body.SUCCESS).toBeFalse();var s=tally();expect(s.receipts+s.sources+s.periods+s.events).toBe(0);
      });
      it("keeps an untagged private GPS check-in private after Off",function(){
        choice(false);var b=body();b.location={latitude=35.5,longitude=-75,capturedAtUtc=stamp()};expect(send(b).body.SUCCESS).toBeTrue();one(tally());
      });
      it("rejects conflicting payloads, another trip and another captain without touching their records",function(){
        var b=body();expect(send(b).body.SUCCESS).toBeTrue();var previous=tally();
        var conflict=duplicate(b);conflict.note="Different intentional report";expect(send(conflict).body.ERROR).toBe("SUBMISSION_PAYLOAD_CONFLICT");
        var other=createTrip();var otherClient=login(other);expect(send(b,otherClient).status).toBe(403);
        conflict.floatPlanId=other.planId;expect(send(conflict).status).toBe(403);expect(send(conflict,otherClient).status).toBe(403);
        expect(tally()).toBe(previous);
      });
      it("refuses a token issued to another captain or trip",function(){
        var b=withGPS(body());var other=createTrip();var otherClient=login(other);b.floatPlanId=other.planId;
        expect(send(b,otherClient).body.SUCCESS).toBeFalse();expect(tally().sources+tally().receipts).toBe(0);
      });
      it("creates two records for two distinct intentional check-ins",function(){
        var a=send(body());var b=send(body());expect(a.body.SUCCESS).toBeTrue();expect(b.body.SUCCESS).toBeTrue();
        expect(tally().events).toBe(2);expect(tally().posts).toBe(2);
      });
      it("rolls back a GPS receipt when a later monitoring operation fails; the same request can then succeed",function(){
        var b=withGPS(body());sql("UPDATE floatplan_monitoring SET is_monitoring_enabled=0 WHERE float_plan_id=:t",{t=f.planId});
        var failed=send(b);expect(failed.body.SUCCESS).toBeFalse();var s=tally();expect(s.events+s.posts+s.receipts+s.periods+s.sources).toBe(0);
        sql("UPDATE floatplan_monitoring SET is_monitoring_enabled=1 WHERE float_plan_id=:t",{t=f.planId});
        expect(send(b).body.SUCCESS).toBeTrue();one(tally(),1);
      });
      it("excludes a voided event without resurrecting it on retry",function(){
        var b=withGPS(body());var a=send(b);expect(a.body.SUCCESS).toBeTrue();
        sql("UPDATE floatplan_events SET voided_at_utc=UTC_TIMESTAMP() WHERE floatplan_id=:t AND event_type='CHECKIN_RECEIVED'",{t=f.planId});
        expect(new fpw.api.v1.FollowGpsSharingService().init().latestForInvite(f.stream,f.invite).hasLocation).toBeFalse();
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
      it("honors expiration and disclosure version at the server",function(){
        var s=new fpw.api.v1.FollowGpsSharingService().init();var b=body();
        var d={operationId=b.webSubmissionId,webSubmissionId=b.webSubmissionId,status=b.status,
          purpose="manual",expectedRevision=0,publishAccepted=true,disclosureVersion=state().disclosureVersion};
        var ack=s.decide(f.userId,f.planId,0,"confirmPublication",d,true);
        expect(ack.SUCCESS).toBeTrue();
        lock scope="session" type="exclusive" timeout="5" {session.followGpsWebIntents[b.webSubmissionId].expiresAt=0;}
        expect(s.finalizeWebIntent(f.userId,f.planId,b.webSubmissionId,b.status,ack.publicationIntent,stamp()).error).toBe("PUBLICATION_INTENT_EXPIRED");
        d.disclosureVersion="outdated";expect(s.decide(f.userId,f.planId,0,"confirmPublication",d,true).SUCCESS).toBeFalse();
        expect(tally().receipts+tally().periods).toBe(0);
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
      it("does not admit a pending fix after invite eligibility changes",function(){
        var b=withGPS(body());sql("UPDATE voyage_streams SET privacy_mode='public' WHERE id=:id",{id=f.stream});
        expect(send(b).body.SUCCESS).toBeFalse();expect(tally().sources+tally().receipts+tally().events).toBe(0);
      });

      it("performs owner-scoped receipt lookup without reapplying or accepting a conflicting body",function(){
        var b=body();var lookup={floatPlanId=b.floatPlanId,webSubmissionId=b.webSubmissionId,reconcileOnly=true};
        expect(send(lookup).body.ERROR).toBe("WEB_CHECKIN_NOT_RECEIVED");var first=send(b);
        expect(first.body.SUCCESS).toBeTrue();var before=tally();expect(send(lookup).body).toBe(first.body);
        var other=createTrip();expect(send(lookup,login(other)).status).toBe(403);
        lookup.status="Delayed";expect(send(lookup).status).toBe(400);expect(tally()).toBe(before);
      });
      it("requires a stable ID for all five web status actions and blocks period-only publication",function(){
        for(var kind in ["On Track","Delayed","Changed Plan","Assistance Needed","Secure for the Night"]){
          var b=body(kind);structDelete(b,"webSubmissionId");expect(send(b).status).toBe(400);
        }
        var b=body();b.sharingPeriodId=uuid();expect(send(b).status).toBe(400);expect(tally().events).toBe(0);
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
    sql("UPDATE floatplans SET departureTime=UTC_TIMESTAMP()-INTERVAL 1 HOUR,departureTimeUTC=UTC_TIMESTAMP()-INTERVAL 1 HOUR,returnTime=UTC_TIMESTAMP()+INTERVAL 1 DAY,dailyStartLocalTime='08:00:00',departureTZ='UTC',departTimezone='UTC',route_day_number=1,returnTimeUTC=UTC_TIMESTAMP()+INTERVAL 1 DAY WHERE floatPlanId=:id",{id=f.planId});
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
  private struct function state() {return new fpw.api.v1.FollowGpsSharingService().init().getState(f.userId,f.planId);}
  private struct function body(string kind="On Track"){return {floatPlanId=f.planId,status=arguments.kind,webSubmissionId=uuid()};}
  private struct function requestIntent(required struct b) {
    return callHttp(c,"tripGpsSharing.cfc?method=handle&action=confirmPublication","POST",
      {floatPlanId=b.floatPlanId,status=b.status,webSubmissionId=b.webSubmissionId,operationId=b.webSubmissionId,
       expectedRevision=state().revision,purpose="manual",disclosureVersion=state().disclosureVersion,publishAccepted=true,csrfToken=c.csrf});
  }
  private struct function withGPS(required struct b) {
    var answer=requestIntent(b);expect(answer.status).toBe(200,serializeJSON(answer.body));
    b.publicationIntent=answer.body.publicationIntent;
    b.location={source="ACTIVE_CRUISE_WEB",latitude=36.5,longitude=-75.5,accuracyMeters=14,capturedAtUtc=stamp()};
    return b;
  }
  private struct function send(required struct b,struct client=c) {
    return callHttp(arguments.client,"floatplan.cfc?method=handle&action=checkin","POST",b,{"X-CSRF-Token"=arguments.client.csrf});
  }
  private struct function choice(required boolean on) {
    return callHttp(c,"tripGpsSharing.cfc?method=handle&action=setPreference","POST",{floatPlanId=f.planId,
      operationId=uuid(),expectedRevision=state().revision,enabled=arguments.on,csrfToken=c.csrf}).body;
  }
  private struct function tally() {
    var q=sql("SELECT
      (SELECT COUNT(*) FROM floatplan_events WHERE floatplan_id=:t AND event_type='CHECKIN_RECEIVED') events,
      (SELECT COUNT(*) FROM voyage_posts WHERE stream_id=:s AND event_type='checkin') posts,
      (SELECT COUNT(*) FROM follow_gps_position_sources x JOIN follow_gps_sharing_periods p ON p.id=x.period_id WHERE p.floatplan_id=:t) sources,
      (SELECT COUNT(*) FROM follow_gps_consent_receipts WHERE floatplan_id=:t AND decision='PUBLISH') receipts,
      (SELECT COUNT(*) FROM follow_gps_sharing_periods WHERE floatplan_id=:t) periods,
      (SELECT CONCAT_WS('|',monitor_state,last_checkin_at,expected_checkin_at,grace_expires_at) FROM floatplan_monitoring WHERE float_plan_id=:t) monitor,
      (SELECT COUNT(*) FROM floatplan_monitor_events WHERE float_plan_id=:t AND event_type='CHECKIN_RECEIVED') monitorEvents,
      (SELECT overnight_pause_minutes_total FROM floatplans WHERE floatPlanId=:t) pauseMinutes,
      (SELECT COALESCE(SUM(attemptCount),0) FROM floatplan_alert_history WHERE floatPlanId=:t AND alertType='ASSISTANCE_NEEDED') alerts",
       {t=f.planId,s=f.stream});
    return {events=val(q.events[1]),posts=val(q.posts[1]),sources=val(q.sources[1]),receipts=val(q.receipts[1]),
      periods=val(q.periods[1]),monitorEvents=val(q.monitorEvents[1]),monitor=q.monitor[1],pauseMinutes=val(q.pauseMinutes[1]),alerts=val(q.alerts[1])};
  }
  private void function one(required struct snap,numeric gps=0) {
    expect(snap.events).toBe(1);expect(snap.monitorEvents).toBe(1);expect(snap.posts).toBe(1);expect(snap.sources).toBe(gps);
    expect(snap.receipts).toBe(gps);expect(snap.periods).toBe(gps);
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
