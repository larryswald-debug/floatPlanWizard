component output="false" {
  // Captain control only. A Follow invite is never a captain credential.
  remote void function handle(string action="getState",string floatPlanId="") output="true" {
    setting showdebugoutput=false;
    cfcontent(type="application/json; charset=utf-8");
    cfheader(name="Cache-Control",value="private, no-store");
    cfheader(name="Referrer-Policy",value="no-referrer");
    var result={};
    try {
      result=dispatch(arguments.action,arguments.floatPlanId);
    } catch (any unavailable) {
      writeLog(file="companion-tracking",type="error",text="FOLLOW_GPS_CAPTAIN_REQUEST_UNAVAILABLE");
      result=fail("STORAGE_UNAVAILABLE",503);
    }
    var status=structKeyExists(result,"httpStatus") ? val(result.httpStatus) : 200;
    structDelete(result,"httpStatus");
    cfheader(statuscode=status);
    writeOutput(serializeJSON(result));
  }

  private struct function dispatch(required string action,required string floatPlanId) {
    var reading=arguments.action=="getState";
    if (!listFindNoCase("getState,setPreference,confirmPublication",arguments.action)) return fail("INVALID_ACTION",400);
    if (uCase(cgi.request_method)!=(reading ? "GET" : "POST")) {
      cfheader(name="Allow",value=reading ? "GET" : "POST"); return fail("METHOD_NOT_ALLOWED",405);
    }
    var requestData=getHttpRequestData();
    var body={};
    if (!reading) {
      var raw=toString(requestData.content);
      if (len(charsetDecode(raw,"UTF-8"))>8192) return fail("REQUEST_TOO_LARGE",413);
      if (!isJSON(raw)) return fail("INVALID_JSON",400);
      body=deserializeJSON(raw);
      if (!isStruct(body)) return fail("INVALID_JSON",400);
    }
    var userId=0;
    var deviceId=0;
    if (structKeyExists(requestData.headers,"Authorization")) {
      var scope=reading ? "companion:current" : "companion:checkin";
      if (arguments.action=="confirmPublication" && structKeyExists(body,"purpose") && isSimpleValue(body.purpose) && body.purpose=="automatic") scope="companion:tracking";
      var auth=api("CompanionAuthService").init("fpw").resolveBearerToken(toString(requestData.headers.Authorization),scope,false);
      if (!auth.SUCCESS) return fail("DEVICE_UNAUTHORIZED",403);
      userId=auth.userId;deviceId=auth.companionDeviceId;
    } else {
      if (!structKeyExists(session,"user") || !isStruct(session.user)) return fail("AUTH_REQUIRED",401);
      if (structKeyExists(session.user,"userId")) userId=val(session.user.userId);
      else if (structKeyExists(session.user,"id")) userId=val(session.user.id);
      if (!userId) return fail("AUTH_REQUIRED",401);
      if (!reading) {
        var guard=api("AuthRequestGuardService").validateMutation(body);
        if (!guard.allowed) return fail(guard.code,guard.statusCode);
      }
    }
    var trip=reading ? arguments.floatPlanId : (structKeyExists(body,"floatPlanId") ? body.floatPlanId : "");
    if (!isSimpleValue(trip) || !reFind("^[1-9][0-9]{0,9}$",toString(trip)) || val(trip)>2147483647) return fail("INVALID_TRIP_ID",400);
    var service=api("FollowGpsSharingService").init("fpw");
    if (reading) return service.getState(userId,val(trip));
    var confirm=arguments.action=="confirmPublication";
    var manualDevice=confirm && deviceId>0 && structKeyExists(body,"purpose") && isSimpleValue(body.purpose) && body.purpose=="manual";
    return service.decide(userId,val(trip),deviceId,arguments.action,body,!deviceId && confirm,"",manualDevice);
  }

  private struct function fail(required string code,required numeric status) {
    return {"SUCCESS"=false,"error"=arguments.code,"httpStatus"=arguments.status};
  }
  private any function api(required string name) {
    return createObject("component",listDeleteAt(getMetadata(this).name,listLen(getMetadata(this).name,"."),".") & "." & arguments.name);
  }
}
