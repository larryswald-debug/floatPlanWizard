<cfsetting enablecfoutputonly="true" showdebugoutput="false" requesttimeout="20">
<cfheader name="Cache-Control" value="private, no-store">
<cfcontent type="application/json; charset=utf-8">
<cfscript>
statusCode=200;
try {
    expected=structKeyExists(application,"monitorToken") ? toString(application.monitorToken) : "";
    supplied=structKeyExists(cgi,"http_x_fpw_monitor_token") ? toString(cgi.http_x_fpw_monitor_token) : "";
    if (!len(expected) || !len(supplied) || compare(hash(supplied,"SHA-256"),hash(expected,"SHA-256"))!=0) {
        statusCode=403;
        result={"success"=false,"reason"="UNAUTHORIZED"};
    } else if (cgi.request_method!="POST") {
        statusCode=405;
        cfheader(name="Allow",value="POST");
        result={"success"=false,"reason"="METHOD_NOT_ALLOWED"};
    } else {
        limitInput=structKeyExists(url,"limit") ? toString(url.limit) : "100";
        if (!reFind("^[1-9][0-9]{0,2}$",limitInput) || val(limitInput)>500) {
            statusCode=400;
            result={"success"=false,"reason"="INVALID_LIMIT"};
        } else {
            result=new fpw.api.v1.TrackingTransmissionAuditService().purge(val(limitInput));
            if (!result.success) statusCode=503;
        }
    }
} catch (any unavailable) {
    statusCode=503;
    result={"success"=false,"reason"="MAINTENANCE_UNAVAILABLE"};
}
cfheader(statuscode=statusCode);
writeOutput(serializeJSON(result));
</cfscript>
