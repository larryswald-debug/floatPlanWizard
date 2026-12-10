<cfprocessingdirective pageencoding="utf-8">
<cfinclude template="../includes/require_auth.cfm">
<cfscript>
fpwRecoveryIntent = {};
fpwRecoveryLoginUrl = structKeyExists(request, "fpwRecoveryLoginUrl") ? request.fpwRecoveryLoginUrl : "";
if (structKeyExists(request, "fpwRecoveryPath") AND len(request.fpwRecoveryPath)) {
    fpwRecoveryDestinationService = new fpw.includes.InactiveMemberRecoveryDestinationService(datasource="fpw");
    fpwRecoveryIntent = fpwRecoveryDestinationService.resolveRequest(fpwRequireAuthUserId, url);
}
if (!structIsEmpty(request.fpwAuthHandoff)) fpwRecoveryIntent=request.fpwAuthHandoff.recovery;
request.fpwAuthWaitForContinue=!structIsEmpty(request.fpwAuthHandoff) AND (request.fpwAuthHandoff.waitForContinue ?: false);
if (request.fpwAuthOverview OR request.fpwAuthWaitForContinue) fpwRecoveryIntent={};
request.fpwAuthCreatedEmail=fpwAuthContinuations.takeCreatedNotice(fpwRequireAuthUserId);
</cfscript>
<!DOCTYPE html>
<!-- Updated to host the float plan wizard inside a Bootstrap modal. -->
<html lang="en">
<head>
    <meta charset="UTF-8">
    <title>Dashboard - Float Plan Wizard</title>
    <meta name="viewport" content="width=device-width, initial-scale=1">

    <cfinclude template="../includes/header_styles.cfm">
    <link rel="stylesheet" href="<cfoutput>#request.fpwBase#</cfoutput>/assets/css/floatplan-itinerary.css?v=20261207-itinerary">

    <link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css" integrity="sha256-p4NxAoJBhIIN+hmNHrzRCf9tD/miZyoHS5obTRR9BMY=" crossorigin="">
    <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/leaflet.draw/1.0.4/leaflet.draw.css">
<link rel="stylesheet" href="<cfoutput>#request.fpwBase#</cfoutput>/assets/css/dashboard-console.css?v=20261210-asset-dialogs">
<link rel="stylesheet" href="<cfoutput>#request.fpwBase#</cfoutput>/assets/css/help-tour.css?v=20260526-cache-bump">
    <link rel="stylesheet" href="<cfoutput>#request.fpwBase#</cfoutput>/assets/css/floatplan-wiz01.css?v=20261209-form-alignment">
    <link rel="stylesheet" href="<cfoutput>#request.fpwBase#</cfoutput>/assets/css/floatplan-review.css?v=20261209-form-alignment">
    <link rel="stylesheet" href="<cfoutput>#request.fpwBase#</cfoutput>/assets/css/vessel-wizard.css?v=20261209-vessel-step-save">
</head>
<body class="dashboard-body" data-fpw-page="dashboard" data-fpw-layout="workspace" data-auth-wait-for-continue="<cfoutput>#request.fpwAuthWaitForContinue ? 'true' : 'false'#</cfoutput>" data-auth-overview="<cfoutput>#request.fpwAuthOverview ? 'true' : 'false'#</cfoutput>" data-auth-handoff="<cfoutput>#encodeForHTMLAttribute(serializeJSON(request.fpwAuthHandoff))#</cfoutput>" data-auth-created="<cfoutput>#len(request.fpwAuthCreatedEmail) ? 'true' : 'false'#</cfoutput>" data-recovery-intent="<cfoutput>#encodeForHtmlAttribute(serializeJSON(fpwRecoveryIntent))#</cfoutput>" data-recovery-login-url="<cfoutput>#encodeForHtmlAttribute(fpwRecoveryLoginUrl)#</cfoutput>">

<cfif len(request.fpwAuthCreatedEmail)><span id="authCreatedEmail" hidden data-clarity-mask="True"><cfoutput>#encodeForHTML(request.fpwAuthCreatedEmail)#</cfoutput></span></cfif>
<cfset request.fpwTopNavActive = "dashboard">
<cfinclude template="../includes/top_nav.cfm">


