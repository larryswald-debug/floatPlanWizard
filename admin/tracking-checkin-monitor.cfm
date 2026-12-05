<cfsetting showdebugoutput="false">
<cfcontent type="text/html; charset=utf-8">
<cfheader name="Cache-Control" value="private, no-store, max-age=0">
<cfheader name="Referrer-Policy" value="no-referrer">
<cfheader name="X-Content-Type-Options" value="nosniff">
<cfif NOT structKeyExists(request,"fpwAdminAuthorization") OR NOT isStruct(request.fpwAdminAuthorization)
    OR NOT structKeyExists(request.fpwAdminAuthorization,"authorized") OR NOT request.fpwAdminAuthorization.authorized>
    <cfheader statuscode="403"><cfoutput>Administrative access is required.</cfoutput><cfabort>
</cfif>
<cfinclude template="../includes/fpw_base_path.cfm">
<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Tracking &amp; Check-In Monitor — FloatPlanWizard</title>
    <cfoutput>
    <link rel="stylesheet" href="#encodeForHTMLAttribute(request.fpwBase)#/assets/css/admin-tracking-checkin-monitor.css">
    <script defer src="#encodeForHTMLAttribute(request.fpwBase)#/assets/js/app/admin/tracking-checkin-monitor.js"></script>
    </cfoutput>
