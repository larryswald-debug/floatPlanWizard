<cfsetting showdebugoutput="false" enablecfoutputonly="true" requesttimeout="60">
<cfcontent type="application/json; charset=utf-8" reset="true">
<cfheader name="Cache-Control" value="private, no-store, max-age=0">
<cfheader name="Referrer-Policy" value="no-referrer">
<cfheader name="X-Content-Type-Options" value="nosniff">
<cfscript>
try {
    if (cgi.request_method != "GET") {
        cfheader(statuscode=405);
        cfheader(name="Allow", value="GET");
        writeOutput(serializeJSON({success=false, code="METHOD_NOT_ALLOWED"}));
    } else if (!structKeyExists(request,"fpwAdminAuthorization") ||
        !isStruct(request.fpwAdminAuthorization) || !(request.fpwAdminAuthorization.authorized ?: false)) {
        cfheader(statuscode=403);
        writeOutput(serializeJSON({success=false, code="ADMIN_REQUIRED"}));
    } else {
        filters = duplicate(url);
        // The client can keep personal free-text searches out of URLs and access logs.
        headers = getHttpRequestData(false).headers;
        if (structKeyExists(headers,"X-FPW-Report-Search")) {
            if (structKeyExists(filters,"search")) throw(type="FPW.TrackingReport.Input", message="search");
            filters.search = headers["X-FPW-Report-Search"];
        }
        data = new fpw.api.v1.TrackingTransmissionReportService().readReport(filters);
        cfheader(statuscode=data.status);
        if (structKeyExists(data,"csvText")) {
            cfcontent(type="text/csv; charset=utf-8", reset=true);
            cfheader(name="Content-Disposition", value='attachment; filename="' & data.filename & '"');
            cfheader(name="X-FPW-Reporting-Timezone", value=data.timezone);
            cfheader(name="X-FPW-Generated-At", value=createObject("java","java.time.Instant").now().toString());
            writeOutput(data.csvText);
        } else {
            writeOutput(serializeJSON({success=data.status == 200, data=data, code=data.code}));
        }
    }
} catch (FPW.TrackingReport.Input invalid) {
    cfheader(statuscode=400);
    writeOutput(serializeJSON({success=false, code="INVALID_FILTER", message="Invalid report parameter."}));
} catch (FPW.TrackingReport.Forbidden forbidden) {
    cfheader(statuscode=403);
    writeOutput(serializeJSON({success=false, code="ADMIN_REQUIRED"}));
} catch (any failure) {
    cfheader(statuscode=503);
    writeOutput(serializeJSON({success=false, code="REPORT_UNAVAILABLE", message="Transmission audit unavailable."}));
}
</cfscript>