<div class="fpw-dashboard-shell">

    <main class="fpw-dashboard-main dashboard-main" data-fpw-frame>
        <div id="dashboardAlert" data-clarity-mask="True" class="alert d-none" role="alert"></div>

        <section class="dashboard-card panel-floatlike mission-summary-panel fpw-planning-context-panel" id="missionSummaryPanel" aria-label="Dashboard planning context">
            <article class="fpw-planning-context-block fpw-planning-context-block--home">
                <span class="fpw-planning-context-icon" aria-hidden="true"><svg viewBox="0 0 24 24" focusable="false"><path d="M12 21s7-6.1 7-12a7 7 0 0 0-14 0c0 5.9 7 12 7 12z"></path><circle cx="12" cy="9" r="2.5"></circle></svg></span>
                <div class="fpw-planning-context-copy">
                    <div class="fpw-planning-context-label">HOME PORT</div>
                    <div class="fpw-planning-context-value" id="planningHomePortValue">No Home Port</div>
                    <div class="fpw-planning-context-meta d-none" id="planningHomePortMeta"></div>
                </div>
            </article>

            <article class="fpw-planning-context-block fpw-planning-context-block--vessel">
                <span class="fpw-planning-context-icon" aria-hidden="true"><svg viewBox="0 0 24 24" focusable="false"><path d="M3 16h18l-2.2 4H5.2L3 16z"></path><path d="M7 16V9h7l3 7"></path><path d="M9 12h4"></path></svg></span>
                <div class="fpw-planning-context-copy">
                    <div class="fpw-planning-context-label">DEFAULT VESSEL</div>
                    <div class="fpw-planning-context-value" id="planningDefaultVesselValue">Not set</div>
                    <div class="fpw-planning-context-meta d-none" id="planningDefaultVesselMeta"></div>
                </div>
            </article>

            <article class="fpw-planning-context-block fpw-planning-context-block--active-route">
                <span class="fpw-planning-context-icon" aria-hidden="true"><svg viewBox="0 0 24 24" focusable="false"><circle cx="6" cy="7" r="2.3"></circle><circle cx="18" cy="5" r="2.3"></circle><circle cx="16" cy="18" r="2.3"></circle><path d="M8.3 6.6l7.4-1M7.8 8.7l6.5 7.1M6 9.5v5"></path><circle cx="6" cy="17" r="2.3"></circle></svg></span>
                <div class="fpw-planning-context-copy">
                    <div class="fpw-planning-context-label">ACTIVE ROUTE</div>
                    <div class="fpw-planning-context-value" id="planningActiveRouteValue">0</div>
                    <div class="fpw-planning-context-meta fpw-planning-context-status d-none" id="planningActiveRouteMeta"><span class="fpw-planning-context-dot" aria-hidden="true"></span>Active</div>
                </div>
            </article>

            <article class="fpw-planning-context-block fpw-planning-context-block--readiness">
                <span class="fpw-planning-context-icon" aria-hidden="true"><svg viewBox="0 0 24 24" focusable="false"><path d="M4 7h3l2 2 4-5"></path><path d="M4 14h3l2 2 4-5"></path><path d="M15 8h5"></path><path d="M15 15h5"></path></svg></span>
                <div class="fpw-planning-context-copy">
                    <div class="fpw-planning-context-label">TRIP SETUP READINESS</div>
                    <div class="fpw-planning-context-value">Review Setup</div>
                    <label class="fpw-onboarding-visibility-toggle" for="dashboardGettingStartedVisibilityToggle">
                        <span class="fpw-onboarding-visibility-toggle-label">Getting Started</span>
                        <span class="fpw-onboarding-visibility-toggle-control">
                            <input type="checkbox" id="dashboardGettingStartedVisibilityToggle" role="switch" aria-controls="dashboardGettingStartedPanel" aria-busy="true" disabled>
                            <span class="fpw-onboarding-visibility-toggle-track" aria-hidden="true">
                                <span class="fpw-onboarding-visibility-toggle-thumb"></span>
                            </span>
                        </span>
                    </label>
                </div>
            </article>
        </section>

        <section class="dashboard-card panel-floatlike" id="authContinuationPanel" aria-labelledby="authContinuationTitle" hidden>
            <div class="card-body">
                <h2 id="authContinuationTitle">Your next step</h2>
                <p id="authContinuationStatus" role="status" aria-live="polite"></p>
                <button type="button" class="btn-primary" id="authContinuationBtn" disabled>Continue to Trip Planner</button>
                <button type="button" class="btn-secondary" id="authContinuationDismissBtn">Dismiss</button>
            </div>
        </section>
        <section class="dashboard-card panel-floatlike fpw-onboarding-checklist" id="dashboardGettingStartedPanel" aria-labelledby="dashboardGettingStartedTitle" aria-busy="true" hidden>
            <div class="card-header">
                <div class="card-title">
                    <h2 id="dashboardGettingStartedTitle">Getting Started</h2>
                    <p class="card-subtitle">Save the reusable details you will use when creating a route.</p>
                </div>
                <div class="card-actions">
                    <button type="button" class="btn-secondary fpw-onboarding-utility-btn" id="dashboardWelcomeOpenBtn">View Welcome</button>
                </div>
            </div>
            <div class="card-body">
                <p id="dashboardGettingStartedProgress" role="status" aria-live="polite">Checking your four setup essentials…</p>
                <ol class="fpw-onboarding-steps" id="dashboardGettingStartedSteps">
                    <li class="fpw-onboarding-step" data-onboarding-step="vessel">
                        <span class="fpw-onboarding-step-marker" aria-hidden="true"></span>
                        <span class="fpw-onboarding-step-label">Add your vessel</span>
                        <button type="button" class="btn-secondary" data-onboarding-open="addVesselBtn">Add your vessel</button>
                        <span class="fpw-onboarding-step-status" data-onboarding-step-status>Not complete</span>
                    </li>
                    <li class="fpw-onboarding-step" data-onboarding-step="contact">
                        <span class="fpw-onboarding-step-marker" aria-hidden="true"></span>
                        <span class="fpw-onboarding-step-label">Add a shore contact</span>
                        <button type="button" class="btn-secondary" data-onboarding-open="addContactBtn">Add a shore contact</button>
                        <span class="fpw-onboarding-step-status" data-onboarding-step-status>Not complete</span>
                    </li>
                    <li class="fpw-onboarding-step" data-onboarding-step="passengers">
                        <span class="fpw-onboarding-step-marker" aria-hidden="true"></span>
                        <span class="fpw-onboarding-step-label">Add passengers (optional)</span>
                        <span class="fpw-onboarding-step-status" data-onboarding-step-status>Optional</span>
                    </li>
                    <li class="fpw-onboarding-step" data-onboarding-step="operator">
                        <span class="fpw-onboarding-step-marker" aria-hidden="true"></span>
                        <span class="fpw-onboarding-step-label">Add an operator</span>
                        <button type="button" class="btn-secondary" data-onboarding-open="addOperatorBtn">Add an operator</button>
                        <span class="fpw-onboarding-step-status" data-onboarding-step-status>Not complete</span>
                    </li>
                    <li class="fpw-onboarding-step" data-onboarding-step="waypoints">
                        <span class="fpw-onboarding-step-marker" aria-hidden="true"></span>
                        <span class="fpw-onboarding-step-label">Add waypoints</span>
                        <button type="button" class="btn-secondary" data-onboarding-open="addWaypointBtn">Add waypoints</button>
                        <span class="fpw-onboarding-step-status" data-onboarding-step-status>0 of 2 added</span>
                    </li>
                </ol>
                <p class="card-subtitle">Add a starting waypoint—such as your home port—and at least one destination.</p>
                <div class="fpw-onboarding-checklist-footer">
                    <p class="fpw-onboarding-status" id="dashboardGettingStartedStatus" role="status" aria-live="polite"></p>
                    <button type="button" class="btn-primary" id="dashboardGettingStartedContinueBtn">Continue Setup</button>
                    <p class="fpw-onboarding-complete d-none" id="dashboardGettingStartedComplete" role="status">
                        <span aria-hidden="true">✓</span> Getting Started complete
                    </p>
                </div>
            </div>
        </section>

        <section class="dashboard-card panel-floatlike next-steps-panel fpw-dashboard-next-step" id="recommendedNextStepsPanel" aria-labelledby="recommendedNextStepsTitle">
            <div class="fpw-dashboard-next-step-mark" aria-hidden="true"></div>
            <div class="card-body">
                <h2 id="recommendedNextStepsTitle">NEXT STEP</h2>
                <div id="nextStepsList" class="next-steps-list"></div>
                <p id="nextStepsEmpty" class="empty d-none">No immediate action items. Your core dashboard setup is in place.</p>
            </div>
        </section>

        <section class="dashboard-card panel-floatlike expedition-panel fpw-dashboard-section" id="expeditionTimelinePanel" aria-labelledby="expeditionTimelineTitle" data-tour-id="dashboard-route-workspace">
            <div class="card-header">
                <div class="card-title">
                    <h2 id="expeditionTimelineTitle">Routes</h2>
                    <p class="fpw-routes-workspace-subtitle">Create and manage your saved boating routes.</p>
                </div>
                <div class="card-actions">
                    <button type="button" class="btn-secondary" id="toggleRoutesPanelBtn" aria-controls="expeditionTimelinePanelBody" aria-expanded="true">Collapse</button>
                    <button type="button" class="btn-primary" id="openRouteBuilderBtn" data-tour-id="dashboard-create-route">+ Create Route</button>
                </div>
            </div>
            <div class="card-body fpw-dashboard-scroll-body" id="expeditionTimelinePanelBody">
                <div id="expeditionTimelineLoading" class="expedition-state mb-3" role="status">Loading expedition timeline...</div>

                <div id="expeditionTimelineUnauthorized" class="expedition-state d-none mb-3" role="alert">
                    Session expired. Please <a href="<cfoutput>#request.fpwBase#</cfoutput>/app/login.cfm">log in</a> to view your expedition timeline.
                </div>

                <div id="expeditionTimelineError" class="expedition-state d-none mb-3" role="alert">
                    <div id="expeditionTimelineErrorText">Unable to load expedition timeline.</div>
                    <button type="button" id="expeditionTimelineRetry" class="btn-secondary mt-2">Retry</button>
                </div>

                <div id="expeditionTimelineBody" class="d-none">
                    <div id="expeditionRouteList" class="expedition-route-list mb-3"></div>
                    <div id="expeditionRouteEmpty" class="expedition-state d-none mb-3">Click <strong>+ Create Route</strong> to create your first expedition route.</div>
                    <div id="expeditionTimelineAccordion" class="expedition-route-overview"></div>
                </div>
            </div>
        </section>

        <section class="dashboard-card panel-floatlike setup-intro-panel fpw-dashboard-setup" id="boatTripSetupPanel" aria-labelledby="boatTripSetupTitle">
            <div class="card-header">
                <div class="card-title">
                    <h2 id="boatTripSetupTitle">Boat &amp; Trip Setup</h2>
                </div>
            </div>
            <div class="card-body">
                <p class="setup-intro-copy" id="setupIntroCopy">Current setup totals reflect your existing vessels, contacts, crew, operators, and waypoints.</p>
                <div class="setup-intro-stats fpw-setup-grid">
                    <a class="fpw-setup-tile" href="#vesselsPanel">
                        <span class="fpw-setup-icon fpw-setup-icon-vessels" aria-hidden="true"></span>
                        <span class="fpw-setup-title">Vessels</span>
                        <span class="fpw-setup-value-row"><span class="fpw-setup-value" id="setupMetricVessels">0</span></span>
                        <span class="fpw-setup-copy">Manage your saved vessels</span>
                    </a>
                    <a class="fpw-setup-tile" href="#contactsPanel">
                        <span class="fpw-setup-icon fpw-setup-icon-contacts" aria-hidden="true"></span>
                        <span class="fpw-setup-title">Contacts</span>
                        <span class="fpw-setup-value-row"><span class="fpw-setup-value" id="setupMetricContacts">0</span></span>
                        <span class="fpw-setup-copy">Your trip contacts &amp; groups</span>
                    </a>
                    <a class="fpw-setup-tile" href="#passengersPanel">
                        <span class="fpw-setup-icon fpw-setup-icon-crew" aria-hidden="true"></span>
                        <span class="fpw-setup-title">Crew</span>
                        <span class="fpw-setup-value-row"><span class="fpw-setup-value" id="setupMetricPassengers">0</span></span>
                        <span class="fpw-setup-copy">Crew members on file</span>
                    </a>
                    <a class="fpw-setup-tile" href="#operatorsPanel">
                        <span class="fpw-setup-icon fpw-setup-icon-operators" aria-hidden="true"></span>
                        <span class="fpw-setup-title">Operators</span>
                        <span class="fpw-setup-value-row"><span class="fpw-setup-value" id="setupMetricOperators">0</span></span>
                        <span class="fpw-setup-copy">Designated boat operators</span>
                    </a>
                    <a class="fpw-setup-tile" href="#waypointsPanel">
                        <span class="fpw-setup-icon fpw-setup-icon-waypoints" aria-hidden="true"></span>
                        <span class="fpw-setup-title">Waypoints</span>
                        <span class="fpw-setup-value-row"><span class="fpw-setup-value" id="setupMetricWaypoints">0</span></span>
                        <span class="fpw-setup-copy">Saved locations &amp; markers</span>
                    </a>
                </div>
            </div>
        </section>

        <section class="fpw-dashboard-manage-heading" aria-labelledby="manageSavedItemsTitle">
            <h2 id="manageSavedItemsTitle">Manage Saved Items</h2>
        </section>

        <div class="fpw-dashboard-manage-grid">
            <section class="dashboard-card panel-floatlike fpw-manage-panel" id="vesselsPanel" data-tour-id="dashboard-vessel-setup">
                <div class="card-header">
                    <div class="card-title">
                        <h2>Saved Vessels</h2>
                        <small class="card-subtitle" id="vesselsSummary">Loading...</small>
                    </div>
                    <div class="card-actions">
                        <button class="btn-primary" type="button" id="addVesselBtn">+ Add</button>
                    </div>
                </div>
                <div class="card-body fpw-dashboard-scroll-body">
                    <p id="vesselsMessage" class="empty">Loading vessels...</p>
                    <div id="vesselsList"></div>
                </div>
            </section>

            <section class="dashboard-card panel-floatlike fpw-manage-panel" id="contactsPanel" data-tour-id="dashboard-contacts-setup">
                <div class="card-header">
                    <div class="card-title">
                        <h2>Trip Contacts</h2>
                        <small class="card-subtitle" id="contactsSummary">Loading...</small>
                    </div>
                    <div class="card-actions">
                        <button class="btn-primary" id="addContactBtn">+ Add</button>
                    </div>
                </div>
                <div class="card-body fpw-dashboard-scroll-body">
                    <p id="contactsMessage" class="empty">Loading contacts...</p>
                    <div id="contactsList"></div>
                </div>
            </section>
        </div>

        <div class="fpw-dashboard-manage-grid fpw-dashboard-manage-grid-secondary">
            <section class="dashboard-card panel-floatlike fpw-manage-panel" id="passengersPanel" data-tour-id="dashboard-passengers-setup">
                <div class="card-header">
                    <div class="card-title">
                        <h2>Passengers &amp; Crew</h2>
                        <small class="card-subtitle" id="passengersSummary">Loading...</small>
                    </div>
                    <div class="card-actions">
                        <button class="btn-primary" id="addPassengerBtn">+ Add</button>
                    </div>
                </div>
                <div class="card-body fpw-dashboard-scroll-body">
                    <p id="passengersMessage" class="empty">Loading passengers...</p>
                    <div id="passengersList"></div>
                </div>
            </section>

            <section class="dashboard-card panel-floatlike fpw-manage-panel" id="operatorsPanel" data-tour-id="dashboard-operators-setup">
                <div class="card-header">
                    <div class="card-title">
                        <h2>Operators</h2>
                        <small class="card-subtitle" id="operatorsSummary">Loading...</small>
                    </div>
                    <div class="card-actions">
                        <button class="btn-primary" id="addOperatorBtn">+ Add</button>
                    </div>
                </div>
                <div class="card-body fpw-dashboard-scroll-body">
                    <p id="operatorsMessage" class="empty">Loading operators...</p>
                    <div id="operatorsList"></div>
                </div>
            </section>
        </div>

        <section class="dashboard-card panel-floatlike fpw-manage-panel fpw-waypoints-panel" id="waypointsPanel" data-tour-id="dashboard-waypoints">
            <div class="card-header">
                <div class="card-title">
                    <h2>Waypoints</h2>
                    <small class="card-subtitle" id="waypointsSummary">Loading...</small>
                </div>
                <div class="card-actions">
                    <button class="btn-primary" id="addWaypointBtn">+ Add</button>
                </div>
            </div>
            <div class="card-body fpw-dashboard-scroll-body">
                <p id="waypointsMessage" class="empty">Loading waypoints...</p>
                <div id="waypointsList"></div>
            </div>
        </section>

        <section class="dashboard-card panel-floatlike quick-actions-panel fpw-dashboard-utility-hidden" id="quickActionsPanel" aria-labelledby="quickActionsTitle">
            <div class="card-header">
                <div class="card-title">
                    <h2 id="quickActionsTitle">Quick Actions</h2>
                </div>
            </div>
            <div class="card-body">
                <div class="quick-actions-list">
                    <button type="button" class="btn-secondary quick-action-btn" data-quick-action="generate-route">Generate Route</button>
                    <button type="button" class="btn-secondary quick-action-btn" data-quick-action="add-vessel">Add Vessel</button>
                    <button type="button" class="btn-secondary quick-action-btn" data-quick-action="add-contact">Add Contact</button>
                    <button type="button" class="btn-secondary quick-action-btn" data-quick-action="add-operator">Add Operator</button>
                    <button type="button" class="btn-secondary quick-action-btn" data-quick-action="add-waypoint">Add Waypoint</button>
                </div>
            </div>
        </section>
    </main>
</div>

<cfinclude template="../includes/footer.cfm">

<div class="modal fade fpw-welcome-modal" id="welcomeOnboardingModal" tabindex="-1" aria-labelledby="welcomeOnboardingTitle" aria-describedby="welcomeOnboardingDescription" aria-hidden="true" data-bs-backdrop="static" data-bs-keyboard="false">
    <div class="modal-dialog modal-lg modal-dialog-centered modal-dialog-scrollable fpw-welcome-dialog">
        <div class="modal-content dashboard-card">
            <div class="modal-header card-header">
                <div>
                    <p class="fpw-welcome-kicker">Your first trip starts here</p>
                    <h2 class="modal-title card-title" id="welcomeOnboardingTitle">Welcome to FloatPlanWizard</h2>
                </div>
                <button type="button" class="btn-close" id="welcomeOnboardingCloseBtn" aria-label="Close welcome"></button>
            </div>
            <div class="modal-body card-body">
                <p class="fpw-welcome-introduction" id="welcomeOnboardingDescription">FPW helps you plan your trip, share the important details with someone ashore, and keep them updated through supported check-ins and notices.</p>
                <p class="fpw-welcome-access-message d-none" id="welcomeOnboardingAccessMessage"></p>

                <section class="fpw-welcome-route-setup" aria-labelledby="fpwWelcomeRouteSetupTitle">
                    <h3 id="fpwWelcomeRouteSetupTitle">Get Ready to Create Your First Route</h3>
                    <p>Before creating a route and active float plan, save:</p>
                    <ul class="fpw-welcome-requirements">
                        <li><strong>1 vessel</strong></li>
                        <li><strong>1 shore contact with a phone number</strong></li>
                        <li><strong>1 operator</strong></li>
                        <li><strong>At least 2 waypoints</strong></li>
                        <li><strong>Passengers, when anyone else will be aboard</strong></li>
                    </ul>
                    <p class="fpw-welcome-helper">Two waypoints create one complete one-way leg: a starting point and a destination. A round trip requires at least two legs.</p>
                    <p class="fpw-welcome-helper">Please get your shore contact’s permission before using their phone number.</p>
                    <p class="fpw-welcome-helper">Passengers are optional, but strongly recommended when you are not cruising solo.</p>
                </section>

                <div class="alert alert-danger d-none fpw-welcome-error" id="welcomeOnboardingError" role="alert" aria-live="assertive"></div>
            </div>
            <div class="modal-footer card-footer fpw-welcome-actions">
                <button type="button" class="btn-primary" id="welcomeOnboardingAddBoatBtn">Start by Adding My Vessel</button>
                <button type="button" class="btn-secondary" id="welcomeOnboardingExploreBtn">Explore the Dashboard</button>
                <button type="button" class="fpw-welcome-tour-btn" id="welcomeOnboardingTourBtn">Show Me Around</button>
            </div>
        </div>
    </div>
</div>

<div class="modal fade" id="confirmModal" tabindex="-1" aria-labelledby="confirmModalLabel" aria-hidden="true" data-bs-backdrop="static" data-bs-keyboard="false">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content dashboard-card">
            <div class="modal-header card-header">
                <h5 class="modal-title card-title" id="confirmModalLabel">Please Confirm</h5>
                <button type="button" class="btn-close" id="routeBuilderCloseBtn" aria-label="Close"></button>
            </div>
            <div class="modal-body card-body">
                <p id="confirmModalMessage" class="mb-0"></p>
            </div>
            <div class="modal-footer card-footer">
                <button type="button" class="btn-secondary" data-bs-dismiss="modal">Cancel</button>
                <button type="button" class="btn-primary" id="confirmModalOk">Confirm</button>
            </div>
        </div>
    </div>
</div>

<div class="modal fade" id="alertModal" tabindex="-1" aria-labelledby="alertModalLabel" aria-hidden="true" data-bs-backdrop="static" data-bs-keyboard="false">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content dashboard-card">
            <div class="modal-header card-header">
                <h5 class="modal-title card-title" id="alertModalLabel">Notice</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
            </div>
            <div class="modal-body card-body">
                <p id="alertModalMessage" class="mb-0"></p>
            </div>
            <div class="modal-footer card-footer">
                <button type="button" class="btn-primary" data-bs-dismiss="modal">OK</button>
            </div>
        </div>
    </div>
