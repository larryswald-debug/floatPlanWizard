component extends="testbox.system.BaseSpec" output="false" {
  function run() {
    describe("Check-in positions on invited Follow and captain Monitoring",function() {
      beforeEach(function() {
        variables.helper=new fpw.tests.specs.WebCheckinSubmissionSpec();
        makePublic(helper,"login","loginCaptain");
        makePublic(helper,"callHttp","requestJson");
        variables.f=helper.createTrip();
        // The shared fixture seeds an earlier status-only Companion report.
        db("DELETE FROM floatplan_companion_events WHERE user_id=:u AND floatplan_id=:p AND mobile_submission_id=:marker",
          {u=f.userId,p=f.planId,marker=f.marker});
        variables.captain=helper.loginCaptain(f);
        variables.follow=new fpw.api.v1.FollowGpsSharingService().init();
        variables.voyage=new fpw.api.v1.voyage();
        makePublic(voyage,"buildFollowTrackLog","logForTest");
        variables.monitor=new fpw.api.v1.MonitoringConsoleViewModelService().init("fpw");
        makePublic(monitor,"loadGpsHistory","historyForTest");
      });
      afterEach(function(){helper.removeTrips();});

      for (var path in ["website","paired","session"]) {
        it(title="matches every status to its own GPS in the Track Log and Monitoring via " & path, body=function(data) {
          var kinds=["On Track","Delayed","Changed Plan","Assistance Needed","Secure for the Night"];
          var expected=[];
          for (var i=1;i<=arrayLen(kinds);i++) {
            var b=checkin(kinds[i],data.path);
            b.location=point(i==1 ? 0 : i, i==2 ? 0 : -i);
            var result=send(data.path,b);
            expect(result.body.SUCCESS).toBeTrue(serializeJSON(result.body));
            var latest=follow.forInvite(f.stream,f.invite,true);
            expect(latest.hasLocation).toBeTrue(); expect(latest.latitude).toBe(b.location.latitude); expect(latest.longitude).toBe(b.location.longitude);
            var log=readLog(f.invite);
            expect(log.gpsCount).toBe(i); expect(log.entries[1].statusLabel).toBe(kinds[i]);
            expect(log.entries[1].latitude).toBe(b.location.latitude); expect(log.entries[1].longitude).toBe(b.location.longitude);
            arrayPrepend(expected,b.location);
            for (var n=1;n<=arrayLen(expected);n++) {
              expect(log.entries[n].latitude).toBe(expected[n].latitude);
              expect(latest.entries[log.entries[n].key].longitude).toBe(expected[n].longitude);
            }
            var history=monitor.historyForTest(f.userId,f.planId,"UTC");
            var found=false;
            for (var item in history) if(item.hasGps && item.latitude==b.location.latitude && item.longitude==b.location.longitude) found=true;
            expect(found).toBeTrue("Monitoring must contain the acquired point.");
            expect(arrayLen(history)).toBe(i,"Each physical check-in must appear once in Monitoring.");
          }
        },data={path=path});
      }

      it("keeps an older offline report and its original GPS on its own row after sync and retry",function(){
        var newer=checkin("On Track","website"); newer.location=point(32,-72);
        expect(send("website",newer).body.SUCCESS).toBeTrue();
        var offline=checkin("Delayed","paired");
        offline.offlineCreatedAtUtc="2026-06-03T05:20:00.123Z";
        offline.location=point(0,0);offline.location.capturedAtUtc="2026-06-03T01:19:59.876-04:00";
        var result=send("paired",offline).body;expect(result.SUCCESS).toBeTrue(serializeJSON(result));
        expect(send("paired",offline).body.duplicate).toBeTrue();
        var log=readLog(f.invite); expect(log.count).toBe(2);
        var row=log.entries[2];expect(row.statusLabel).toBe("Delayed");expect(row.hasGps).toBeTrue();
        expect(row.latitude).toBe(0);expect(row.longitude).toBe(0);expect(row.occurredAtUtc).toBe(offline.offlineCreatedAtUtc);
        var history=monitor.historyForTest(f.userId,f.planId,"UTC");
        var item=history[history[1].sourceCode=="COMPANION_APP" ? 1 : 2];
        expect(item.checkinAtUtc).toBe(offline.offlineCreatedAtUtc);
        expect(item.capturedAtUtc).toBe("2026-06-03T05:19:59.876Z");
        var position=follow.forInvite(f.stream,f.invite);expect(position.latitude).toBe(32);
        var payload=db("SELECT payload_json FROM floatplan_events WHERE floatplan_id=:t AND JSON_EXTRACT(payload_json,'$.companion_event_id') IS NOT NULL",{t=f.planId});
        expect(deserializeJSON(payload.payload_json[1]).gps_captured_at_utc).toBe("2026-06-03T05:19:59.876Z");
      });

      it("keeps a current GPS fix on an unordered report out of the latest position",function(){
        var first=checkin("On Track","paired");
        first.location=point(32,-72);
        var current=send("paired",first).body;
        expect(current.SUCCESS).toBeTrue();
        expect(current.historyOnly ?: false).toBeFalse();
        var unknown=checkin("Assistance Needed","paired");
        structDelete(unknown,"offlineCreatedAtUtc");
        unknown.location=point(40,-75);
        var historical=send("paired",unknown).body;
        expect(historical.SUCCESS).toBeTrue();
        expect(historical.historyOnly).toBeTrue();
        expect(historical.companion.monitoring.lastCheckinLocation.latitude).toBe(32);
        expect(send("paired",unknown).body.duplicate).toBeTrue();
        var map=follow.forInvite(f.stream,f.invite,true);
        expect(map.latitude).toBe(32);
        expect(structCount(map.entries)).toBe(2);
        var history=monitor.historyForTest(f.userId,f.planId,"UTC");
        makePublic(monitor,"findLatestGpsHistoryLocation","latestPointForTest");
        expect(monitor.latestPointForTest(history).latitude).toBe(32);
        expect(db("SELECT COUNT(*) n FROM floatplan_alert_history WHERE floatPlanId=:plan",{plan=f.planId}).n[1]).toBe(0);
      });

      it("accepts omitted and unusable fixes without borrowing another entry's GPS",function(){
        var good=checkin("On Track","website");good.location=point(14,-73);expect(send("website",good).body.SUCCESS).toBeTrue();
        for(var path in ["website","paired","session"]) {
          var plain=checkin("On Track",path);expect(send(path,plain).body.SUCCESS).toBeTrue();
          var invalid=checkin("On Track",path);invalid.location=point(99,-10);expect(send(path,invalid).body.SUCCESS).toBeTrue();
        }
        var log=readLog(f.invite);expect(log.count).toBe(7);expect(log.gpsCount).toBe(1);
        for(var i=1;i<=6;i++) {expect(log.entries[i].hasGps).toBeFalse();expect(log.entries[i].coordinateLabel).toBe("");}
        expect(follow.forInvite(f.stream,f.invite).latitude).toBe(14);
      });

      it("requires the current case-sensitive invitation for every position and both read paths",function(){
        var b=checkin("On Track","paired");b.location=point(18.251,-65.731);expect(send("paired",b).body.SUCCESS).toBeTrue();
        var publicClient={cookies={}};
        var route="followGps.cfc?method=latest";
        var result=helper.requestJson(publicClient,route,"POST",{streamId=f.stream,invite=f.invite,includeEntries=true});
        expect(result.cache).toBe("private, no-store");expect(result.body.hasLocation).toBeTrue();
        expect(helper.requestJson(publicClient,route).status).toBe(405);
        for(var invalid in ["",uCase(f.invite),uuid()]) {
          var denied=follow.forInvite(f.stream,invalid,true);expect(denied.hasLocation).toBeFalse();expect(structCount(denied.entries)).toBe(0);
          expect(readLog(invalid).gpsCount).toBe(0);
        }
        for(var mode in ["public","password"]) {
          db("UPDATE voyage_streams SET privacy_mode=:mode WHERE id=:id",{mode=mode,id=f.stream});
          expect(follow.forInvite(f.stream,f.invite).hasLocation).toBeFalse();expect(readLog(f.invite).gpsCount).toBe(0);
        }
        db("UPDATE voyage_streams SET privacy_mode='invite',share_token=:token WHERE id=:id",{token=uuid(),id=f.stream});
        expect(follow.forInvite(f.stream,f.invite).hasLocation).toBeFalse();expect(readLog(f.invite).gpsCount).toBe(0);
      });

      it("excludes background samples, failed mobile events, voided check-ins and closed trips",function(){
        var tracking=new fpw.api.v1.CompanionTrackingService().init("fpw");
        var auth={SUCCESS=true,userId=f.userId,companionDeviceId=f.deviceId};
        var started=tracking.handle("start",auth,{clientSessionId=uuid(),floatPlanId=f.planId,routeInstanceId=f.routeId,consentVersion="2026-10-08-v1"});
        expect(started.SUCCESS).toBeTrue(serializeJSON(started));
        var sample=point(42,-62); sample.clientSampleId=uuid();
        var batch=tracking.handle("batch",auth,{trackingSessionId=started.trackingSessionId,batchId=uuid(),samples=[sample]});
        expect(batch.SUCCESS).toBeTrue(serializeJSON(batch));expect(follow.forInvite(f.stream,f.invite).hasLocation).toBeFalse();
        var b=checkin("On Track","paired");b.location=point(21,-70);
        var r=send("paired",b).body;expect(r.SUCCESS).toBeTrue();
        db("UPDATE floatplan_companion_events SET process_status='FAILED' WHERE id=:id",{id=r.eventId});
        expect(readLog(f.invite).gpsCount).toBe(0);expect(follow.forInvite(f.stream,f.invite).hasLocation).toBeFalse();
        var web=checkin("On Track","website");web.location=point(24,-73);expect(send("website",web).body.SUCCESS).toBeTrue();
        db("UPDATE floatplan_events SET voided_at_utc=UTC_TIMESTAMP() WHERE idempotency_key=:k",{k="fpw:web-checkin:" & web.webSubmissionId});
        expect(follow.forInvite(f.stream,f.invite).hasLocation).toBeFalse();
        db("UPDATE floatplans SET status='CLOSED' WHERE floatPlanId=:id",{id=f.planId});
        expect(follow.forInvite(f.stream,f.invite,true).hasLocation).toBeFalse();
      });
    });
  }

  private struct function readLog(required string token){
    var q=db("SELECT id,owner_user_id,floatplan_id,share_token,privacy_mode FROM voyage_streams WHERE id=:id",{id=f.stream});
    return voyage.logForTest(queryGetRow(q,1),"UTC",arguments.token);
  }
  private struct function point(required numeric lat, required numeric lon){
    return {latitude=arguments.lat,longitude=arguments.lon,accuracyMeters=9,capturedAtUtc=createObject("java","java.time.Instant").now().toString()};
  }
  private struct function checkin(required string kind,required string path){
    var b={status=arguments.kind,floatPlanId=f.planId,offlineCreatedAtUtc=createObject("java","java.time.Instant").now().toString()};
    if(arguments.path=="website") b.webSubmissionId=uuid();else b.mobileSubmissionId="fpw-mobile-" & uuid();
    return b;
  }
  private struct function send(required string path,required struct b){
    if(arguments.path=="website") return helper.requestJson(captain,"floatplan.cfc?method=handle&action=checkin","POST",b,{"X-CSRF-Token"=captain.csrf});
    var bearer=arguments.path=="paired";
    return helper.requestJson(bearer ? {cookies={}} : captain,"companion.cfc?method=handle&action=checkin","POST",b,
      bearer ? {"Authorization"="Bearer " & f.token} : {"X-CSRF-Token"=captain.csrf});
  }
  private any function db(required string statement,struct params={}){
    return queryExecute(arguments.statement,arguments.params,{datasource="fpw"});
  }
  private string function uuid(){return lCase(createObject("java","java.util.UUID").randomUUID().toString());}
}
