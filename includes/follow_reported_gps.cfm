<cfset fpwReportedGpsMap = NOT (structKeyExists(request, "fpwTripPreview") AND request.fpwTripPreview)
  AND new fpw.api.v1.FollowGpsSharingService().developmentMapsEnabled()>
<cfif fpwReportedGpsMap>
  <cfheader name="Cache-Control" value="private, no-store">
  <cfheader name="Referrer-Policy" value="no-referrer">
  <!--- Keep the invite URL out of third-party pageviews. --->
  <cfset request.fpwPlausibleTagRendered = true>
</cfif>