</div>

<div class="modal fade" id="followShareModal" tabindex="-1" aria-labelledby="followShareModalLabel" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content dashboard-card fpw-follow-share-modal">
            <div class="modal-header card-header">
                <h5 class="modal-title card-title" id="followShareModalLabel">Share Follow Link</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
            </div>
            <div class="modal-body card-body">
                <p class="fpw-follow-share-copy">Share this Private Trip page link with family, friends, or trip contacts.</p>
                <label class="fpw-follow-share-label" for="followShareUrl">Follow Page Link</label>
                <input type="text" class="form-control fpw-follow-share-url" id="followShareUrl" readonly>
                <p class="fpw-follow-share-status" id="followShareStatus" aria-live="polite"></p>
            </div>
            <div class="modal-footer card-footer fpw-follow-share-actions">
                <a class="btn-secondary fpw-follow-share-open" id="followShareOpenLink" href="#" target="_blank" rel="noopener">Open Follow Page</a>
                <a class="btn-secondary fpw-follow-share-sms" id="followShareSmsLink" href="#">Send by Text Message</a>
                <button type="button" class="btn-primary" id="followShareCopyBtn">Copy Link</button>
            </div>
        </div>
    </div>
</div>

<div class="modal fade fpw-wiz-reference fpw-asset-modal" data-asset-add="addPassengerBtn" id="passengerModal" tabindex="-1" aria-labelledby="passengerModalLabel" aria-hidden="true" data-bs-backdrop="static" data-bs-keyboard="false">
    <div class="modal-dialog modal-lg modal-dialog-centered modal-dialog-scrollable">
        <div class="modal-content wiz-dialog">
            <div class="modal-header wiz-header">
                <span class="wiz-brand-icon" aria-hidden="true"><img src="<cfoutput>#request.fpwBase#</cfoutput>/assets/images/navigation/icon-user.svg" width="25" height="25" alt=""></span>
                <h5 class="modal-title wiz-header-title" id="passengerModalLabel">Passenger/Crew</h5>
                <button type="button" class="fpw-asset-cancel" data-bs-dismiss="modal">Cancel</button>
                <button type="button" class="btn-close wiz-close" data-bs-dismiss="modal" aria-label="Close"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="m6 6 12 12M18 6 6 18"/></svg></button>
            </div>
            <div class="modal-body wiz-body">
                <form id="passengerForm" novalidate>
                    <input type="hidden" id="passengerId" value="0">
                    <div class="mb-3">
                        <label class="form-label wiz-label" for="passengerName">Name *</label>
                        <input type="text" class="form-control wiz-control" id="passengerName" required>
                        <div class="invalid-feedback" id="passengerNameError"></div>
                    </div>
                    <div class="row">
                        <div class="col-md-6 mb-3">
                            <label class="form-label wiz-label" for="passengerPhone">Phone</label>
                            <input type="text" class="form-control wiz-control" id="passengerPhone">
                            <div class="invalid-feedback" id="passengerPhoneError"></div>
                        </div>
                        <div class="col-md-3 mb-3">
                            <label class="form-label wiz-label" for="passengerAge">Age</label>
                            <input type="text" class="form-control wiz-control" id="passengerAge">
                        </div>
                        <div class="col-md-3 mb-3">
                            <label class="form-label wiz-label" for="passengerGender">Gender</label>
                            <input type="text" class="form-control wiz-control" id="passengerGender">
                        </div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label wiz-label" for="passengerNotes">Notes</label>
                        <textarea class="form-control wiz-control" id="passengerNotes" rows="2"></textarea>
                    </div>
                </form>
            </div>
            <div class="modal-footer wiz-footer">
                <button type="button" class="wiz-btn is-secondary wiz-footer-middle" id="savePassengerBtn">Save Passenger</button>
            </div>
        </div>
    </div>
</div>

<div class="modal fade fpw-wiz-reference fpw-asset-modal" data-asset-add="addOperatorBtn" id="operatorModal" tabindex="-1" aria-labelledby="operatorModalLabel" aria-hidden="true" data-bs-backdrop="static" data-bs-keyboard="false">
    <div class="modal-dialog modal-lg modal-dialog-centered modal-dialog-scrollable">
        <div class="modal-content wiz-dialog">
            <div class="modal-header wiz-header">
                <span class="wiz-brand-icon" aria-hidden="true"><img src="<cfoutput>#request.fpwBase#</cfoutput>/assets/images/navigation/icon-user.svg" width="25" height="25" alt=""></span>
                <h5 class="modal-title wiz-header-title" id="operatorModalLabel">Operator</h5>
                <button type="button" class="fpw-asset-cancel" data-bs-dismiss="modal">Cancel</button>
                <button type="button" class="btn-close wiz-close" data-bs-dismiss="modal" aria-label="Close"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="m6 6 12 12M18 6 6 18"/></svg></button>
            </div>
            <div class="modal-body wiz-body">
                <form id="operatorForm" novalidate>
                    <input type="hidden" id="operatorId" value="0">
                    <div class="mb-3">
                        <label class="form-label wiz-label" for="operatorName">Name *</label>
                        <input type="text" class="form-control wiz-control" id="operatorName" required>
                        <div class="invalid-feedback" id="operatorNameError"></div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label wiz-label" for="operatorPhone">Phone</label>
                        <input type="text" class="form-control wiz-control" id="operatorPhone">
                        <div class="invalid-feedback" id="operatorPhoneError"></div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label wiz-label" for="operatorNotes">Notes</label>
                        <textarea class="form-control wiz-control" id="operatorNotes" rows="2"></textarea>
                    </div>
                </form>
            </div>
            <div class="modal-footer wiz-footer">
                <button type="button" class="wiz-btn is-secondary wiz-footer-middle" id="saveOperatorBtn">Save Operator</button>
            </div>
        </div>
    </div>
</div>

<div class="modal fade fpw-wiz-reference fpw-asset-modal" data-asset-add="addWaypointBtn" id="waypointModal" tabindex="-1" aria-labelledby="waypointModalLabel" aria-hidden="true" data-bs-backdrop="static" data-bs-keyboard="false">
    <div class="modal-dialog modal-lg modal-dialog-centered modal-dialog-scrollable">
        <div class="modal-content wiz-dialog">
            <div class="modal-header wiz-header">
                <span class="wiz-brand-icon" aria-hidden="true"><img src="<cfoutput>#request.fpwBase#</cfoutput>/assets/images/navigation/icon-pin.svg" width="25" height="25" alt=""></span>
                <h5 class="modal-title wiz-header-title" id="waypointModalLabel">Waypoint</h5>
                <button type="button" class="fpw-asset-cancel" data-bs-dismiss="modal">Cancel</button>
                <button type="button" class="btn-close wiz-close" data-bs-dismiss="modal" aria-label="Close"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="m6 6 12 12M18 6 6 18"/></svg></button>
            </div>
            <div class="modal-body wiz-body">
                <form id="waypointForm" novalidate>
                    <input type="hidden" id="waypointId" value="0">
                    <div id="waypointMap" class="waypoint-map-frame"></div>
                    <div class="small text-muted mt-1">Tip: drag the marker or click the map to reposition.</div>
                    <div class="mb-3 mt-3">
                        <label class="form-label wiz-label" for="waypointName">Name *</label>
                        <input type="text" class="form-control wiz-control" id="waypointName" maxlength="45" required>
                        <div class="invalid-feedback" id="waypointNameError"></div>
                    </div>
                    <div class="row">
                        <div class="col-md-6 mb-3">
                            <label class="form-label wiz-label" for="waypointLatitude">Latitude</label>
                            <input type="text" class="form-control wiz-control" id="waypointLatitude">
                        </div>
                        <div class="col-md-6 mb-3">
                            <label class="form-label wiz-label" for="waypointLongitude">Longitude</label>
                            <input type="text" class="form-control wiz-control" id="waypointLongitude">
                        </div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label wiz-label" for="waypointNotes">Notes</label>
                        <textarea class="form-control wiz-control" id="waypointNotes" rows="2"></textarea>
                    </div>
                </form>
            </div>
            <div class="modal-footer wiz-footer">
                <button type="button" class="wiz-btn is-secondary wiz-footer-middle" id="saveWaypointBtn">Save Waypoint</button>
            </div>
        </div>
    </div>
</div>

<div class="modal fade fpw-wiz-reference fpw-asset-modal" data-asset-add="addContactBtn" id="contactModal" tabindex="-1" aria-labelledby="contactModalLabel" aria-hidden="true" data-bs-backdrop="static" data-bs-keyboard="false">
    <div class="modal-dialog modal-lg modal-dialog-centered modal-dialog-scrollable">
        <div class="modal-content wiz-dialog">
            <div class="modal-header wiz-header">
                <span class="wiz-brand-icon" aria-hidden="true"><img src="<cfoutput>#request.fpwBase#</cfoutput>/assets/images/navigation/icon-user.svg" width="25" height="25" alt=""></span>
                <h5 class="modal-title wiz-header-title" id="contactModalLabel">Contact</h5>
                <button type="button" class="fpw-asset-cancel" data-bs-dismiss="modal">Cancel</button>
                <button type="button" class="btn-close wiz-close" data-bs-dismiss="modal" aria-label="Close"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="m6 6 12 12M18 6 6 18"/></svg></button>
            </div>
            <div class="modal-body wiz-body">
                <form id="contactForm" novalidate>
                    <input type="hidden" id="contactId" value="0">
                    <div class="mb-3">
                        <label class="form-label wiz-label" for="contactName">Name *</label>
                        <input type="text" class="form-control wiz-control" id="contactName" required>
                        <div class="invalid-feedback" id="contactNameError"></div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label wiz-label" for="contactPhone">Phone *</label>
                        <input type="text" class="form-control wiz-control" id="contactPhone" required pattern="^\+?1?\s*(?:\(\d{3}\)|\d{3})[\s.\-]?\d{3}[\s.\-]?\d{4}$" title="Use a valid US phone number">
                        <div class="invalid-feedback" id="contactPhoneError"></div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label wiz-label" for="contactEmail">Email *</label>
                        <input type="email" class="form-control wiz-control" id="contactEmail" required>
                        <div class="invalid-feedback" id="contactEmailError"></div>
                    </div>
                </form>
            </div>
            <div class="modal-footer wiz-footer">
                <button type="button" class="wiz-btn is-secondary wiz-footer-middle" id="saveContactBtn">Save Contact</button>
            </div>
        </div>
    </div>
</div>