</head>
<body class="tracking-monitor-page">
<cfinclude template="includes/admin_reports_nav.cfm">
<cfoutput><main id="trackingMonitor" data-endpoint="#encodeForHTMLAttribute(request.fpwBase)#/admin/tracking-checkin-monitor-data.cfm"></cfoutput>
    <header class="tm-header">
        <div class="tm-heading">
            <h1>Tracking &amp; Check-In Monitor</h1>
            <p>Incoming transmissions, captain check-ins and automatic GPS tracking</p>
        </div>
        <div class="tm-live-tools" aria-label="Live monitoring controls">
            <label class="tm-live"><input type="checkbox" data-ui="live" checked> Live monitoring</label>
            <label class="tm-inline"><span class="tm-sr-only">Refresh interval</span>
                <select data-ui="interval"><option value="5">5 seconds</option><option value="15" selected>15 seconds</option><option value="30">30 seconds</option><option value="60">60 seconds</option></select>
            </label>
            <button type="button" data-ui="pause">Pause</button>
            <button type="button" data-ui="refresh" class="tm-primary">Refresh now</button>
        </div>
    </header>
    <div class="tm-refresh-meta">
        <label class="tm-inline">Reporting timezone
            <select data-ui="timezone" name="timezone"><option value="UTC">UTC</option><option value="America/New_York">Eastern Time</option></select>
        </label>
        <span>Last successful refresh <span data-ui="lastRefresh">—</span></span>
        <span data-ui="status" role="status" aria-live="polite"></span>
        <button type="button" data-ui="newRows" hidden></button>
    </div>
    <noscript><p class="tm-notice">Enable JavaScript to load the report.</p></noscript>
    <p data-ui="notice" class="tm-notice" role="alert" hidden></p>

    <section class="tm-panel tm-health" aria-labelledby="tmHealthTitle">
        <h2 id="tmHealthTitle">Audit Infrastructure Health</h2>
        <div data-ui="health"></div>
    </section>
    <section class="tm-summary" aria-label="Summary statistics">
        <div class="tm-card-grid" data-ui="cards"></div>
        <details class="tm-secondary">
            <summary>Additional statistics</summary>
            <div data-ui="secondary"></div>
        </details>
    </section>
    <div class="tm-activity">
        <section class="tm-panel" aria-labelledby="tmChartTitle">
            <header class="tm-panel-head">
                <h2 id="tmChartTitle">Transmission activity</h2>
                <label><span class="tm-sr-only">Chart mode</span><select data-ui="chartMode">
                    <option value="incomingTransmissions">Incoming Transmissions</option>
                    <option value="submittedGpsItems">Submitted GPS Items</option>
                </select></label>
            </header>
            <div data-ui="chart"></div>
        </section>
        <section class="tm-panel" aria-labelledby="tmBreakdownTitle">
            <h2 id="tmBreakdownTitle">Application activity</h2>
            <div data-ui="breakdown"></div>
        </section>
    </div>

    <section class="tm-report" aria-label="Report results">
        <div class="tm-tabs" data-ui="viewTabs" role="tablist" aria-label="Report view">
            <button type="button" id="tmMessagesTab" role="tab" aria-controls="tmResultsPanel" aria-selected="true" data-view="allMessages">All Messages</button>
            <button type="button" id="tmPositionsTab" role="tab" aria-controls="tmResultsPanel" aria-selected="false" data-view="gpsPositions">GPS Positions</button>
        </div>
        <div id="tmResultsPanel" role="tabpanel" aria-labelledby="tmMessagesTab">
            <form data-ui="filters" autocomplete="off" role="search" aria-label="Filter tracking activity">
                <input type="hidden" name="category" data-ui="category">
                <div class="tm-filter-grid">
                    <label>Date range
                        <select name="dateRange">
                            <option value="last15Minutes">Last 15 minutes</option><option value="lastHour">Last hour</option>
                            <option value="today" selected>Today</option><option value="yesterday">Yesterday</option>
                            <option value="last24Hours">Last 24 hours</option><option value="last7Days">Last 7 days</option>
                            <option value="last30Days">Last 30 days</option><option value="custom">Custom</option>
                        </select>
                    </label>
                    <label data-custom-date hidden>From date<input type="date" name="dateFrom" disabled></label>
                    <label data-custom-date hidden>Through date<input type="date" name="dateTo" disabled></label>
                    <label>Application
                        <select name="application"><option value="">All applications</option><option value="MAIN_APP">Main App</option><option value="COMPANION_APP">Companion</option><option value="UNKNOWN">Unknown</option></select>
                    </label>
                    <label>Tracking method
                        <select name="method"><option value="">All methods</option><option value="AUTOMATIC">Automatic</option><option value="CAPTAIN_INITIATED">Captain initiated</option><option value="UNKNOWN">Unknown</option></select>
                    </label>
                    <label>Captain<input name="captainId" list="tmCaptains" data-option-field="captain" inputmode="numeric" pattern="[1-9][0-9]*" placeholder="All captains"></label>
                    <datalist id="tmCaptains"></datalist>
                    <label>Float plan<input name="floatPlanId" list="tmPlans" data-option-field="floatPlan" inputmode="numeric" pattern="[1-9][0-9]*" placeholder="All float plans"></label>
                    <datalist id="tmPlans"></datalist>
                    <label>Request outcome
                        <select name="outcome"><option value="">All outcomes</option><option value="ACCEPTED">Accepted</option><option value="PARTIAL">Partial</option><option value="DUPLICATE">Duplicate</option><option value="REJECTED">Rejected</option><option value="FAILED">Failed</option><option value="UNKNOWN">Unknown</option></select>
                    </label>
                </div>
                <div class="tm-filter-actions">
                    <label>Quick filter
                        <select name="quick" data-ui="quick">
                            <option value="allActivity">All Activity</option><option value="automaticOnly">Automatic Only</option><option value="captainOnly">Captain Only</option><option value="companionOnly">Companion Only</option>
                            <option value="mainAppOnly">Main App Only</option><option value="arrivals">Arrivals</option><option value="duplicates">Duplicates</option><option value="partialBatches">Partial Batches</option>
                            <option value="rejectedFailedRequests">Rejected / Failed Requests</option><option value="rejectedFailedItems">Rejected / Failed Items</option><option value="unfinishedRequests">Unfinished Requests</option>
                        </select>
                    </label>
                    <label class="tm-search">Search<input type="search" name="search" maxlength="120" placeholder="Captain, vessel, plan, device or ID"></label>
                    <button type="submit" class="tm-primary">Apply filters</button>
                    <button type="button" data-ui="clearFilters">Clear all filters</button>
                </div>
                <details class="tm-advanced">
                    <summary>Advanced filters</summary>
                    <div class="tm-filter-grid">
                        <label>Current vessel<input name="vesselId" data-option-field="vessel" list="tmVessels" inputmode="numeric" pattern="[1-9][0-9]*" placeholder="Vessel ID"></label><datalist id="tmVessels"></datalist>
                        <label>Device<input name="deviceId" data-option-field="device" list="tmDevices" inputmode="numeric" pattern="[1-9][0-9]*" placeholder="Device ID"></label><datalist id="tmDevices"></datalist>
                        <label>Device platform<input name="platform" data-option-field="platform" list="tmPlatforms" maxlength="20"></label><datalist id="tmPlatforms"></datalist>
                        <label>App version<input name="appVersion" data-option-field="appVersion" list="tmVersions" maxlength="40"></label><datalist id="tmVersions"></datalist>
                        <label>Tracking session<input name="trackingSessionId" data-option-field="trackingSession" list="tmSessions" inputmode="numeric" pattern="[1-9][0-9]*" placeholder="Session ID"></label><datalist id="tmSessions"></datalist>
                        <label>Event category<select name="eventCategory"><option value="">All categories</option><option value="GPS_BATCH">GPS batch</option><option value="CAPTAIN_CHECKIN">Captain check-in</option><option value="ARRIVAL">Arrival</option><option value="UNKNOWN">Unknown</option></select></label>
                        <label>Item disposition<select name="itemDisposition"><option value="">All dispositions</option><option value="ACCEPTED">Accepted</option><option value="DUPLICATE">Duplicate</option><option value="REJECTED">Rejected</option><option value="FAILED">Failed</option><option value="UNKNOWN">Unknown</option></select></label>
                        <label>Reason code<input name="reasonCode" data-option-field="reasonCode" list="tmReasons" maxlength="64"></label><datalist id="tmReasons"></datalist>
                        <label>HTTP status<input type="number" name="httpStatus" min="100" max="599" step="1"></label>
                        <label>Current float plan status<input name="planStatus" data-option-field="planStatus" list="tmPlanStatuses" maxlength="64"></label><datalist id="tmPlanStatuses"></datalist>
                        <label>Current monitoring status<input name="monitorStatus" data-option-field="monitorStatus" list="tmMonitorStatuses" maxlength="64"></label><datalist id="tmMonitorStatuses"></datalist>
                        <label>GPS availability<select name="gpsAvailability"><option value="">All positions</option><option value="retained">Retained position</option><option value="unavailable">Unavailable position</option></select></label>
                        <label>GPS acquired from<input type="date" name="acquiredFrom"></label><label>GPS acquired through<input type="date" name="acquiredTo"></label>
                        <label>Min processing (ms)<input type="number" name="minDurationMs" min="0" step="1"></label><label>Max processing (ms)<input type="number" name="maxDurationMs" min="0" step="1"></label>
                        <label>Min acquisition-to-receipt age (s)<input type="number" name="minAgeSeconds" step=".001"></label><label>Max acquisition-to-receipt age (s)<input type="number" name="maxAgeSeconds" step=".001"></label>
                        <label>Founding Beta at receipt<select name="beta"><option value="">All activity</option><option value="enrolled">Enrolled</option><option value="noEvidence">No enrollment evidence</option></select></label>
                        <label>Unknown request state<select name="completion"><option value="">All requests</option><option value="unfinished">Unfinished</option><option value="finalizedUnknown">Finalized unknown</option></select></label>
                        <label>Client sample ID<input name="sampleId" maxlength="36" placeholder="Sample UUID"></label>
                    </div>
                </details>
                <div data-ui="activeFilters" class="tm-active-filters" aria-label="Active filters"></div>
            </form>
            <div class="tm-table-tools">
                <strong data-ui="count" aria-live="polite"></strong>
                <div class="tm-sort-tools">
                    <label class="tm-inline">Sort by<select data-ui="sort">
                        <option value="received">Received</option><option value="captain">Captain</option><option value="vessel">Vessel</option><option value="floatPlan">Float plan</option>
                        <option value="application">Application</option><option value="method">Method</option><option value="eventCategory">Event</option><option value="outcome">Request outcome</option><option value="durationMs">Processing duration</option><option value="id">Record ID</option>
                        <option value="itemCount" data-sort-view="allMessages">Submitted items</option><option value="captured" data-sort-view="gpsPositions" hidden disabled>GPS acquisition</option>
                        <option value="age" data-sort-view="gpsPositions" hidden disabled>Acquisition-to-receipt age</option><option value="disposition" data-sort-view="gpsPositions" hidden disabled>Disposition</option>
                        <option value="ordinal" data-sort-view="gpsPositions" hidden disabled>Item ordinal</option><option value="sampleId" data-sort-view="gpsPositions" hidden disabled>Sample ID</option>
                    </select></label>
                    <label><span class="tm-sr-only">Sort direction</span><select data-ui="direction"><option value="desc">Descending</option><option value="asc">Ascending</option></select></label>
                </div>
            </div>
            <div class="tm-table-scroll" role="region" tabindex="0" aria-label="Report data">
                <table data-ui="table"><thead data-ui="tableHead"></thead><tbody data-ui="tableBody"></tbody></table>
            </div>
            <p data-ui="empty" class="tm-empty" hidden></p>
            <div class="tm-pager">
                <div class="tm-pager-controls">
                    <label class="tm-inline">Rows per page<select data-ui="pageSize"><option>25</option><option selected>50</option><option>100</option><option>250</option></select></label>
                    <button type="button" data-ui="prev" disabled>Previous</button>
                    <span data-ui="paging"></span>
                    <button type="button" data-ui="next" disabled>Next</button>
                </div>
                <button type="button" data-ui="export">Export CSV</button>
            </div>
            <p class="tm-export-state" data-ui="exportStatus" role="status" aria-live="polite"></p>
        </div>
    </section>
    <dialog class="tm-drawer" data-ui="drawer" aria-labelledby="tmDrawerTitle">
        <header class="tm-panel-head"><h2 id="tmDrawerTitle">Record details</h2><button type="button" data-ui="closeDrawer" autofocus>Close</button></header>
        <div data-ui="drawerBody"><div data-ui="detailContent"></div></div>
    </dialog>
</main>
</body>
</html>
