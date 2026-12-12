component output="false" {
  private any function db(required string sql,struct params={}) {
    return queryExecute(arguments.sql,arguments.params,{datasource="fpw"});
  }
  public boolean function validId(required any id) {
    return isSimpleValue(arguments.id) && reFindNoCase("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",toString(arguments.id))>0;
  }
  public struct function denied(required string code, numeric status=409) {
    return {"SUCCESS"=false,"ERROR"=arguments.code,"httpStatus"=arguments.status,"recorded"=false};
  }
  // Ordered scalar fields fingerprint the entire business payload. CSRF is transport authentication.
  public string function digest(required struct b) {
    var data=[];
    for (var name in ["floatPlanId","status","checkinContext","note","offlineCreatedAtUtc"]) {
      arrayAppend(data,structKeyExists(b,name) ? toString(b[name]) : "");
    }
    if (structKeyExists(b,"expectedResumeLocal")) arrayAppend(data,["expectedResumeLocal",toString(b.expectedResumeLocal)]);
    arrayAppend(data,structKeyExists(b,"location"));
    if (structKeyExists(b,"location")) {
      if (!isStruct(b.location)) throw(type="FPW.InvalidWebPayload");
      var keys=structKeyArray(b.location);arraySort(keys,"textnocase");
      for (var name in keys) {
        if (!listFindNoCase("source,latitude,longitude,capturedAtUtc,accuracyMeters,altitudeMeters,speedKnots,headingDegrees",name) ||
            !isSimpleValue(b.location[name])) throw(type="FPW.InvalidWebPayload");
        arrayAppend(data,[lCase(name),toString(b.location[name])]);
      }
    }
    return lCase(hash(serializeJSON(data),"SHA-256","UTF-8"));
  }
  public struct function readReceipt(required string key,required numeric userId,required numeric tripId,string digest="") {
    var q=db("SELECT id,user_id,floatplan_id,JSON_EXTRACT(payload_json,'$.web_receipt') receipt
      FROM floatplan_events WHERE idempotency_key=:key FOR UPDATE",{key=arguments.key});
    if (!q.recordCount) return {found=false};
    if (q.user_id[1]!=arguments.userId || q.floatplan_id[1]!=arguments.tripId || !isJSON(q.receipt[1]))
      return {found=true,error=denied("SUBMISSION_UNAVAILABLE",403)};
    var receipt=deserializeJSON(q.receipt[1]);
    if (len(arguments.digest) && compare(receipt.digest,arguments.digest)) return {found=true,error={"SUCCESS"=false,"ERROR"="SUBMISSION_PAYLOAD_CONFLICT","httpStatus"=409}};
    return {found=true,eventId=q.id[1],receipt=receipt};
  }
  public struct function outcome(required struct receipt) {
    // Another connection may still be awaiting the mailer's synchronous acknowledgement.
    if (receipt.notification=="HANDOFF_UNCONFIRMED" && structKeyExists(receipt,"claimTime") &&
        createObject("java","java.lang.System").currentTimeMillis()-receipt.claimTime<30000)
      return {"SUCCESS"=false,"ERROR"="WEB_NOTIFICATION_PENDING","recorded"=true,"httpStatus"=202};
    return receipt.result;
  }

  public struct function reconcile(required numeric userId,required numeric tripId,required string key) {
    var found={};var post={};
    transaction isolation="read_committed" {
      db("SELECT userId FROM users WHERE userId=:uid FOR UPDATE",{uid=arguments.userId});
      found=readReceipt(arguments.key,arguments.userId,arguments.tripId);
      if (!found.found) return denied("WEB_CHECKIN_NOT_RECEIVED",404);
      if (structKeyExists(found,"error")) return found.error;
      if (found.receipt.notification!="PENDING") return outcome(found.receipt);
      post=db("SELECT p.body FROM floatplan_events e JOIN voyage_posts p ON p.id=e.source_post_id WHERE e.id=:id",{id=found.eventId});
    }
    return assistance(arguments.key,arguments.userId,arguments.tripId,found.receipt.digest,post.recordCount ? post.body[1] : "");
  }

  public void function saveReceipt(required numeric eventId,required struct receipt) {
    db("UPDATE floatplan_events SET payload_json=JSON_SET(payload_json,'$.web_receipt',JSON_EXTRACT(:data,'$'))
      WHERE id=:id AND event_type='CHECKIN_RECEIVED'",{data={value=serializeJSON(arguments.receipt),cfsqltype="cf_sql_longvarchar"},id=arguments.eventId});
  }
  // The committed claim precedes cfmail. An ambiguous handoff is never dispatched a second time.
  public struct function assistance(required string key,required numeric userId,required numeric tripId,required string digest,required string note) {
    var found={};var receipt={};var event={};
    transaction isolation="read_committed" {
      found=readReceipt(arguments.key,arguments.userId,arguments.tripId,arguments.digest);
      if (!found.found || structKeyExists(found,"error")) return denied("SUBMISSION_UNAVAILABLE");
      receipt=found.receipt;
      if (receipt.notification!="PENDING") return outcome(receipt);
      receipt.notification="HANDOFF_UNCONFIRMED";
      receipt["claimTime"]=createObject("java","java.lang.System").currentTimeMillis();
      receipt.result["notificationStatus"]="HANDOFF_UNCONFIRMED";
      receipt.result["MESSAGE"]="Check-in recorded. Shore-contact notification has not been confirmed.";
      saveReceipt(found.eventId,receipt);
      event=db("SELECT f.floatPlanName,e.occurred_at_utc FROM floatplan_events e JOIN floatplans f ON f.floatPlanId=e.floatplan_id WHERE e.id=:id",{id=found.eventId});
    }
    var uncertain=duplicate(receipt.result);
    try {
      var mailer=createObject("component",listDeleteAt(getMetadata(this).name,listLen(getMetadata(this).name,"."),".") & ".OverdueAlertService").init();
      var sent=mailer.sendAssistanceNeededEmail(arguments.tripId,event.floatPlanName[1],event.occurred_at_utc[1],arguments.note);
      if (sent.SUCCESS) {
        receipt.notification="SUBMITTED";
        receipt.result["ALERT_SENT"]=true;
        receipt.result["ALERT_RECIPIENT_COUNT"]=val(sent.RECIPIENT_COUNT);
        receipt.result["notificationStatus"]="SUBMITTED";
        receipt.result["MESSAGE"]="Check-in recorded.";
        saveReceipt(found.eventId,receipt);
      }
    } catch(any uncertainHandoff) { return uncertain; }
    return receipt.result;
  }
}