<div class="modal fade" id="vesselModal" tabindex="-1" aria-labelledby="vesselModalLabel" aria-hidden="true" data-bs-backdrop="static" data-bs-keyboard="false">
    <div class="modal-dialog modal-lg modal-dialog-scrollable wiz-overlay">
        <div class="modal-content dashboard-card wiz-dialog">
            <div class="modal-header card-header wiz-header">
                <span class="wiz-brand-icon vessel-wizard-only"><img src="<cfoutput>#request.fpwBase#</cfoutput>/assets/images/navigation/icon-boat-vessel.svg" width="25" height="25" alt=""></span>
                <div>
                    <h5 class="modal-title card-title wiz-header-title" id="vesselModalLabel">Vessel</h5>
                    <div class="wiz-header-sub vessel-wizard-only" id="vesselWizardSubtitle"><span>Set up your vessel</span><span id="vesselSaveNotice" role="status" aria-atomic="true"></span></div>
                </div>
                <button type="button" class="vessel-wizard-only vessel-wizard-cancel" data-bs-dismiss="modal">Cancel</button>
                <button type="button" class="btn-close wiz-close" data-bs-dismiss="modal" aria-label="Close"><svg class="vessel-wizard-only" aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="m6 6 12 12M18 6 6 18"/></svg></button>
            </div>
            <div id="vesselWizardProgress" class="wiz-progress vessel-wizard-only" role="list" aria-label="Step progress"></div>
            <template id="vesselWizardStepMarker">
                <div class="wiz-step-item" role="listitem">
                    <button type="button" class="wiz-step">
                        <span class="wiz-step-number" aria-hidden="true"><span></span><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="m5 12 4 4L19 6"/></svg></span>
                        <span class="wiz-step-label"><span></span></span><span class="wiz-step-track" aria-hidden="true"></span>
                    </button>
                </div>
            </template>
            <div class="modal-body card-body wiz-body">
                <form id="vesselForm" novalidate>
                    <input type="hidden" id="vesselId" value="0">

                    <fieldset class="border rounded p-3 mb-3">
                        <legend class="float-none w-auto px-2 fs-6 fw-semibold">Vessel Basics</legend>
                        <div class="mb-3">
                            <label class="form-label" for="vesselImage">Vessel Image</label>
                            <div class="fpw-vessel-image-editor">
                                <div class="fpw-vessel-image-preview" id="vesselImagePreview">
                                    <img class="d-none" id="vesselImagePreviewImg" alt="Vessel image preview">
                                    <span id="vesselImagePreviewEmpty">No image selected</span>
                                </div>
                                <div>
                                    <input type="file" class="form-control" id="vesselImage" accept=".jpg,.jpeg,.png,.webp,image/jpeg,image/png,image/webp">
                                    <div class="form-text">Public/shareable. JPG, PNG, or WebP up to 5MB.</div>
                                    <div class="invalid-feedback" id="vesselImageError"></div>
                                    <button type="button" class="btn-secondary mt-2 d-none" id="removeVesselImageBtn">Remove image</button>
                                </div>
                            </div>
                        </div>
                        <div class="mb-3">
                            <label class="form-label" for="vesselName">Vessel Name *</label>
                            <input type="text" class="form-control" id="vesselName" required>
                            <div class="invalid-feedback" id="vesselNameError"></div>
                        </div>
                        <div class="row">
                            <div class="col-md-4 mb-3">
                                <label class="form-label" for="vesselType">Type *</label>
                                <input type="text" class="form-control" id="vesselType" required>
                                <div class="invalid-feedback" id="vesselTypeError"></div>
                            </div>
                            <div class="col-md-4 mb-3">
                                <label class="form-label" for="vesselLength">Length *</label>
                                <input type="text" class="form-control" id="vesselLength" required>
                                <div class="invalid-feedback" id="vesselLengthError"></div>
                            </div>
                            <div class="col-md-4 mb-3">
                                <label class="form-label" for="vesselColor">Hull Color *</label>
                                <input type="text" class="form-control" id="vesselColor" required>
                                <div class="invalid-feedback" id="vesselColorError"></div>
                            </div>
                        </div>
                        <div class="form-check mb-3">
                            <input class="form-check-input" type="checkbox" id="vesselIsDefault">
                            <label class="form-check-label" for="vesselIsDefault">Default Vessel - used for route calculations</label>
                        </div>
                        <div class="mb-3">
                            <label class="form-label" for="vesselRegistration">Registration</label>
                            <input type="text" class="form-control" id="vesselRegistration">
                        </div>
                        <div class="row">
                            <div class="col-md-12 mb-3">
                                <label class="form-label" for="vesselHomePort">Hailing Port</label>
                                <input type="text" class="form-control" id="vesselHomePort">
                            </div>
                        </div>
                        <div class="row">
                            <div class="col-md-6 mb-3">
                                <label class="form-label" for="vesselMake">Make</label>
                                <input type="text" class="form-control" id="vesselMake">
                            </div>
                            <div class="col-md-6 mb-3">
                                <label class="form-label" for="vesselModel">Model</label>
                                <input type="text" class="form-control" id="vesselModel">
                            </div>
                        </div>
                    </fieldset>

                    <fieldset class="border rounded p-3 mb-3">
                        <legend class="float-none w-auto px-2 fs-6 fw-semibold">Identification</legend>
                        <div class="row">
                            <div class="col-md-6 mb-3"><label class="form-label" for="vesselHin">HIN</label><input type="text" class="form-control" id="vesselHin" maxlength="255"></div>
                            <div class="col-md-3 mb-3"><label class="form-label" for="vesselYearBuilt">Year Built</label><input type="text" class="form-control" id="vesselYearBuilt" maxlength="45"></div>
                            <div class="col-md-3 mb-3"><label class="form-label" for="vesselDraft">Draft</label><input type="text" class="form-control" id="vesselDraft" maxlength="45"></div>
                        </div>
                        <div class="row">
                            <div class="col-md-4 mb-3">
                                <label class="form-label" for="vesselHullMaterial">Hull Material</label>
                                <select class="form-select" id="vesselHullMaterial">
                                    <option value="">Select hull material</option><option value="Aluminum">Aluminum</option><option value="Composite">Composite</option><option value="Concrete">Concrete</option><option value="Fabric">Fabric</option><option value="Fiberglass">Fiberglass</option><option value="Plastic">Plastic</option><option value="Steel">Steel</option><option value="Wood">Wood</option>
                                </select>
                            </div>
                            <div class="col-md-8 mb-3"><label class="form-label" for="vesselProminentFeatures">Prominent Features</label><input type="text" class="form-control" id="vesselProminentFeatures" maxlength="255"></div>
                        </div>
                    </fieldset>

                    <fieldset class="border rounded p-3 mb-3">
                        <legend class="float-none w-auto px-2 fs-6 fw-semibold">Communications</legend>
                        <div class="row">
                            <div class="col-md-6 mb-3"><label class="form-label" for="vesselCallSignNumber">Radio Call Sign</label><input type="text" class="form-control" id="vesselCallSignNumber" maxlength="255"></div>
                            <div class="col-md-6 mb-3"><label class="form-label" for="vesselDscMmsi">MMSI</label><input type="text" class="form-control" id="vesselDscMmsi" maxlength="150"></div>
                        </div>
                        <div class="row">
                            <div class="col-md-4 mb-3">
                                <label class="form-label" for="vesselRadio1Type">Primary Radio Type</label>
                                <select class="form-select" id="vesselRadio1Type"><option value="">Select radio type</option><option value="none">None</option><option value="CB">CB</option><option value="HF">HF</option><option value="MF">MF</option><option value="VHF-FM">VHF-FM</option></select>
                            </div>
                            <div class="col-md-8 mb-3"><label class="form-label" for="vesselRadio1Channel">Primary Channel / Frequency Monitored</label><input type="text" class="form-control" id="vesselRadio1Channel" maxlength="255"></div>
                        </div>
                        <div class="row">
                            <div class="col-md-4 mb-3">
                                <label class="form-label" for="vesselRadio2Type">Secondary Radio Type</label>
                                <select class="form-select" id="vesselRadio2Type"><option value="">Select radio type</option><option value="none">None</option><option value="CB">CB</option><option value="HF">HF</option><option value="MF">MF</option><option value="VHF-FM">VHF-FM</option></select>
                            </div>
                            <div class="col-md-8 mb-3"><label class="form-label" for="vesselRadio2Channel">Secondary Channel / Frequency Monitored</label><input type="text" class="form-control" id="vesselRadio2Channel" maxlength="255"></div>
                        </div>
                        <div class="row">
                            <div class="col-md-6 mb-3"><label class="form-label" for="vesselMobilePhone">Vessel / Onboard Mobile Phone</label><input type="tel" class="form-control" id="vesselMobilePhone" maxlength="45"><div class="form-text">This does not change the phone number on your Account.</div></div>
                            <div class="col-md-6 mb-3"><label class="form-label" for="vesselSatellitePhone">Satellite Phone</label><input type="tel" class="form-control" id="vesselSatellitePhone" maxlength="45"></div>
                        </div>
                    </fieldset>

                    <fieldset class="border rounded p-3 mb-3">
                        <legend class="float-none w-auto px-2 fs-6 fw-semibold">Propulsion &amp; Fuel</legend>
                        <h6>Primary Propulsion</h6>
                        <div class="row">
                            <div class="col-md-4 mb-3"><label class="form-label" for="vesselPrimaryPropulsion">Primary Propulsion Details</label><input type="text" class="form-control" id="vesselPrimaryPropulsion" maxlength="45"></div>
                            <div class="col-md-4 mb-3">
                                <label class="form-label" for="vesselPrimaryPropulsionType">Propulsion Type</label>
                                <select class="form-select" id="vesselPrimaryPropulsionType"><option value="">Select propulsion type</option><option value="Diesel IB">Diesel IB</option><option value="Diesel IO">Diesel IO</option><option value="Diesel OB">Diesel OB</option><option value="Electric IB">Electric IB</option><option value="Electric IO">Electric IO</option><option value="Electric OB">Electric OB</option><option value="Fan">Fan</option><option value="Gas IB">Gas IB</option><option value="Gas IO">Gas IO</option><option value="Gas OB">Gas OB</option><option value="Oar">Oar</option><option value="Paddle">Paddle</option><option value="Wind">Wind</option></select>
                            </div>
                            <div class="col-md-2 mb-3"><label class="form-label" for="vesselNumberPrimary">Number of Engines</label><input type="number" class="form-control" id="vesselNumberPrimary" min="0" step="1" inputmode="numeric"></div>
                            <div class="col-md-2 mb-3"><label class="form-label" for="vesselPrimaryFuelCapacity">Primary Fuel Capacity (gal)</label><input type="number" class="form-control" id="vesselPrimaryFuelCapacity" min="0" step="0.01" inputmode="decimal"></div>
                        </div>
                        <h6>Auxiliary Propulsion</h6>
                        <div class="row">
                            <div class="col-md-4 mb-3"><label class="form-label" for="vesselAuxPropulsion">Auxiliary Propulsion Details</label><input type="text" class="form-control" id="vesselAuxPropulsion" maxlength="45"></div>
                            <div class="col-md-4 mb-3">
                                <label class="form-label" for="vesselAuxPropulsionType">Propulsion Type</label>
                                <select class="form-select" id="vesselAuxPropulsionType"><option value="">Select propulsion type</option><option value="none">None</option><option value="Diesel IB">Diesel IB</option><option value="Diesel IO">Diesel IO</option><option value="Diesel OB">Diesel OB</option><option value="Electric IB">Electric IB</option><option value="Electric IO">Electric IO</option><option value="Electric OB">Electric OB</option><option value="Fan">Fan</option><option value="Gas IB">Gas IB</option><option value="Gas IO">Gas IO</option><option value="Gas OB">Gas OB</option><option value="Oar">Oar</option><option value="Paddle">Paddle</option><option value="Wind">Wind</option></select>
                            </div>
                            <div class="col-md-2 mb-3"><label class="form-label" for="vesselNumberAux">Number of Engines</label><input type="number" class="form-control" id="vesselNumberAux" min="0" step="1" inputmode="numeric"></div>
                            <div class="col-md-2 mb-3"><label class="form-label" for="vesselAuxFuelCapacity">Auxiliary Fuel Capacity (gal)</label><input type="number" class="form-control" id="vesselAuxFuelCapacity" min="0" step="0.01" inputmode="decimal"></div>
                        </div>
                        <h6>Performance &amp; Total Fuel</h6>
                        <div class="row">
                            <div class="col-md-3 mb-3"><label class="form-label" for="vesselMaxSpeed">Max Speed (KPH)</label><input type="number" class="form-control" id="vesselMaxSpeed" min="0" step="0.01" inputmode="decimal"></div>
                            <div class="col-md-3 mb-3"><label class="form-label" for="vesselMostEfficientSpeed">Most Efficient (KPH)</label><input type="number" class="form-control" id="vesselMostEfficientSpeed" min="0" step="0.01" inputmode="decimal"></div>
                            <div class="col-md-2 mb-3"><label class="form-label" for="vesselGallonsPerHour">GPH@efficient</label><input type="number" class="form-control" id="vesselGallonsPerHour" min="0" step="0.01" inputmode="decimal"></div>
                            <div class="col-md-2 mb-3"><label class="form-label" for="vesselGphAtMaxSpeed">GPH@max</label><input type="number" class="form-control" id="vesselGphAtMaxSpeed" min="0" step="0.01" inputmode="decimal"></div>
                            <div class="col-md-2 mb-3"><label class="form-label" for="vesselFuelCapacity">Total Fuel Capacity (gal)</label><input type="number" class="form-control" id="vesselFuelCapacity" min="0" step="0.01" inputmode="decimal"></div>
                        </div>
                    </fieldset>

                    <fieldset class="border rounded p-3 mb-3">
                        <legend class="float-none w-auto px-2 fs-6 fw-semibold">Navigation</legend>
                        <div class="row row-cols-1 row-cols-sm-2 row-cols-lg-3 g-2 mb-3">
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-navigation-option" type="checkbox" id="vesselNavigationCompass" value="compass"><label class="form-check-label" for="vesselNavigationCompass">Compass</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-navigation-option" type="checkbox" id="vesselNavigationRadar" value="radar"><label class="form-check-label" for="vesselNavigationRadar">Radar</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-navigation-option" type="checkbox" id="vesselNavigationGps" value="gps_dgps"><label class="form-check-label" for="vesselNavigationGps">GPS / DGPS</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-navigation-option" type="checkbox" id="vesselNavigationDepthSounder" value="depthSounder"><label class="form-check-label" for="vesselNavigationDepthSounder">Depth Sounder</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-navigation-option" type="checkbox" id="vesselNavigationCharts" value="charts"><label class="form-check-label" for="vesselNavigationCharts">Charts</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-navigation-option" type="checkbox" id="vesselNavigationMaps" value="maps"><label class="form-check-label" for="vesselNavigationMaps">Maps</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-navigation-option" type="checkbox" id="vesselNavigationOther" value="other"><label class="form-check-label" for="vesselNavigationOther">Other</label></div></div>
                        </div>
                        <div class="mb-3 d-none" id="vesselOtherNavigationGroup"><label class="form-label" for="vesselOtherNavigation">Other Navigation Equipment</label><input type="text" class="form-control" id="vesselOtherNavigation" maxlength="255"></div>
                    </fieldset>

                    <fieldset class="border rounded p-3 mb-3">
                        <legend class="float-none w-auto px-2 fs-6 fw-semibold">Safety &amp; Distress Equipment</legend>
                        <h6>Visual Distress Signals</h6>
                        <div class="row row-cols-1 row-cols-sm-2 row-cols-lg-3 g-2 mb-3">
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-visual-distress-option" type="checkbox" id="vesselVisualElectricLight" value="ElectricDistressLight"><label class="form-check-label" for="vesselVisualElectricLight">Electric Distress Light</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-visual-distress-option" type="checkbox" id="vesselVisualFlag" value="Flag"><label class="form-check-label" for="vesselVisualFlag">Flag</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-visual-distress-option" type="checkbox" id="vesselVisualFlareAerial" value="FlareAerial"><label class="form-check-label" for="vesselVisualFlareAerial">Aerial Flare</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-visual-distress-option" type="checkbox" id="vesselVisualFlareHandheld" value="FlareHandheld"><label class="form-check-label" for="vesselVisualFlareHandheld">Handheld Flare</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-visual-distress-option" type="checkbox" id="vesselVisualSignalMirror" value="SignalMirror"><label class="form-check-label" for="vesselVisualSignalMirror">Signal Mirror</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-visual-distress-option" type="checkbox" id="vesselVisualSmoke" value="Smoke"><label class="form-check-label" for="vesselVisualSmoke">Smoke</label></div></div>
                        </div>
                        <h6>Audible Distress Signals</h6>
                        <div class="row row-cols-1 row-cols-sm-3 g-2 mb-3">
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-audible-distress-option" type="checkbox" id="vesselAudibleBell" value="Bell"><label class="form-check-label" for="vesselAudibleBell">Bell</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-audible-distress-option" type="checkbox" id="vesselAudibleHorn" value="Horn"><label class="form-check-label" for="vesselAudibleHorn">Horn</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-audible-distress-option" type="checkbox" id="vesselAudibleWhistle" value="Whistle"><label class="form-check-label" for="vesselAudibleWhistle">Whistle</label></div></div>
                        </div>
                        <div class="mb-3"><label class="form-label" for="vesselAepirb">EPIRB UIN</label><input type="text" class="form-control" id="vesselAepirb" maxlength="150" aria-describedby="vesselAepirbHelp"><div class="form-text" id="vesselAepirbHelp">If available, enter the EPIRB's 15-character unique identifier.</div></div>
                    </fieldset>

                    <fieldset class="border rounded p-3 mb-3">
                        <legend class="float-none w-auto px-2 fs-6 fw-semibold">Anchor &amp; Additional Gear</legend>
                        <div class="row align-items-end">
                            <div class="col-md-4 mb-3"><div class="form-check"><input class="form-check-input" type="checkbox" id="vesselAnchor"><label class="form-check-label" for="vesselAnchor">Anchor aboard</label></div></div>
                            <div class="col-md-8 mb-3"><label class="form-label" for="vesselAnchorLineLength">Anchor Line / Rode Length (ft)</label><input type="text" class="form-control" id="vesselAnchorLineLength" maxlength="150" inputmode="decimal"></div>
                        </div>
                        <div class="row row-cols-1 row-cols-sm-2 row-cols-lg-3 g-2 mb-3">
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-additional-gear-option" type="checkbox" id="vesselGearDewatering" value="DewateringDevice"><label class="form-check-label" for="vesselGearDewatering">Dewatering Device</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-additional-gear-option" type="checkbox" id="vesselGearExposureSuits" value="ExposureSuits"><label class="form-check-label" for="vesselGearExposureSuits">Exposure Suits</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-additional-gear-option" type="checkbox" id="vesselGearFireExtinguisher" value="FireExtinguisher"><label class="form-check-label" for="vesselGearFireExtinguisher">Fire Extinguisher</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-additional-gear-option" type="checkbox" id="vesselGearFlashlight" value="FlashlightSearchLight"><label class="form-check-label" for="vesselGearFlashlight">Flashlight / Searchlight</label></div></div>
                            <div class="col"><div class="form-check"><input class="form-check-input vessel-additional-gear-option" type="checkbox" id="vesselGearRaft" value="RaftDinghy"><label class="form-check-label" for="vesselGearRaft">Raft / Dinghy</label></div></div>
                        </div>
                    </fieldset>

                    <fieldset class="border rounded p-3 mb-0">
                        <legend class="float-none w-auto px-2 fs-6 fw-semibold">Other Equipment</legend>
                        <div class="row">
                            <div class="col-md-6 mb-3"><label class="form-label" for="vesselOtherEquipment">Other Equipment 1</label><input type="text" class="form-control" id="vesselOtherEquipment" maxlength="255"></div>
                            <div class="col-md-6 mb-3"><label class="form-label" for="vesselOtherEquipmentB">Other Equipment 2</label><input type="text" class="form-control" id="vesselOtherEquipmentB" maxlength="255"></div>
                            <div class="col-md-6 mb-3"><label class="form-label" for="vesselOtherEquipmentC">Other Equipment 3</label><input type="text" class="form-control" id="vesselOtherEquipmentC" maxlength="255"></div>
                            <div class="col-md-6 mb-3"><label class="form-label" for="vesselOtherEquipmentD">Other Equipment 4</label><input type="text" class="form-control" id="vesselOtherEquipmentD" maxlength="255"></div>
                        </div>
                    </fieldset>
                </form>
            </div>
            <div class="modal-footer card-footer wiz-footer">
                <button type="button" class="btn-secondary vessel-edit-only" data-bs-dismiss="modal">Cancel</button>
                <button type="button" class="wiz-btn wiz-footer-start vessel-wizard-only" id="vesselWizardBack"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M19 12H5m7 7-7-7 7-7"/></svg>Back</button>
                <span class="visually-hidden vessel-wizard-only" id="vesselWizardCount"></span>
                <button type="button" class="wiz-btn is-secondary wiz-footer-middle" id="saveVesselBtn" data-size-label="Save Float Plan"><span>Save Vessel</span></button>
                <button type="button" class="wiz-btn is-primary wiz-footer-end vessel-wizard-only" id="vesselWizardNext">Next<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14m-7-7 7 7-7 7"/></svg></button>
            </div>
        </div>
    </div>
