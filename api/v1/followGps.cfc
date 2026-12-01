component output="false" {
  remote void function latest() output="true" {
    setting showdebugoutput=false;
    cfcontent(type="application/json; charset=utf-8");
    cfheader(name="Cache-Control",value="private, no-store");
    cfheader(name="CDN-Cache-Control",value="no-store");
    cfheader(name="Cloudflare-CDN-Cache-Control",value="no-store");
    cfheader(name="Referrer-Policy",value="no-referrer");
    cfheader(name="X-Content-Type-Options",value="nosniff");
    var result={"hasLocation"=false};
    try {
      var service=new fpw.api.v1.FollowGpsSharingService().init("fpw");
      if (!service.developmentMapsEnabled()) {
        cfheader(statuscode=404);
      } else if (cgi.request_method!="POST") {
        cfheader(name="Allow",value="POST");
        cfheader(statuscode=405);
      } else if (compareNoCase(trim(listFirst(cgi.content_type,";")),"application/json")) {
        cfheader(statuscode=415);
      } else {
        var raw=toString(getHttpRequestData().content);
        if (len(raw)>2048) {
          cfheader(statuscode=413);
        } else if (!isJSON(raw)) {
          cfheader(statuscode=400);
        } else {
          var body=deserializeJSON(raw);
          if (isStruct(body) && structKeyExists(body,"streamId") && isSimpleValue(body.streamId)
              && reFind("^[1-9][0-9]{0,9}$",toString(body.streamId)) && val(body.streamId)<=2147483647
              && structKeyExists(body,"invite") && isSimpleValue(body.invite) && len(body.invite) && len(body.invite)<=255) {
            result=service.latestForInvite(val(body.streamId),toString(body.invite));
          } else {
            cfheader(statuscode=400);
          }
        }
      }
    } catch (any unavailable) {
      cfheader(statuscode=503);
      writeLog(file="companion-tracking",type="error",text="FOLLOW_GPS_READ_UNAVAILABLE");
    }
    writeOutput(serializeJSON(result));
  }
}
