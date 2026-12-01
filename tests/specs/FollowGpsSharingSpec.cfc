component extends="testbox.system.BaseSpec" output="false" {
  function run() {
    describe("GPS-01 captain consent and capture authorization",function() {
      beforeEach(function() {
        if (createObject("java","java.lang.System").getenv("FPW_GPS01_ISOLATED")!="true") throw(message="Isolated GPS test stack required");
        variables.fixtures=new fpw.tests.specs.CompanionTrackingSpec();
        makePublic(fixtures,"createFixture","createTrip");
        makePublic(fixtures,"cleanupFixtures","removeTrips");
        makePublic(fixtures,"createDevice","pairDevice");
        makePublic(fixtures,"snapshot","operationalSnapshot");
        variables.f=fixtures.createTrip();
        sql("UPDATE floatplan_monitoring SET is_monitoring_enabled=1,monitor_state='ACTIVE' WHERE user_id=:uid AND float_plan_id=:fid",{uid=f.userId,fid=f.planId});
        sql("UPDATE floatplans SET departureTZ='America/New_York',departTimezone='America/New_York',route_day_number=1,returnTimeUTC=UTC_TIMESTAMP()+INTERVAL 1 DAY WHERE floatPlanId=:id",{id=f.planId});
        sql("UPDATE route_instances SET status='ACTIVE',started_at=UTC_TIMESTAMP()-INTERVAL 1 MINUTE WHERE id=:id",{id=f.routeId});
        sql("INSERT INTO route_instance_legs(route_instance_id,leg_order,start_name,end_name,base_dist_nm,lock_count) VALUES(:r,1,'Test marina','Test anchorage',5,0)",{r=f.routeId});
        sql("INSERT INTO route_instance_leg_progress(user_id,route_instance_id,leg_order,status,leg_started_at) VALUES(:u,:r,1,'STARTED',UTC_TIMESTAMP()-INTERVAL 1 MINUTE)",{u=f.userId,r=f.routeId});
        variables.sharing=new fpw.api.v1.FollowGpsSharingService().init("fpw");
        variables.tracking=new fpw.api.v1.CompanionTrackingService().init("fpw");
        variables.invite=uuid();
        sql("INSERT INTO voyage_streams(floatplan_id,owner_user_id,slug,share_token,privacy_mode) VALUES(:trip,:user,:slug,:token,'invite')",
          {trip=f.planId,user=f.userId,slug=f.marker,token=invite});
        variables.stream=sql("SELECT id FROM voyage_streams WHERE slug=:slug",{slug=f.marker}).id[1];
      });
      afterEach(function() {
        sql("DELETE FROM voyage_posts WHERE stream_id IN (SELECT id FROM voyage_streams WHERE owner_user_id=:user AND floatplan_id=:trip)",{user=f.userId,trip=f.planId});
        sql("DELETE FROM voyage_streams WHERE owner_user_id=:user AND floatplan_id=:trip",{user=f.userId,trip=f.planId});
        sql("DELETE FROM route_instance_leg_progress WHERE route_instance_id=:r AND user_id=:u",{r=f.routeId,u=f.userId});
        sql("DELETE FROM route_instance_legs WHERE route_instance_id=:r",{r=f.routeId});
        fixtures.removeTrips();
      });

      it("defers paired manual consent through first GPS-free or unsuccessful operations",function() {
        var first=prepareMobile();
        expect(status().confirmed).toBeFalse();
        var plain=postMobile(first,{});
        expect(plain.SUCCESS).toBeTrue();expect(plain.gpsDisposition).toBe("NO_LOCATION");
        var next=prepareMobile();
        var early=postMobile(next,{latitude=28.7,longitude=-80.3,capturedAtUtc=stamp(-10)});
        expect(early.SUCCESS).toBeTrue();expect(early.gpsDisposition).toBe("CAPTURE_BEFORE_INTENT");
        var future=prepareMobile();
        var skipped=postMobile(future,{latitude=28.7,longitude=-80.3,capturedAtUtc=stamp(130)});
        expect(skipped.SUCCESS).toBeTrue();expect(skipped.gpsDisposition).toBe("CAPTURE_IN_FUTURE");
        expect(status().confirmed).toBeFalse();
        expect(sql("SELECT COUNT(*) n FROM follow_gps_consent_receipts WHERE floatplan_id=:id",{id=f.planId}).n[1]).toBe(0);
      });

      it("commits one paired manual GPS result and replays its original disposition",function() {
        var prepared=prepareMobile();var point={latitude=28.7,longitude=-80.3,accuracyMeters=5000,capturedAtUtc=stamp()};
        var first=postMobile(prepared,point);
        expect(first.SUCCESS,serializeJSON(first)).toBeTrue();expect(first.gpsDisposition).toBe("ACCEPTED");
        expect(latest().source).toBe("MANUAL_COMPANION");expect(latest().accuracyMeters).toBe(5000);
        var retry=postMobile(prepared,point);
        expect(retry.duplicate).toBeTrue();expect(retry.eventId).toBe(first.eventId);expect(retry.gpsDisposition).toBe("ACCEPTED");
        point.latitude+=1;
        expect(postMobile(prepared,point).ERROR).toBe("SUBMISSION_PAYLOAD_CONFLICT");
        expect(sql("SELECT COUNT(*) n FROM follow_gps_consent_receipts WHERE floatplan_id=:id AND decision='PUBLISH'",{id=f.planId}).n[1]).toBe(1);
        expect(sql("SELECT COUNT(*) n FROM floatplan_companion_events WHERE floatplan_id=:id AND mobile_submission_id=:mobile",{id=f.planId,mobile=prepared.id}).n[1]).toBe(1);
        expect(sql("SELECT COUNT(*) n FROM follow_gps_position_sources WHERE mobile_event_id=:id",{id=first.eventId}).n[1]).toBe(1);
      });

      it("reconciles a completed trip only by its committed mobile receipt",function() {
        var prepared=prepareMobile();var point={latitude=27,longitude=-82,capturedAtUtc=stamp()};
        var first=postMobile(prepared,point);
        expect(first.SUCCESS).toBeTrue();
        var unused=prepareMobile();
        sql("UPDATE floatplans SET status='COMPLETED' WHERE floatPlanId=:id",{id=f.planId});
        var recovered=postMobile(prepared,point);
        expect(recovered.duplicate).toBeTrue();expect(recovered.eventId).toBe(first.eventId);
        expect(recovered.gpsDisposition).toBe("ACCEPTED");
        expect(postMobile(unused,point).SUCCESS).toBeFalse();
      });

      it("keeps a stale paired intent private and the safety check-in recorded",function(){
        var prepared=prepareMobile();setChoice(false);setChoice(true);
        var r=postMobile(prepared,{latitude=32,longitude=-72,capturedAtUtc=stamp()});
        expect(r.SUCCESS).toBeTrue();expect(r.gpsDisposition).toBe("STALE_PREFERENCE_REVISION");
        expect(latest().hasLocation).toBeFalse();
        expect(sql("SELECT COUNT(*) n FROM floatplan_companion_events WHERE id=:id AND latitude IS NULL AND longitude IS NULL AND process_status='PROCESSED'",{id=r.eventId}).n[1]).toBe(1);
      });

      it("drains pre-Stop fixes privately and acknowledges an identical lost response without reviving sharing",function(){
        var sid=start();var period=grant("automatic",f.deviceId);
        var a=sample(period);var b=sample(period);var privateFix=sample();
        expect(send(sid,[a]).acceptedSampleIds.len()).toBe(1);
        expect(tracking.handle("stop",auth(),{trackingSessionId=sid,captureStoppedAtUtc=stamp()}).SUCCESS).toBeTrue();
        var result=send(sid,[a,b,privateFix]);
        expect(result.duplicateSampleIds).toBe([a.clientSampleId]);expect(result.acceptedSampleIds.len()).toBe(2);
        expect(latest().hasLocation).toBeFalse();
        expect(sql("SELECT COUNT(*) n FROM follow_gps_position_sources x JOIN companion_location_samples s ON s.id=x.sample_id WHERE s.tracking_session_id=:id",{id=sid}).n[1]).toBe(1);
        expect(send(sid,[b]).duplicateSampleIds.len()).toBe(1);
        b.latitude+=1;expect(send(sid,[b]).rejectedSamples[1].reason).toBe("SAMPLE_ID_CONFLICT");
        var late=sample(period);late.capturedAtUtc=stamp(2);
        expect(send(sid,[late]).rejectedSamples[1].reason).toBe("CAPTURE_AFTER_STOP");
        setChoice(false);expect(send(sid,[sample(period)]).rejectedSamples[1].reason).toBe("SHARING_PERIOD_INVALID");
      });

      it("defaults On without recording publication or a preference on read",function() {
        var before=status();
        expect(before.enabled).toBeTrue();expect(before.confirmed).toBeFalse();expect(before.revision).toBe(0);
        expect(sql("SELECT COUNT(*) n FROM follow_gps_trip_preferences WHERE floatplan_id=:id",{id=f.planId}).n[1]).toBe(0);
        expect(setChoice(true).confirmed).toBeFalse();
        var invalid=consentBody("manual");invalid.publishAccepted=false;
        expect(sharing.decide(f.userId,f.planId,f.deviceId,"confirmPublication",invalid).error).toBe("PUBLICATION_CONSENT_REQUIRED");
      });

      it("binds consent to revision and actor and never reopens an invalidated period",function() {
        var consent=consentBody("manual");
        var first=sharing.decide(f.userId,f.planId,f.deviceId,"confirmPublication",consent);
        var replay=sharing.decide(f.userId,f.planId,f.deviceId,"confirmPublication",consent);
        expect(replay.sharingPeriodId).toBe(first.sharingPeriodId);expect(replay.revision).toBe(first.revision);
        expect(setChoice(false).enabled).toBeFalse();
        expect(sharing.decide(f.userId,f.planId,f.deviceId,"confirmPublication",consent).error).toBe("SHARING_PERIOD_INVALID");
        var secondDevice=fixtures.pairDevice(f.userId);
        expect(status().enabled).toBeFalse();
        var stale=consentBody("manual");stale.expectedRevision=0;
        expect(sharing.decide(f.userId,f.planId,secondDevice.id,"confirmPublication",stale).error).toBe("STALE_PREFERENCE_REVISION");
        expect(setChoice(true).confirmed).toBeFalse();expect(grant("manual",secondDevice.id)).notToBe(first.sharingPeriodId);
      });

      it("never publishes first-offline, historical or newly replayed private samples",function() {
        var sessionId=start();
        var privateFix=sample();
        expect(send(sessionId,[privateFix]).acceptedSampleIds.len()).toBe(1);
        var p=grant("automatic",f.deviceId);
        expect(latest().hasLocation).toBeFalse();
        privateFix.sharingPeriodId=p;
        expect(send(sessionId,[privateFix]).acceptedSampleIds.len()).toBe(0);
        expect(latest().hasLocation).toBeFalse();
        var fresh=sample(p);
        var before=fixtures.operationalSnapshot(f);
        var delivered=send(sessionId,[fresh]);
        expect(delivered.acceptedSampleIds.len()).toBe(1);
        expect(send(sessionId,[fresh]).duplicateSampleIds.len()).toBe(1);
        expect(latest().source).toBe("AUTOMATIC");
        expect(fixtures.operationalSnapshot(f)).toBe(before);
      });

      it("rejects GPS outside its period, unreasonable future time and a different device's consent",function() {
        var s=start();var p=grant("automatic",f.deviceId);
        var future=sample(p);future.capturedAtUtc=stamp(121);
        var early=sample(p);early.capturedAtUtc=stamp(-1);
        var valid=sample(p);var r=send(s,[future,early,valid]);
        expect(r.rejectedSamples.len()).toBe(2);expect(r.acceptedSampleIds.len()).toBe(1);
        expect(r.rejectedSamples[1].reason).toBe("CAPTURE_IN_FUTURE");
        var other=fixtures.pairDevice(f.userId);
        expect(sharing.admit(f.userId,f.planId,f.routeId,other.id,"AUTOMATIC",p,stamp()).SUCCESS).toBeFalse();
      });

      it("rejects stale tagged uploads without storing them while accepting private siblings",function() {
        var s=start();var previous=grant("automatic",f.deviceId);var delayed=sample(previous);
        setChoice(false);setChoice(true);var current=grant("automatic",f.deviceId);
        var r=send(s,[delayed,sample(),sample(current)]);
        expect(r.rejectedSamples[1].reason).toBe("SHARING_PERIOD_INVALID");expect(r.acceptedSampleIds.len()).toBe(2);
        expect(sql("SELECT COUNT(*) n FROM companion_location_samples WHERE client_sample_id=:id",{id=delayed.clientSampleId}).n[1]).toBe(0);
      });

      it("uses processed manual Companion GPS without requiring tracking and joins exactly one canonical event",function() {
        var p=grant("manual",f.deviceId);var point=sample(p);point.accuracyMeters=5000;
        var m=manual(point,p);expect(m.SUCCESS).toBeTrue(structKeyExists(m,"error") ? m.error & " " & m.message : "");expect(m.gpsDisposition).toBe("ACCEPTED");
        var location=latest();
        expect(location.hasLocation).toBeTrue();expect(location.source).toBe("MANUAL_COMPANION");
        expect(location.accuracyMeters).toBe(5000);
        var link=sql("SELECT canonical_event_id FROM follow_gps_position_sources WHERE mobile_event_id=:id",{id=m.eventId});
        expect(val(link.canonical_event_id[1])).toBeGT(0);
        var noFix=manual();expect(noFix.SUCCESS).toBeTrue();expect(latest().capturedAtUtc).toBe(location.capturedAtUtc);
        sql("UPDATE floatplan_events SET voided_at_utc=UTC_TIMESTAMP() WHERE id=:id",{id=link.canonical_event_id[1]});
        expect(latest().hasLocation).toBeFalse();
      });

      it("discards stale manual coordinates before storage and processes the note and status once",function() {
        var p=grant("manual",f.deviceId);var old=sample(p);
        setChoice(false);var submission=uuid();var result=manual(old,p,submission);
        expect(result.SUCCESS).toBeTrue(structKeyExists(result,"error") ? result.error & " " & result.message : "");expect(result.gpsDisposition).toBe("SHARING_PERIOD_INVALID");
        var row=sql("SELECT (latitude IS NULL AND longitude IS NULL AND location_captured_at_utc IS NULL) clean,process_status FROM floatplan_companion_events WHERE id=:id",{id=result.eventId});
        expect(row.clean[1]).toBe(1);expect(row.process_status[1]).toBe("PROCESSED");
        expect(manual(old,p,submission).duplicate).toBeTrue();expect(latest().hasLocation).toBeFalse();
      });

      it("uses verified capture order across web manual and automatic, falling back on stop",function() {
        var autoPeriod=grant("automatic",f.deviceId);var sid=start();var earlier=sample(autoPeriod);
        var webPeriod=grant("manual",0);var webFix=sample(webPeriod);
        var writer=new fpw.api.v1.floatplan();
        makePublic(writer,"submitActiveCruiseCheckIn","webCheckin");
        var m=writer.webCheckin(f.userId,f.planId,"On Track","GPS test","",webFix,{periodId=webPeriod,capturedAtUtc=webFix.capturedAtUtc});
        expect(m.SUCCESS).toBeTrue(structKeyExists(m,"error") ? m.error & " " & m.message : "");expect(latest().source).toBe("MANUAL_WEB");
        expect(send(sid,[earlier]).acceptedSampleIds.len()).toBe(1);expect(latest().source).toBe("MANUAL_WEB");
        var newest=sample(autoPeriod);expect(send(sid,[newest]).acceptedSampleIds.len()).toBe(1);expect(latest().source).toBe("AUTOMATIC");
        expect(tracking.handle("stop",auth(),{trackingSessionId=sid,captureStoppedAtUtc=stamp()}).SUCCESS).toBeTrue();
        expect(latest().source).toBe("MANUAL_WEB");setChoice(false);expect(latest().hasLocation).toBeFalse();
      });

      it("denies public, password, invalid, case-changed and revoked invite access",function() {
        var sid=start();var p=grant("automatic",f.deviceId);send(sid,[sample(p)]);
        expect(latest().hasLocation).toBeTrue();expect(sharing.latestForInvite(stream,uCase(invite)).hasLocation).toBeFalse();
        for (var mode in ["public","password"]) {
          sql("UPDATE voyage_streams SET privacy_mode=:mode WHERE id=:id",{mode=mode,id=stream});expect(latest().hasLocation).toBeFalse();
        }
        sql("UPDATE voyage_streams SET privacy_mode='invite',share_token=:t WHERE id=:id",{id=stream,t=uuid()});
        expect(latest().hasLocation).toBeFalse();expect(sharing.latestForInvite(stream,"").hasLocation).toBeFalse();
      });

      it("serializes a concurrent Off decision and upload and refuses later replays",function() {
        var sid=start();
        var first=grant("automatic",f.deviceId);
        var fix=sample(first);
        var off={operationId=uuid(),expectedRevision=status().revision,enabled=false};
        var authContext=auth();
        var payload={trackingSessionId=sid,batchId=uuid(),samples=[fix]};
        var latch=createObject("java","java.util.concurrent.CountDownLatch").init(1);
        var name1="gpsOff"&replace(uuid(),"-","","all");
        var name2="gpsUpload"&replace(uuid(),"-","","all");
        thread name=name1 action="run" gate=latch owner=f.userId trip=f.planId change=off {
          attributes.gate.await();
          thread.answer=new fpw.api.v1.FollowGpsSharingService().init("fpw").decide(attributes.owner,attributes.trip,0,"setPreference",attributes.change);
        }
        thread name=name2 action="run" gate=latch auth=authContext body=payload {
          attributes.gate.await();
          thread.answer=new fpw.api.v1.CompanionTrackingService().init("fpw").handle("batch",attributes.auth,attributes.body);
        }
        latch.countDown();
        thread action="join" name=name1&","&name2 timeout=30000;
        expect(cfthread[name1].answer.enabled).toBeFalse();
        var upload=cfthread[name2].answer;
        expect(upload.SUCCESS).toBeTrue();
        var stored=sql("SELECT COUNT(*) n FROM companion_location_samples WHERE client_sample_id=:id",{id=fix.clientSampleId}).n[1];
        expect(stored).toBe(arrayLen(upload.acceptedSampleIds));
        expect(stored+arrayLen(upload.rejectedSamples)).toBe(1);
        expect(latest().hasLocation).toBeFalse();
        expect(send(sid,[fix]).rejectedSamples[1].reason).toBe("SHARING_PERIOD_INVALID");
        expect(status().revision).toBe(off.expectedRevision+1);
      });

      it("preserves Off when a previously acknowledged On operation is replayed",function() {
        var change={operationId=uuid(),expectedRevision=0,enabled=true};
        var original=sharing.decide(f.userId,f.planId,0,"setPreference",change);
        var off=setChoice(false);
        var replay=sharing.decide(f.userId,f.planId,0,"setPreference",change);
        expect(original.enabled).toBeTrue();expect(replay.enabled).toBeFalse();expect(replay.revision).toBe(off.revision);
        change.enabled=false;
        expect(sharing.decide(f.userId,f.planId,0,"setPreference",change).error).toBe("OPERATION_CONFLICT");
        expect(sharing.decide(f.userId,f.planId,f.deviceId,"setPreference",change).error).toBe("OPERATION_CONFLICT");
      });

      it("prefers manual on a capture-time tie, and ignores a failed or voided manual check-in",function() {
        var sid=start();
        var p=grant("manual",f.deviceId);grant("automatic",f.deviceId);
        var position=sample(p);var mobile=manual(position,p);
        expect(mobile.SUCCESS).toBeTrue();expect(send(sid,[position]).acceptedSampleIds.len()).toBe(1);
        expect(latest().source).toBe("MANUAL_COMPANION");
        sql("UPDATE floatplan_companion_events SET process_status='FAILED' WHERE id=:id",{id=mobile.eventId});
        expect(latest().source).toBe("AUTOMATIC");
      });

      it("keeps historical web check-ins and current reported coordinates out of the Follow Track Log",function() {
        var voyage=new fpw.api.v1.voyage();
        makePublic(voyage,"buildFollowTrackLog","readLog");
        var writer=new fpw.api.v1.floatplan();
        makePublic(writer,"submitActiveCruiseCheckIn","webCheckin");
        var fix=sample();
        var legacy=writer.webCheckin(f.userId,f.planId,"On Track","Private test", "",fix);
        expect(legacy.SUCCESS).toBeTrue();
        var p=grant("manual",0);
        expect(latest().hasLocation).toBeFalse();
        var shared=sample(p);
        var accepted=writer.webCheckin(f.userId,f.planId,"On Track","Shared test","",shared,{periodId=p,capturedAtUtc=shared.capturedAtUtc});
        expect(accepted.SUCCESS).toBeTrue();
        expect(latest().hasLocation).toBeTrue();
        var log=voyage.readLog({floatplan_id=f.planId,owner_user_id=f.userId},"UTC");
        expect(log.count).toBe(2);expect(log.gpsCount).toBe(0);
        for (var entry in log.entries) {
          expect(entry.statusLabel).toBe("On Track");expect(entry.occurredAtUtc).notToBeEmpty();
          expect(entry.hasGps).toBeFalse();expect(entry.latitude).toBe("");expect(entry.longitude).toBe("");expect(entry.coordinateLabel).toBe("");
        }
        expect(find("-72.5",serializeJSON(log))).toBe(0);
      });

      it("rejects invalid shared web attachments but still records the check-in",function() {
        var p=grant("manual",0);var stale=sample(p);setChoice(false);
        var writer=new fpw.api.v1.floatplan();
        makePublic(writer,"submitActiveCruiseCheckIn","webCheckin");
        var r=writer.webCheckin(f.userId,f.planId,"On Track","Keep the note","",stale,{periodId=p,capturedAtUtc=stale.capturedAtUtc});
        expect(r.SUCCESS).toBeTrue();expect(r.gpsDisposition).toBe("SHARING_PERIOD_INVALID");
        var event=sql("SELECT payload_json FROM floatplan_events WHERE id=:id",{id=r.canonicalCheckinId});
        var body=deserializeJSON(event.payload_json[1]);
        expect(structKeyExists(body,"location")).toBeFalse();expect(body.note_body).toBe("Keep the note");
        expect(latest().hasLocation).toBeFalse();
      });

      it("withdraws the automatic source on device revocation and closes periods for expired trips",function() {
        var sid=start();var p=grant("automatic",f.deviceId);
        expect(send(sid,[sample(p)]).acceptedSampleIds.len()).toBe(1);
        sql("UPDATE companion_devices SET revoked_at_utc=UTC_TIMESTAMP(3) WHERE id=:id",{id=f.deviceId});
        expect(latest().hasLocation).toBeFalse();
        sql("UPDATE premium_send_receipts SET access_started_at_utc=UTC_TIMESTAMP()-INTERVAL 22 DAY, access_expires_at_utc=UTC_TIMESTAMP()-INTERVAL 1 DAY WHERE float_plan_id=:id",{id=f.planId});
        expect(status().SUCCESS).toBeFalse();
        tracking.runMaintenance(100);
        expect(sql("SELECT COUNT(*) n FROM follow_gps_sharing_periods WHERE id=:p AND closed_at_utc IS NOT NULL",{p=p}).n[1]).toBe(1);
        var off=sharing.decide(f.userId,f.planId,0,"setPreference",{operationId=uuid(),expectedRevision=1,enabled=false});
        expect(off.enabled).toBeFalse();
      });

      it("cascades the captain's sharing records when the disposable account is deleted",function() {
        var sid=start();var p=grant("automatic",f.deviceId);send(sid,[sample(p)]);
        expect(latest().hasLocation).toBeTrue();
        makePublic(fixtures,"cleanupOperationalChildren","clearUnrelated");
        fixtures.clearUnrelated(f);
        sql("DELETE FROM users WHERE userId=:u AND email=:e",{u=f.userId,e=f.email});
        f.userDeleted=true;
        expect(sql("SELECT COUNT(*) n FROM follow_gps_trip_preferences WHERE floatplan_id=:id",{id=f.planId}).n[1]).toBe(0);
        expect(sql("SELECT COUNT(*) n FROM follow_gps_sharing_periods WHERE id=:id",{id=p}).n[1]).toBe(0);
        expect(sql("SELECT COUNT(*) n FROM follow_gps_position_sources WHERE period_id=:id",{id=p}).n[1]).toBe(0);
        expect(sql("SELECT COUNT(*) n FROM follow_gps_consent_receipts WHERE floatplan_id=:id",{id=f.planId}).n[1]).toBe(0);
      });

      it("checks the authenticated device, owner, scopes, methods and private cache headers over HTTP",function() {
        var client=httpClient();var path="tripGpsSharing.cfc?method=handle&action=";
        var statePath=path&"getState&floatPlanId="&f.planId;
        var token={Authorization="Bearer "&f.token};
        expect(callHttp(client,statePath).status).toBe(401);
        var real=callHttp(client,statePath,"GET",{},token);
        expect(real.status).toBe(200);expect(real.body.enabled).toBeTrue();expect(real.body.confirmed).toBeFalse();
        expect(real.cache).toBe("private, no-store");
        expect(callHttp(client,path&"setPreference","GET",{},token).status).toBe(405);
        var args=consentBody("automatic");
        expect(callHttp(client,path&"confirmPublication","POST",args,token).body.confirmed).toBeTrue();
        var colleague=fixtures.createTrip();var other={Authorization="Bearer "&colleague.token};
        expect(callHttp(client,statePath,"GET",{},other).status).toBe(403);
        sql("UPDATE companion_devices SET scopes='companion:current' WHERE id=:id",{id=f.deviceId});
        var denied=callHttp(client,path&"confirmPublication","POST",args,token);
        expect(denied.status).toBe(403);expect(denied.cache).toBe("private, no-store");
      });

      it("requires a valid owner session and CSRF token for a web preference change",function() {
        var client=httpClient();var bootstrap=callHttp(client,"auth.cfc?method=bootstrap");
        expect(bootstrap.body.SUCCESS).toBeTrue();
        var password=uuid();
        var passwordHash=new fpw.api.v1.PasswordHashService().init().hashPassword(password);
        sql("UPDATE users SET password=:password WHERE userId=:id AND email=:email",{password=passwordHash,id=f.userId,email=f.email});
        var login=callHttp(client,"auth.cfc?method=handle","POST",{action="login",email=f.email,password=password,csrfToken=bootstrap.body.CSRF_TOKEN});
        expect(login.body.AUTH).toBeTrue();
        var data={floatPlanId=f.planId,enabled=false,expectedRevision=0,operationId=uuid()};
        var path="tripGpsSharing.cfc?method=handle&action=setPreference";
        expect(callHttp(client,path,"POST",data).status).toBe(403);
        expect(status().enabled).toBeTrue();
        data.csrfToken=login.body.CSRF_TOKEN;
        expect(callHttp(client,path,"POST",data,{"Origin"="https://example.invalid"}).status).toBe(403);
        var off=callHttp(client,path,"POST",data);
        expect(off.status).toBe(200);expect(off.body.enabled).toBeFalse();expect(off.cache).toBe("private, no-store");
      });

      it("recovers an interrupted mobile acknowledgement by canonical event ID without duplicating its check-in",function() {
        var p=grant("manual",f.deviceId);var position=sample(p);var submission=uuid();
        var m=manual(position,p,submission);
        expect(m.SUCCESS).toBeTrue();
        var before=sql("SELECT canonical_event_id FROM follow_gps_position_sources WHERE mobile_event_id=:id",{id=m.eventId}).canonical_event_id[1];
        sql("UPDATE floatplan_companion_events SET process_status='RECEIVED',processed_at_utc=NULL WHERE id=:id",{id=m.eventId});
        sql("UPDATE follow_gps_position_sources SET canonical_event_id=NULL WHERE mobile_event_id=:id",{id=m.eventId});
        expect(latest().hasLocation).toBeFalse();
        var retry=manual(position,p,submission);
        expect(retry.SUCCESS).toBeTrue();expect(retry.duplicate).toBeTrue();
        expect(latest().source).toBe("MANUAL_COMPANION");
        expect(sql("SELECT canonical_event_id FROM follow_gps_position_sources WHERE mobile_event_id=:id",{id=m.eventId}).canonical_event_id[1]).toBe(before);
        expect(sql("SELECT COUNT(*) n FROM floatplan_events WHERE floatplan_id=:id AND event_type='CHECKIN_RECEIVED'",{id=f.planId}).n[1]).toBe(1);
      });

      it("keeps tagged malformed and future manual fixes out of storage and preserves status and note",function() {
        var p=grant("manual",f.deviceId);
        var malformed=sample(p);malformed.accuracyMeters={invalid=true};
        var future=sample(p);future.capturedAtUtc=stamp(180);
        for (var point in [malformed,future]) {
          var checkin=manual(point,p);
          expect(checkin.SUCCESS).toBeTrue();expect(checkin.gpsDisposition).notToBe("ACCEPTED");
          var clean=sql("SELECT COUNT(*) n FROM floatplan_companion_events WHERE id=:id AND latitude IS NULL AND longitude IS NULL AND note='GPS fixture note' AND process_status='PROCESSED'",{id=checkin.eventId});
          expect(clean.n[1]).toBe(1);
        }
        expect(latest().hasLocation).toBeFalse();
      });

      it("withdraws a previously available fix when publication is disabled and denies tagged uploads",function() {
        var p=grant("automatic",f.deviceId);var sid=start();
        expect(send(sid,[sample(p)]).acceptedSampleIds.len()).toBe(1);
        expect(latest().hasLocation).toBeTrue();
        var disabled=sharing;
        new testbox.system.util.MixerUtil().start(disabled);
        disabled.injectMixin("publicationEnabled",function(){return false;});
        expect(disabled.latestForInvite(stream,invite).hasLocation).toBeFalse();
        expect(disabled.admit(f.userId,f.planId,f.routeId,f.deviceId,"AUTOMATIC",p,stamp()).error).toBe("PUBLICATION_DISABLED");
        expect(disabled.decide(f.userId,f.planId,f.deviceId,"confirmPublication",{}).error).toBe("PUBLICATION_DISABLED");
        expect(disabled.getState(f.userId,f.planId).confirmed).toBeFalse();
      });

      it("retains closed receipts 90 days and preserves Off while deleting expired evidence",function() {
        var p=grant("manual",f.deviceId);setChoice(false);
        sql("UPDATE follow_gps_sharing_periods SET closed_at_utc=UTC_TIMESTAMP(3)-INTERVAL 89 DAY WHERE id=:id",{id=p});
        sharing.maintain(10);
        expect(sql("SELECT COUNT(*) n FROM follow_gps_consent_receipts WHERE period_id=:id",{id=p}).n[1]).toBeGT(0);
        sql("UPDATE follow_gps_sharing_periods SET closed_at_utc=UTC_TIMESTAMP(3)-INTERVAL 91 DAY WHERE id=:id",{id=p});
        sharing.maintain(10);
        expect(sql("SELECT COUNT(*) n FROM follow_gps_consent_receipts WHERE period_id=:id",{id=p}).n[1]).toBe(0);expect(status().enabled).toBeFalse();
      });
    });
  }
  private struct function httpClient() {
    return {cookies={}};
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
  private struct function status(){ return sharing.getState(f.userId,f.planId); }
  private struct function auth(){return {SUCCESS=true,userId=f.userId,companionDeviceId=f.deviceId};}
  private struct function consentBody(required string purpose){return {floatPlanId=f.planId,operationId=uuid(),expectedRevision=status().revision,disclosureVersion="follow-gps-v1",publishAccepted=true,purpose=arguments.purpose};}
  private string function grant(required string purpose,required numeric device){
    var r=sharing.decide(f.userId,f.planId,arguments.device,"confirmPublication",consentBody(arguments.purpose));
    expect(r.SUCCESS,serializeJSON(r)).toBeTrue();return r.sharingPeriodId;
  }
  private struct function setChoice(required boolean enabled){
    return sharing.decide(f.userId,f.planId,0,"setPreference",{operationId=uuid(),expectedRevision=status().revision,enabled=arguments.enabled});
  }
  private string function start(){
    var r=tracking.handle("start",auth(),{clientSessionId=uuid(),floatPlanId=toString(f.planId),routeInstanceId=toString(f.routeId),consentVersion="2026-10-08-v1"});
    expect(r.SUCCESS,serializeJSON(r)).toBeTrue();return r.trackingSessionId;
  }
  private struct function sample(string period=""){
    var point={clientSampleId=uuid(),latitude=0,longitude=-72.5,accuracyMeters=10,capturedAtUtc=stamp()};
    if (len(arguments.period)) point.sharingPeriodId=arguments.period;
    return point;
  }
  private struct function send(required string id,required array samples){
    return tracking.handle("batch",auth(),{trackingSessionId=arguments.id,batchId=uuid(),samples=arguments.samples});
  }
  private struct function manual(struct point={},string period="",string submission=""){
    var body={floatPlanId=f.planId,mobileSubmissionId=len(arguments.submission) ? arguments.submission : uuid(),status="On Track",note="GPS fixture note"};
    if (structCount(arguments.point)) body.location=arguments.point;
    if (len(arguments.period)) body.sharingPeriodId=arguments.period;
    return new fpw.api.v1.CompanionCheckinService().init("fpw").submitCheckin(f.userId,body,{companionDeviceId=f.deviceId});
  }
  private struct function prepareMobile(){
    var b=consentBody("manual");b.mobileSubmissionId="fpw-mobile-" & uuid();b.status="On Track";
    var response=callHttp(httpClient(),"tripGpsSharing.cfc?method=handle&action=confirmPublication","POST",b,{Authorization="Bearer " & f.token});
    expect(response.status).toBe(200);expect(response.cache).toBe("private, no-store");
    expect(structKeyExists(response.body,"sharingPeriodId")).toBeFalse();
    return {id=b.mobileSubmissionId,token=response.body.publicationIntent};
  }
  private struct function postMobile(required struct prepared,required struct point){
    var body={floatPlanId=f.planId,mobileSubmissionId=prepared.id,status="On Track",note="GPS-03 fixture",publicationIntent=prepared.token};
    if (structCount(point)) body.location=point;
    return new fpw.api.v1.CompanionCheckinService().init("fpw").submitCheckin(f.userId,body,{companionDeviceId=f.deviceId});
  }
  private struct function latest(){return sharing.latestForInvite(stream,invite);}
}