</div>

<div class="modal fpw-wiz-reference" id="floatPlanWizardModal" tabindex="-1" aria-labelledby="floatPlanWizardLabel" aria-hidden="true" data-bs-backdrop="static" data-bs-keyboard="false">
    <div class="modal-dialog wiz-overlay">
        <div class="modal-content wiz-dialog">
            <header class="wiz-header">
                <div class="wiz-brand-icon"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><path d="m16.2 7.8-2.7 5.7-5.7 2.7 2.7-5.7z"/></svg></div>
                <div>
                    <h2 class="wiz-header-title mb-0" id="floatPlanWizardLabel">Float Plan Wizard</h2>
                    <div class="wiz-header-sub">Plan your trip</div>
                </div>
                <button type="button" class="wiz-close btn-close" data-bs-dismiss="modal" aria-label="Close"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="m6 6 12 12M18 6 6 18"/></svg></button>
            </header>
            <div id="wizardApp" class="wiz-app" data-init="manual" data-contact-step="4" data-total-steps="6">
                <div v-if="isLoading" class="text-center py-5">
                    <div class="spinner-border text-primary" role="status"></div>
                    <p class="mt-3 mb-0">Loading wizard…</p>
                </div>
                <form v-else id="floatplanWizardForm" :class="{ 'is-review': step === 6 }" novalidate @submit.prevent>
                    <div class="wiz-progress" role="list" aria-label="Step progress" :style="{ '--wiz-steps': totalSteps }">
                        <div v-for="(label, index) in ['Basics', 'Trip Departure', 'People &amp; Safety', 'Passengers, Crew &amp; Contacts', 'Trip Itinerary', 'Review']" :key="label" role="listitem" class="wiz-step-item">
                            <button type="button" class="wiz-step"
                                    :class="{ 'is-current': step === index + 1, 'is-complete': isStepComplete(index + 1) }"
                                    :aria-label="'Step ' + (index + 1) + ': ' + label + (isStepComplete(index + 1) ? ', completed' : '')"
                                    :aria-current="step === index + 1 ? 'step' : null"
                                    :aria-disabled="!canNavigateToStep(index + 1)" :tabindex="canNavigateToStep(index + 1) ? 0 : -1"
                                    @click="goToCompletedStep(index + 1, $event)">
                                <span class="wiz-step-number"><template v-if="isStepComplete(index + 1)"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="m5 12 4 4L19 6"/></svg></template><template v-else>{{ index + 1 }}</template></span>
                                <span class="wiz-step-label wiz-label-sizer" :data-size-label="label"><span>{{ label }}</span></span>
                                <span class="wiz-step-track" aria-hidden="true"></span>
                            </button>
                        </div>
                    </div>
                    <div v-if="!statusMessage || statusMessage.saveNotice" class="wiz-body-inner wiz-save-slot" :class="{ 'is-compact': step <= 3 }" role="status" aria-atomic="true">
                        <div class="alert wizard-alert alert-success wiz-save-notice" :data-saved-text="savedStatusText"
                             :class="{ 'is-empty': !statusMessage, 'is-fading': statusMessage && statusMessage.fading }">
                            <span>{{ statusMessage ? statusMessage.message : '' }}</span>
                        </div>
                    </div>
                    <transition name="wiz-fade" :css="!!stepMotion" @before-leave="$event.inert = true" @after-enter="stepMotion = 0">
                    <div class="wiz-body" :class="{ 'has-form-frame': step < totalSteps }" :key="step" :inert="!!stepMotion">
                        <div class="wiz-body-inner" :class="{ 'is-standard': step < totalSteps - 1, 'is-itinerary': step === totalSteps - 1 }">
                            <div v-if="statusMessage && !statusMessage.saveNotice" class="alert wizard-alert" :class="statusMessage.ok ? 'alert-success' : 'alert-danger'">
                                {{ statusMessage.message }}
                            </div>
                            <!-- Step 1 -->
                            <section v-if="step === 1" class="wiz-compact">
                                <div class="wiz-intro"><h2 class="wiz-title"><span class="visually-hidden">Step 1 – </span>Basics</h2></div>
                                <button type="button" class="wiz-btn is-primary visually-hidden-focusable" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">Continue to step {{ step + 1 }}</button>

                                <fieldset v-if="memberNameRequired" class="mb-4" aria-describedby="wizardMemberNameHelp">
                                    <legend class="h6">Your name / Sender name</legend>
                                    <p id="wizardMemberNameHelp" class="small text-muted">Enter your first or last name so your contacts know who sent this float plan. It will be saved to your profile.</p>
                                    <div class="row">
                                        <div class="col-sm-6 mb-2">
                                            <label class="form-label wiz-label" for="wizardMemberFirstName">First name</label>
                                            <input id="wizardMemberFirstName" ref="memberFirstName" class="wiz-control form-control" type="text" v-model="memberFirstName" maxlength="45" autocomplete="given-name" :disabled="isSaving" :aria-invalid="memberNameError ? 'true' : 'false'" @input="memberNameError = ''">
                                        </div>
                                        <div class="col-sm-6 mb-2">
                                            <label class="form-label wiz-label" for="wizardMemberLastName">Last name</label>
                                            <input id="wizardMemberLastName" class="wiz-control form-control" type="text" v-model="memberLastName" maxlength="45" autocomplete="family-name" :disabled="isSaving" :aria-invalid="memberNameError ? 'true' : 'false'" @input="memberNameError = ''">
                                        </div>
                                    </div>
                                    <p v-if="memberNameError" class="text-danger small" role="alert">{{ memberNameError }}</p>
                                </fieldset>
                                <p v-else class="small mb-3"><strong>Sender:</strong> {{ memberDisplayName }}</p>

                                <div class="mb-3">
                                    <label class="form-label wiz-label">Float Plan Name *</label>
                                    <input
                                        type="text"
                                        name="NAME"
                                        class="wiz-control form-control"
                                        v-model="fp.FLOATPLAN.NAME"
                                        :class="{ 'is-invalid': hasError('NAME') }"
                                        :aria-invalid="hasError('NAME') ? 'true' : 'false'"
                                        @input="clearFieldError('NAME')"
                                        required
                                        />
                                        <div class="invalid-feedback" v-if="hasError('NAME')">{{ getError('NAME') }}</div>

                                                        </div>

                                <div class="mb-3">
                                    <label class="form-label wiz-label">Vessel *</label>
                                   <select
                                        name="VESSELID"
                                        class="wiz-control form-select"
                                        v-model.number="fp.FLOATPLAN.VESSELID"
                                        :class="{ 'is-invalid': hasError('VESSELID') }"
                                        :aria-invalid="hasError('VESSELID') ? 'true' : 'false'"
                                        @change="clearFieldError('VESSELID')"
                                        >
                                        <option :value="0">Select vessel</option>
                                        <option v-for="v in vessels" :key="v.VESSELID" :value="v.VESSELID">
                                            {{ v.VESSELNAME }} &mdash; {{ v.HOMEPORT || 'Unknown port' }}
                                        </option>
                                    </select>
                                    <div class="invalid-feedback" v-if="hasError('VESSELID')">{{ getError('VESSELID') }}</div>
                                </div>

                                <div class="mb-3">
                                    <label class="form-label wiz-label">Operator *</label>
                                    <select
                                        name="OPERATORID"
                                        class="wiz-control form-select"
                                        v-model.number="fp.FLOATPLAN.OPERATORID"
                                        :class="{ 'is-invalid': hasError('OPERATORID') }"
                                        :aria-invalid="hasError('OPERATORID') ? 'true' : 'false'"
                                        @change="clearFieldError('OPERATORID')"
                                        >
                                        <option :value="0">Select operator</option>
                                        <option v-for="o in operators" :key="o.OPERATORID" :value="o.OPERATORID">
                                            {{ o.OPERATORNAME }}
                                        </option>
                                    </select>
                                    <div class="invalid-feedback" v-if="hasError('OPERATORID')">{{ getError('OPERATORID') }}</div>
                                </div>

                                <div class="form-check mb-3">
                                    <input class="form-check-input" type="checkbox" id="operatorPfd" v-model="fp.FLOATPLAN.OPERATOR_HAS_PFD">
                                    <label class="form-check-label" for="operatorPfd">Operator has PFD</label>
                                </div>
                            </section>

                            <!-- Step 2 -->
                            <section v-if="step === 2" class="wiz-compact">
                                <div class="wiz-intro">
                                    <h2 class="wiz-title"><span class="visually-hidden">Step 2 – Trip Departure. </span>When are you leaving?</h2>
                                    <p class="wiz-subtitle">Set the starting date and time for your trip.</p>
                                </div>
                                <button type="button" class="wiz-btn is-primary visually-hidden-focusable" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">Continue to step {{ step + 1 }}</button>

                                <div class="wiz-form-grid">
                                    <div>
                                        <label class="form-label wiz-label" for="departingFrom">Departing From *</label>
                                        <input
                                            type="text"
                                            id="departingFrom"
                                            name="DEPARTING_FROM"
                                            class="wiz-control form-control"
                                            v-model="fp.FLOATPLAN.DEPARTING_FROM"
                                            :class="{ 'is-invalid': hasError('DEPARTING_FROM') }"
                                            :aria-invalid="hasError('DEPARTING_FROM') ? 'true' : 'false'"
                                            @input="clearFieldError('DEPARTING_FROM')"
                                            required
                                        />
                                        <div class="invalid-feedback" v-if="hasError('DEPARTING_FROM')">{{ getError('DEPARTING_FROM') }}</div>
                                    </div>

                                    <div>
                                        <label class="form-label wiz-label" for="wizardDepartureTime">Departure Date & Time *</label>
                                        <div class="wiz-field-icon">
                                            <input
                                                type="datetime-local"
                                                id="wizardDepartureTime"
                                                name="DEPARTURE_TIME"
                                                class="wiz-control form-control"
                                                v-model="fp.FLOATPLAN.DEPARTURE_TIME"
                                                :class="{ 'is-invalid': hasError('DEPARTURE_TIME') }"
                                                :aria-invalid="hasError('DEPARTURE_TIME') ? 'true' : 'false'"
                                                :disabled="isScheduledDepartureReadOnly"
                                                @input="handleDepartureTimingChanged('DEPARTURE_TIME')"
                                                />
                                            <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="5" width="18" height="16" rx="2"/><path d="M16 3v4M8 3v4M3 10h18"/></svg>
                                        </div>
                                        <div class="invalid-feedback d-block" v-if="hasError('DEPARTURE_TIME')">{{ getError('DEPARTURE_TIME') }}</div>
                                    </div>

                                    <div class="wiz-span-all">
                                        <label class="form-label wiz-label" for="departureTimezone">Departure Time Zone *</label>
                                        <div class="wiz-field-icon">
                                            <select
                                                id="departureTimezone"
                                                name="DEPARTURE_TIMEZONE"
                                                class="wiz-control form-select"
                                                v-model="fp.FLOATPLAN.DEPARTURE_TIMEZONE"
                                                :class="{ 'is-invalid': hasError('DEPARTURE_TIMEZONE') }"
                                                :aria-invalid="hasError('DEPARTURE_TIMEZONE') ? 'true' : 'false'"
                                                :disabled="isScheduledDepartureReadOnly"
                                                @change="handleDepartureTimingChanged('DEPARTURE_TIMEZONE')"
                                                required
                                            >
                                                <option value="">Select time zone</option>
                                                <option v-for="tz in timezones" :key="'dep-'+tz" :value="tz">{{ tz }}</option>
                                            </select>
                                            <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="m6 9 6 6 6-6"/></svg>
                                        </div>
                                        <div class="invalid-feedback d-block" v-if="hasError('DEPARTURE_TIMEZONE')">{{ getError('DEPARTURE_TIMEZONE') }}</div>
                                        <div class="form-text" v-if="isScheduledDepartureReadOnly">Scheduled departure cannot be changed after the trip has started.</div>
                                    </div>

                                    <div class="wiz-span-all">
                                        <label class="form-label wiz-label" for="returningTo">Returning To *</label>
                                         <input
                                            type="text"
                                            id="returningTo"
                                            name="RETURNING_TO"
                                            class="wiz-control form-control"
                                            v-model="fp.FLOATPLAN.RETURNING_TO"
                                            :class="{ 'is-invalid': hasError('RETURNING_TO') }"
                                            :aria-invalid="hasError('RETURNING_TO') ? 'true' : 'false'"
                                            @input="clearFieldError('RETURNING_TO')"
                                            required
                                        />
                                        <div class="invalid-feedback" v-if="hasError('RETURNING_TO')">{{ getError('RETURNING_TO') }}</div>

                                    </div>

                                    <div class="mb-3" hidden>
                                        <label class="form-label wiz-label" for="returnTimezone">Return Time Zone *</label>
                                        <select
                                            id="returnTimezone"
                                            name="RETURN_TIMEZONE"
                                            class="wiz-control form-select"
                                            v-model="fp.FLOATPLAN.RETURN_TIMEZONE"
                                            :class="{ 'is-invalid': hasError('RETURN_TIMEZONE') }"
                                            :aria-invalid="hasError('RETURN_TIMEZONE') ? 'true' : 'false'"
                                            @change="handleReturnTimezoneInput()"
                                            required
                                        >
                                            <option value="">Select time zone</option>
                                            <option v-for="tz in timezones" :key="'ret-'+tz" :value="tz">{{ tz }}</option>
                                        </select>
                                        <div class="invalid-feedback" v-if="hasError('RETURN_TIMEZONE')">{{ getError('RETURN_TIMEZONE') }}</div>
                                    </div>
                                    <div class="wiz-span-all wiz-info"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 7.5h.01"/></svg><span>Your expected return date and time will be finalized when you complete your trip itinerary in Step 5.</span></div>
                                </div>
                            </section>

                            <!-- Step 3 -->
                            <section v-if="step === 3" class="wiz-compact">
                                <div class="wiz-intro"><h2 class="wiz-title"><span class="visually-hidden">Step 3 – </span>People &amp; Safety</h2></div>
                                <button type="button" class="wiz-btn is-primary visually-hidden-focusable" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">Continue to step {{ step + 1 }}</button>

                                <div class="mb-3">
                                    <label class="form-label wiz-label">Email (while underway)</label>
                                    <input type="email" class="wiz-control form-control" v-model="fp.FLOATPLAN.EMAIL">
                                </div>

                                <div class="mb-3">
                                    <label class="form-label wiz-label">Rescue Authority *</label>
                                    <select
                                        name="RESCUE_AUTHORITY_SELECTION"
                                        class="wiz-control form-select"
                                        v-model.number="selectedRescueCenterId"
                                        :class="{ 'is-invalid': hasError('RESCUE_AUTHORITY_SELECTION') }"
                                        :aria-invalid="hasError('RESCUE_AUTHORITY_SELECTION') ? 'true' : 'false'"
                                        @change="handleRescueCenterSelection($event)"
                                        required
                                    >
                                        <option :value="0">Select a rescue authority</option>
                                        <option :value="NA_RESCUE_CENTER_ID">N/A - Call 911</option>
                                        <option v-for="center in rescueCenters" :key="'resc-'+center.recId" :value="center.recId">
                                            {{ formatRescueCenterLabel(center) }}
                                        </option>
                                    </select>
                                    <div class="invalid-feedback" v-if="hasError('RESCUE_AUTHORITY_SELECTION')">
                                        {{ getError('RESCUE_AUTHORITY_SELECTION') }}
                                    </div>
                                    <div class="form-text">
                                        Selecting a rescue center populates the authority name and phone automatically.
                                    </div>
                                </div>

                                <div class="row mb-3">
                                    <div class="col-sm-6">
                                        <label class="form-label wiz-label">Food (days/person)</label>
                                        <input type="text" class="wiz-control form-control" v-model="fp.FLOATPLAN.FOOD_DAYS_PER_PERSON">
                                    </div>
                                    <div class="col-sm-6">
                                        <label class="form-label wiz-label">Water (days/person)</label>
                                        <input type="text" class="wiz-control form-control" v-model="fp.FLOATPLAN.WATER_DAYS_PER_PERSON">
                                    </div>
                                </div>

                                <div class="mb-3">
                                    <label class="form-label wiz-label">Notes</label>
                                    <textarea rows="2" class="wiz-control form-control" v-model="fp.FLOATPLAN.NOTES"></textarea>
                                </div>

                            </section>

                            <!-- Step 4 -->
                            <section v-if="step === 4" class="wiz-wide">
                                <div class="wiz-intro">
                                    <h2 class="wiz-title"><span class="visually-hidden">Step 4 – </span>Passengers, Crew &amp; Contacts</h2>
                                    <p class="wiz-subtitle">Trip Manifest: choose who is aboard and who receives notifications.</p>
                                </div>
                                <button type="button" class="wiz-btn is-primary visually-hidden-focusable" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">Continue to step {{ step + 1 }}</button>
                                <div class="fpw-manifest">
                                    <div class="fpw-manifest__summary">
                                        <div class="fpw-manifest__summaryhead">
                                            <h3 class="h6 mb-0">On This Trip</h3>
                                            <button
                                                type="button"
                                                class="wiz-btn btn btn-outline-secondary btn-sm d-md-none"
                                                @click="manifestSummaryOpen = !manifestSummaryOpen"
                                                :aria-expanded="manifestSummaryOpen ? 'true' : 'false'">
                                                {{ manifestSummaryOpen ? 'Hide' : 'Show' }}
                                            </button>
                                        </div>
                                        <div class="fpw-manifest__summarybody" :class="{ 'is-collapsed-mobile': !manifestSummaryOpen }">
                                            <div class="fpw-manifest__group">
                                                <div class="fpw-manifest__grouphead">
                                                    <span>Selected Passengers</span>
                                                    <span>{{ fp.PASSENGERS.length }}</span>
                                                </div>
                                                <ul v-if="selectedPassengerDetails.length" class="fpw-manifest__selectedlist">
                                                    <li v-for="item in selectedPassengerDetails" :key="'sel-passenger-'+item.id">{{ item.label }}</li>
                                                </ul>
                                                <p v-else class="small text-muted mb-0 mt-2">No passengers selected.</p>
                                            </div>

                                            <div class="fpw-manifest__group">
                                                <div class="fpw-manifest__grouphead">
                                                    <span>Selected Contacts</span>
                                                    <span>{{ fp.CONTACTS.length }}</span>
                                                </div>
                                                <ul v-if="selectedContactDetails.length" class="fpw-manifest__selectedlist">
                                                    <li v-for="item in selectedContactDetails" :key="'sel-contact-'+item.id">{{ item.label }}</li>
                                                </ul>
                                                <p v-else class="small text-muted mb-0 mt-2">No contacts selected.</p>
                                            </div>
                                        </div>
                                    </div>

                                    <div class="fpw-manifest__available">
                                        <h3 class="h6 mb-2">Available Items</h3>
                                        <div class="fpw-manifest__tabs" role="tablist" aria-label="Trip manifest tabs">
                                            <button
                                                type="button"
                                                class="fpw-manifest__tabbtn"
                                                :class="{ 'is-active': manifestActiveTab === 'passengers' }"
                                                role="tab"
                                                :aria-selected="manifestActiveTab === 'passengers' ? 'true' : 'false'"
                                                @click="manifestActiveTab = 'passengers'">
                                                Passengers
                                            </button>
                                            <button
                                                type="button"
                                                class="fpw-manifest__tabbtn"
                                                :class="{ 'is-active': manifestActiveTab === 'contacts' }"
                                                role="tab"
                                                :aria-selected="manifestActiveTab === 'contacts' ? 'true' : 'false'"
                                                @click="manifestActiveTab = 'contacts'">
                                                Contacts
                                            </button>
                                        </div>
                                        <div class="invalid-feedback d-block mb-2" v-if="hasError('CONTACTS')">
                                            {{ getError('CONTACTS') }}
                                        </div>

                                        <div v-if="manifestActiveTab === 'passengers'" class="fpw-manifest__tabpane" role="tabpanel" aria-label="Passengers list">
                                            <input
                                                type="search"
                                                class="wiz-control form-control form-control-sm mb-2"
                                                v-model.trim="passengerSearchQuery"
                                                placeholder="Search passengers..."
                                                aria-label="Search passengers">
                                            <div class="fpw-manifest__list" role="listbox" aria-label="Available passengers">
                                                <div
                                                    v-for="p in filteredPassengers"
                                                    :key="'p-'+p.PASSENGERID"
                                                    class="fpw-manifest__row"
                                                    :class="{ 'is-selected': isPassengerSelected(p.PASSENGERID) }"
                                                    role="button"
                                                    tabindex="0"
                                                    :aria-pressed="isPassengerSelected(p.PASSENGERID) ? 'true' : 'false'"
                                                    @click="togglePassenger(p)"
                                                    @keydown.enter.prevent="togglePassenger(p)"
                                                    @keydown.space.prevent="togglePassenger(p)">
                                                    <span class="fpw-manifest__label">{{ p.PASSENGERNAME || ('Passenger #' + p.PASSENGERID) }}</span>
                                                    <span class="fpw-manifest__check" aria-hidden="true">{{ isPassengerSelected(p.PASSENGERID) ? '✓' : '' }}</span>
                                                </div>
                                                <p v-if="!filteredPassengers.length" class="small text-muted mb-0 p-2">No passengers match your search.</p>
                                            </div>
                                        </div>

                                        <div v-else class="fpw-manifest__tabpane" role="tabpanel" aria-label="Contacts list">
                                            <input
                                                type="search"
                                                class="wiz-control form-control form-control-sm mb-2"
                                                v-model.trim="contactSearchQuery"
                                                placeholder="Search contacts..."
                                                aria-label="Search contacts">
                                            <div class="fpw-manifest__list" role="listbox" aria-label="Available contacts">
                                                <div
                                                    v-for="c in filteredContacts"
                                                    :key="'c-'+c.CONTACTID"
                                                    class="fpw-manifest__row"
                                                    :class="{ 'is-selected': isContactSelected(c.CONTACTID) }"
                                                    role="button"
                                                    tabindex="0"
                                                    :aria-pressed="isContactSelected(c.CONTACTID) ? 'true' : 'false'"
                                                    @click="toggleContact(c)"
                                                    @keydown.enter.prevent="toggleContact(c)"
                                                    @keydown.space.prevent="toggleContact(c)">
                                                    <span class="fpw-manifest__label">{{ c.CONTACTNAME || ('Contact #' + c.CONTACTID) }}</span>
                                                    <span class="fpw-manifest__check" aria-hidden="true">{{ isContactSelected(c.CONTACTID) ? '✓' : '' }}</span>
                                                </div>
                                                <p v-if="!filteredContacts.length" class="small text-muted mb-0 p-2">No contacts match your search.</p>
                                            </div>
                                        </div>
                                    </div>
                                </div>
                            </section>

                            <!-- Step 5 -->
                            <section v-if="step === 5" class="wiz-wide">
                                <div class="wiz-wide-head">
                                    <div>
                                        <h2 class="wiz-title"><span class="visually-hidden">Step 5 – </span>Trip Itinerary</h2>
                                        <p class="wiz-subtitle">Review the route waypoints and planned stays.</p>
                                    </div>
                                    <span v-if="showRouteItinerary" class="wiz-leg-count">In Route ({{ itineraryLegs.length }})</span>
                                </div>
                                <button type="button" class="wiz-btn is-primary visually-hidden-focusable" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep">Continue to step {{ step + 1 }}</button>

                                <cfinclude template="../includes/floatplan_itinerary.cfm">
                                <template v-if="!showRouteItinerary">
                                    <p class="small text-muted mb-3">Review the route waypoints attached to this activated route.</p>
                                    <div class="fpw-manifest fpw-manifest--waypoints">
                                        <div class="fpw-manifest__summary">
                                            <div class="fpw-manifest__summaryhead">
                                                <h3 class="h6 mb-0">In Route ({{ fp.WAYPOINTS.length }})</h3>
                                                <button
                                                    type="button"
                                                    class="wiz-btn btn btn-outline-secondary btn-sm d-md-none"
                                                    @click="mobileWaypointsSummaryOpen = !mobileWaypointsSummaryOpen"
                                                    :aria-expanded="mobileWaypointsSummaryOpen ? 'true' : 'false'">
                                                    {{ mobileWaypointsSummaryOpen ? 'Hide' : 'Show' }}
                                                </button>
                                            </div>
                                            <div class="fpw-manifest__summarybody" :class="{ 'is-collapsed-mobile': !mobileWaypointsSummaryOpen }">
                                                <ul v-if="selectedWaypointDetails.length" class="fpw-manifest__selectedlist">
                                                    <li v-for="item in selectedWaypointDetails" :key="'sel-waypoint-'+item.id">
                                                        <span class="me-2">{{ item.position }}</span>{{ item.label }}
                                                    </li>
                                                </ul>
                                                <p v-else class="small text-muted mb-0 mt-2">No waypoints selected.</p>
                                            </div>
                                        </div>
                                    </div>
                                </template>
                            </section>

                            <div v-if="step === 2" hidden>
                                <label class="form-label wiz-label" for="wizardExpectedReturn">Expected Return Date &amp; Time * <span v-if="fp.FLOATPLAN.RETURN_TIMEZONE">({{ fp.FLOATPLAN.RETURN_TIMEZONE }})</span></label>
                                <input
                                    type="datetime-local"
                                    id="wizardExpectedReturn"
                                    name="RETURN_TIME"
                                    class="wiz-control form-control"
                                    v-model="fp.FLOATPLAN.RETURN_TIME"
                                    :class="{ 'is-invalid': hasError('RETURN_TIME') }"
                                    :aria-invalid="hasError('RETURN_TIME') ? 'true' : 'false'"
                                    @input="handleReturnTimeInput()"
                                />
                                <div class="invalid-feedback" v-if="hasError('RETURN_TIME')">{{ getError('RETURN_TIME') }}</div>
                            </div>

                            <!-- Step 6 -->
                            <section v-if="step === 6" class="wiz-review" :class="{ 'has-confirmation': basicReviewConfirmationOpen }">
                                <header class="review-heading">
                                    <h2 class="wiz-title"><span class="visually-hidden">Step 6 – </span>Review</h2>
                                    <span v-if="memberDisplayName" class="review-sender"><strong>Sender:</strong> {{ memberDisplayName }}</span>
                                    <p>Review your completed float plan below. Save it, or save and send it to a contact.</p>
                                </header>
                                <div class="review-preview">
                                    <div v-if="pdfPreviewError" class="alert alert-warning small" role="alert">
                                        {{ pdfPreviewError }}
                                    </div>
                                    <div v-else-if="pdfPreviewLoading" class="text-center py-4">
                                        <div class="spinner-border text-primary" role="status"></div>
                                        <p class="mt-2 mb-0 small">Generating PDF preview…</p>
                                    </div>
                                    <review-pdf-viewer v-else-if="pdfPreviewBlob" :key="pdfPreviewRequestId" :blob="pdfPreviewBlob"></review-pdf-viewer>
                                    <div v-else class="alert alert-secondary small mb-0">
                                        Save this float plan to generate a PDF preview.
                                    </div>
                                </div>

                                <div class="review-actions">
                                    <button type="button" class="wiz-btn is-primary btn-primary review-save" @click="submitPlan" :disabled="isSaving">
                                        <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v12m-5-5 5 5 5-5M3 16v3a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-3"/></svg>
                                        {{ isSaving ? 'Saving…' : 'Save Float Plan' }}
                                    </button>
                                    <div class="review-premium">
                                        <div class="review-premium-copy">
                                            <h3><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"><path d="m2 9 4-6h12l4 6-10 12zM2 9h20"/></svg>Premium Save &amp; Send</h3>
                                            <p>Includes the Premium float-plan PDF, email delivery, Active Cruise, premium monitoring, and private Trip/Follow access for this exact float plan.</p>
                                            <p class="review-eligibility">{{ premiumSendAvailabilityMessage }}</p>
                                        </div>
                                        <button v-if="canSendPremiumFloatPlan" type="button" class="wiz-btn is-primary btn-primary fpw-premium-send-action" @click="submitPlanAndSend" :disabled="isSaving || checkoutBusy">
                                            {{ isSaving ? 'Sending...' : (hasCommittedPremiumSend ? 'Show Original Premium Send Result' : 'Premium Save &amp; Send') }}
                                        </button>
                                        <div v-else class="review-checkout">
                                            <button type="button" class="wiz-btn is-primary btn-primary fpw-checkout-action" @click="startPremiumCheckout('one_trip')" :disabled="isSaving || checkoutBusy || !oneTripCheckoutAvailable">{{ oneTripCheckoutAvailable ? 'Buy One Trip' : 'Buy One Trip Unavailable' }}</button>
                                            <button type="button" class="wiz-btn btn-secondary fpw-checkout-action" @click="startPremiumCheckout('monthly')" :disabled="isSaving || checkoutBusy">Monthly Membership</button>
                                            <button type="button" class="wiz-btn btn-secondary fpw-checkout-action" @click="startPremiumCheckout('yearly')" :disabled="isSaving || checkoutBusy">Annual Membership</button>
                                        </div>
                                    </div>
                                    <button ref="basicReviewOpenButton" type="button" class="wiz-btn btn-secondary review-basic" aria-describedby="reviewBasicDescription"
                                            :aria-label="basicReviewLoading ? 'Saving latest changes…' : 'Basic Save &amp; Send'"
                                            :disabled="isSaving || checkoutBusy || basicReviewLoading || basicReviewSending" @click="openBasicReviewSend">
                                        <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"><rect x="2" y="4" width="20" height="16" rx="2"/><path d="m3 6 9 7 9-7"/></svg>
                                        <span><strong>{{ basicReviewLoading ? 'Saving latest changes…' : 'Basic Save &amp; Send' }}</strong>
                                            <span id="reviewBasicDescription">Send the completed Basic float-plan PDF to one selected notification contact. Your saved Draft will remain available.</span>
                                        </span>
                                    </button>
                                </div>

                                <section
                                    v-if="basicReviewConfirmationOpen"
                                    ref="basicReviewPanel"
                                    class="alert alert-secondary mt-3 mb-0 fpw-basic-send-confirmation"
                                    tabindex="-1"
                                    aria-labelledby="basicReviewSendTitle">
                                    <h3 id="basicReviewSendTitle" class="h6 mb-3">Send Basic Float Plan?</h3>
                                    <p class="small mb-2">Your Basic float plan will be emailed to:</p>

                                    <div v-if="basicReviewContacts.length === 1" class="border rounded p-3 mb-3 fpw-basic-send-recipient">
                                        <strong class="d-block">{{ basicReviewContacts[0].NAME || ('Contact #' + basicReviewContacts[0].CONTACTID) }}</strong>
                                        <span class="d-block">{{ basicReviewContacts[0].EMAIL }}</span>
                                    </div>
                                    <div v-else class="mb-3">
                                        <label for="basicReviewRecipient" class="form-label wiz-label">Choose one saved contact</label>
                                        <select id="basicReviewRecipient" class="wiz-control form-select" v-model.number="basicReviewSelectedContactId">
                                            <option :value="0">Select recipient</option>
                                            <option
                                                v-for="contact in basicReviewContacts"
                                                :key="'basic-review-contact-' + contact.CONTACTID"
                                                :value="contact.CONTACTID"
                                                :disabled="!contact.VALID_EMAIL">
                                                {{ contact.NAME || ('Contact #' + contact.CONTACTID) }} — {{ contact.EMAIL || 'Email required' }}
                                            </option>
                                        </select>
                                    </div>

                                    <p class="small mb-2">Basic Send includes the completed float-plan PDF and email delivery.</p>
                                    <div class="small mb-3">
                                        <p class="mb-1">It does not include:</p>
                                        <ul class="mb-0 ps-3">
                                            <li>Active Cruise trip management</li>
                                            <li>Float Plan Monitoring</li>
                                            <li>Private Trip/Follow access</li>
                                            <li>Live check-ins, updates, photos, or comments</li>
                                        </ul>
                                    </div>

                                    <div class="d-grid gap-2">
                                        <button type="button" class="wiz-btn is-primary btn-primary fpw-basic-send-action" :disabled="basicReviewSending" @click="upgradeFromBasicReviewSend">
                                            Upgrade to Premium Send
                                        </button>
                                        <button type="button" class="wiz-btn btn-secondary fpw-basic-send-action" :disabled="!canContinueBasicReviewSend" @click="continueBasicReviewSend">
                                            {{ basicReviewSending ? 'Sending…' : 'Continue with Basic Send' }}
                                        </button>
                                        <button type="button" class="wiz-btn btn-secondary fpw-basic-send-action" :disabled="basicReviewSending" @click="closeBasicReviewSend">
                                            Cancel
                                        </button>
                                    </div>
                                </section>
                            </section>
                        </div>
                    </div>
                    </transition>
                    <footer class="wiz-footer wizard-nav" :class="{ 'has-three-actions': fp.FLOATPLAN.FLOATPLANID && step < totalSteps }">
                        <button type="button" class="wiz-btn wiz-footer-start" :disabled="step === 1 || isSaving" @click="clearStatus(); prevStep($event)"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M19 12H5m7 7-7-7 7-7"/></svg>Back</button>
                        <button type="button" class="wiz-btn is-secondary wiz-footer-middle" v-if="fp.FLOATPLAN.FLOATPLANID && step < totalSteps" :disabled="isSaving" @click="submitPlan">{{ isSaving ? 'Saving…' : 'Save Float Plan' }}</button>
                        <span v-else class="wiz-footer-count">Step {{ step }} of {{ totalSteps }}</span>
                        <button type="button" class="wiz-btn is-primary wiz-footer-end" v-if="step < totalSteps" :disabled="isSaving" @click="nextStep"><span class="wiz-label-sizer" data-size-label="Review Float Plan"><span>{{ nextButtonLabel }}</span></span><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14m-7-7 7 7-7 7"/></svg></button>
                    </footer>
                </form>
            </div>
        </div>
    </div>
</div>

<div class="modal fade" id="basicFloatPlanModal" tabindex="-1" aria-labelledby="basicFloatPlanLabel" aria-hidden="true" data-bs-backdrop="static" data-bs-keyboard="false">
    <div class="modal-dialog modal-xl modal-dialog-scrollable">
        <div class="modal-content dashboard-card">
            <div class="modal-header card-header">
                <h5 class="modal-title card-title" id="basicFloatPlanLabel">Basic Float Plan</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
            </div>
            <div class="modal-body card-body">
                <div id="basicFloatPlanMessage" class="alert d-none" role="status"></div>
                <div id="basicFloatPlanSentState" class="fpw-basic-sent-state d-none" aria-live="polite">
                    <h3>Basic Float Plan Sent</h3>
                    <p>Your one-day float plan has been sent. Basic monitoring is active.</p>
                    <p class="fpw-basic-upgrade-note">Use Premium Save &amp; Send for a Premium PDF, email delivery, Active Cruise, premium monitoring, and private Trip/Follow access for that exact float plan.</p>
                </div>

                <form id="basicFloatPlanForm" class="fpw-basic-floatplan-form" novalidate>
                    <input type="hidden" id="basicFloatPlanId" value="0">

                    <section id="basicMemberNameSection" class="fpw-basic-form-section d-none" aria-labelledby="basicMemberNameTitle">
                        <div class="fpw-basic-form-heading">
                            <h3 id="basicMemberNameTitle">Your name / Sender name</h3>
                            <p id="basicMemberNameHelp">Enter your first or last name so your contacts know who sent this float plan. It will be saved to your profile.</p>
                        </div>
                        <div class="row">
                            <div class="col-sm-6 mb-3">
                                <label class="form-label" for="basicMemberFirstName">First name</label>
                                <input id="basicMemberFirstName" class="form-control" type="text" maxlength="45" autocomplete="given-name" aria-describedby="basicMemberNameHelp">
                            </div>
                            <div class="col-sm-6 mb-3">
                                <label class="form-label" for="basicMemberLastName">Last name</label>
                                <input id="basicMemberLastName" class="form-control" type="text" maxlength="45" autocomplete="family-name" aria-describedby="basicMemberNameHelp">
                            </div>
                        </div>
                        <p id="basicMemberNameError" class="text-danger small d-none" role="alert"></p>
                    </section>
                    <p id="basicMemberSenderName" class="small d-none"></p>

                    <section class="fpw-basic-form-section" aria-labelledby="basicFloatPlanBasicsTitle">
                        <div class="fpw-basic-form-heading">
                            <h3 id="basicFloatPlanBasicsTitle">Trip basics</h3>
                            <p>Create a route-less, one-day Basic float plan. This does not create a saved route.</p>
                        </div>
                        <div class="row">
                            <div class="col-lg-6 mb-3">
                                <label class="form-label" for="basicPlanName">Float plan name *</label>
                                <input type="text" class="form-control" id="basicPlanName" required>
                                <div class="invalid-feedback">Float plan name is required.</div>
                            </div>
                            <div class="col-lg-3 mb-3">
                                <label class="form-label" for="basicPlanVesselName">Vessel name *</label>
                                <input type="text" class="form-control" id="basicPlanVesselName" maxlength="255" required>
                                <div class="invalid-feedback">Enter the vessel name.</div>
                            </div>
                            <div class="col-lg-3 mb-3">
                                <label class="form-label" for="basicPlanOperatorName">Operator name *</label>
                                <input type="text" class="form-control" id="basicPlanOperatorName" maxlength="255" required>
                                <div class="invalid-feedback">Enter the operator name.</div>
                            </div>
                        </div>

                        <div class="row">
                            <div class="col-lg-3 mb-3">
                                <label class="form-label" for="basicPlanCaptainName">Captain name *</label>
                                <input type="text" class="form-control" id="basicPlanCaptainName" maxlength="255" required>
                                <div class="invalid-feedback">Enter the captain name.</div>
                            </div>
                            <div class="col-lg-3 mb-3">
                                <label class="form-label" for="basicPlanEmail">Captain email *</label>
                                <input type="email" class="form-control" id="basicPlanEmail" autocomplete="email" required>
                                <div class="invalid-feedback">Enter an email address.</div>
                            </div>
                            <div class="col-lg-3 mb-3">
                                <label class="form-label" for="basicAuthorityId">Official Emergency Authority *</label>
                                <select class="form-select" id="basicAuthorityId" required>
                                    <option value="">Loading authorities...</option>
                                </select>
                                <div class="invalid-feedback">Select an official emergency authority.</div>
                            </div>
                            <div class="col-lg-3 mb-3">
                                <label class="form-label" for="basicRescuePhone">Authority phone</label>
                                <input type="tel" class="form-control" id="basicRescuePhone" inputmode="tel" readonly aria-readonly="true">
                                <div class="form-text">Phone is set from the selected authority.</div>
                            </div>
                        </div>
                    </section>

                    <section class="fpw-basic-form-section" aria-labelledby="basicFloatPlanTimingTitle">
                        <div class="fpw-basic-form-heading">
                            <h3 id="basicFloatPlanTimingTitle">Same-day timing</h3>
                            <p>Basic float plans are limited to trips up to 24 hours.</p>
                        </div>
                        <div class="row">
                            <div class="col-lg-6 mb-3">
                                <label class="form-label" for="basicDepartingFrom">Home port / launch location *</label>
                                <input type="text" class="form-control" id="basicDepartingFrom" required>
                                <div class="invalid-feedback">Enter the launch location.</div>
                            </div>
                            <div class="col-lg-6 mb-3">
                                <label class="form-label" for="basicDestination">Destination / turnaround point *</label>
                                <input type="text" class="form-control" id="basicDestination" required>
                                <div class="invalid-feedback">Enter the destination / turnaround point.</div>
                                <div class="form-text">Return to launch is implied.</div>
                            </div>
                        </div>
                        <div class="row">
                            <div class="col-lg-3 mb-3">
                                <label class="form-label" for="basicDepartureTime">Departure time *</label>
                                <input type="datetime-local" class="form-control" id="basicDepartureTime" required>
                                <div class="invalid-feedback">Enter a departure time.</div>
                            </div>
                            <div class="col-lg-3 mb-3">
                                <label class="form-label" for="basicDepartureTimezone">Departure timezone *</label>
                                <select class="form-select" id="basicDepartureTimezone" required></select>
                                <div class="invalid-feedback">Select a departure timezone.</div>
                            </div>
                            <div class="col-lg-3 mb-3">
                                <label class="form-label" for="basicReturnTime">Return time *</label>
                                <input type="datetime-local" class="form-control" id="basicReturnTime" required>
                                <div class="invalid-feedback">Return must be after departure and within 24 hours.</div>
                            </div>
                            <div class="col-lg-3 mb-3">
                                <label class="form-label" for="basicReturnTimezone">Return timezone *</label>
                                <select class="form-select" id="basicReturnTimezone" required></select>
                                <div class="invalid-feedback">Select a return timezone.</div>
                            </div>
                        </div>
                    </section>

                    <section class="fpw-basic-form-section" aria-labelledby="basicFloatPlanStopsTitle">
                        <div class="fpw-basic-form-heading">
                            <h3 id="basicFloatPlanStopsTitle">Passengers and notification</h3>
                            <p>Passengers are optional. Enter one notification contact.</p>
                        </div>
                        <div class="row">
                            <div class="col-lg-6 mb-3">
                                <label class="form-label">Passengers</label>
                                <div class="fpw-basic-options-list" id="basicPassengerOptions">
                                    <p class="fpw-basic-options-empty">Loading passengers...</p>
                                </div>
                            </div>
                            <div class="col-lg-6 mb-3">
                                <label class="form-label" for="basicContactName">Notification contact name *</label>
                                <input type="text" class="form-control mb-2" id="basicContactName" maxlength="255" required>
                                <label class="form-label" for="basicContactEmail">Notification contact email *</label>
                                <input type="email" class="form-control mb-2" id="basicContactEmail" autocomplete="email" required>
                                <label class="form-label" for="basicContactPhone">Notification contact phone</label>
                                <input type="tel" class="form-control" id="basicContactPhone" inputmode="tel" maxlength="45">
                                <div class="invalid-feedback d-block d-none" id="basicContactError">
                                    Enter a notification contact name and valid email.
                                </div>
                            </div>
                        </div>
                        <div class="mb-3">
                            <label class="form-label" for="basicNotes">Notes</label>
                            <textarea class="form-control" id="basicNotes" rows="3"></textarea>
                        </div>
                    </section>
                </form>
            </div>
            <div class="modal-footer card-footer fpw-basic-modal-footer">
                <button type="button" class="btn-secondary" data-bs-dismiss="modal">Cancel</button>
                <button type="button" class="btn-secondary" id="basicFloatPlanSaveBtn">Save Draft</button>
                <button type="button" class="btn-primary" id="basicFloatPlanSendBtn">Save &amp; Send</button>
            </div>
        </div>
    </div>
</div>

<div class="modal fade" id="floatPlanCloneModal" tabindex="-1" aria-labelledby="floatPlanCloneLabel" aria-hidden="true" data-bs-backdrop="static" data-bs-keyboard="false">
    <div class="modal-dialog">
        <div class="modal-content dashboard-card">
            <div class="modal-header card-header">
                <h5 class="modal-title card-title" id="floatPlanCloneLabel">Float Plan Cloned</h5>
            </div>
            <div class="modal-body card-body">
                <p class="mb-0" data-clone-message>Float plan has been cloned.</p>
            </div>
            <div class="modal-footer">
                <button type="button" class="btn-primary" data-clone-ok>OK</button>
            </div>
        </div>
    </div>
</div>

<div class="modal fade" id="routeBuilderModal" tabindex="-1" aria-labelledby="routeBuilderLabel" aria-hidden="true" data-bs-backdrop="static" data-bs-keyboard="false">
    <div class="modal-dialog modal-dialog-scrollable routebuilder-modal-fullwidth">
        <div class="modal-content dashboard-card">
            <div class="modal-body card-body routebuilder-modal-body p-0">
                <h5 id="routeBuilderLabel" class="visually-hidden">Route Generator</h5>
                <cfinclude template="../includes/modals/route_generator_modal.cfm">
            </div>
        </div>
    </div>
</div>

<cfinclude template="../includes/footer_scripts.cfm">

<script src="https://unpkg.com/vue@3/dist/vue.global.prod.js"></script>
<script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js" integrity="sha256-20nQCchB9co0qIjJZRGuk2/Z9VM+kNiyxNV1lvTlZBo=" crossorigin=""></script>
<script src="https://cdnjs.cloudflare.com/ajax/libs/leaflet.draw/1.0.4/leaflet.draw.js"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/maps/leaflet-noaa-waypoint-map.js?v=20260526-cache-bump"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/validate.js?v=20260526-cache-bump"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/floatplanWizard.js?v=20261209-save-notice"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard/utils.js?v=20260526-cache-bump"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard/state.js?v=20260526-cache-bump"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard/alerts.js?v=20260526-cache-bump"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard/floatplans.js?v=20260801-single-trip-expired"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard/vessels.js?v=20261209-vessel-step-save"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard/contacts.js?v=20260526-cache-bump"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard/passengers.js?v=20260526-cache-bump"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard/operators.js?v=20260526-cache-bump"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard/waypoints.js?v=20261115-bahamas-full-rollback"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/shared/fuel-math.js?v=20260815-reserve-mode"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/shared/cruise-timeline-view.js?v=20261029-shared-timeline"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard/basic-floatplan.js?v=20261001-member-profile"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard/routebuilder.js?v=20261206-save-preview"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard/route-generator-tour.js?v=20260526-cache-bump"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/help-tour.js?v=20260724-onboarding"></script>
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard/onboarding.js?v=20261001-auth-overview"></script>

<!-- Dashboard-specific JS -->
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/dashboard.js?v=20261210-asset-modals"></script>

</body>
</html>
