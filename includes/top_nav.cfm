<cfscript>
topNavBasePath = "";
topNavHasRequestBase = false;
topNavHost = "";
topNavIsProduction = false;
topNavActive = "";
topNavApprovedHome = structKeyExists(request, "fpwApprovedHomepage") AND request.fpwApprovedHomepage;
topNavUserId = 0;
topNavIsLoggedIn = false;
topNavHasPremium = false;
topNavUserDisplayName = "";
topNavMemberDisplayInitials = "FP";
topNavFirstName = "";
topNavLastName = "";
topNavEmail = "";
topNavHowHref = "";
topNavRequestPath = "";
topNavBoatingSafetyActive = false;
topNavSoloBoatingGuideActive = false;
topNavCommonBoatingEmergenciesActive = false;
topNavShoreContactGuideActive = false;
topNavUserManualActive = false;
topNavWhyFloatPlanActive = false;
topNavFaqActive = false;
topNavFuelActive = false;
topNavBoatLoanActive = false;
topNavWeatherActive = false;
topNavCreditModelEnabled = (
  structKeyExists(application, "premiumSendCreditModelEnabled")
  AND listFindNoCase("1,true,yes,on", lCase(trim(toString(application.premiumSendCreditModelEnabled)))) GT 0
);

// Select the primary row from the actual entry template, including the three library dispatchers.
// Friendly URLs, record IDs and the member's session do not change a public page's presentation.
topNavRoot = reReplaceNoCase(replace(getCurrentTemplatePath(), chr(92), "/", "all"), "includes/top_nav\.cfm$", "");
topNavEntry = replaceNoCase(replace(getBaseTemplatePath(), chr(92), "/", "all"), topNavRoot, "", "one");
topNavPublicEntries = [
  "about.cfm", "common-boating-emergencies.cfm", "how-it-works.cfm", "press.cfm",
  "privacy_policy.cfm", "shore-contact-overdue-boater.cfm", "solo-boating-safety-guide.cfm",
  "terms_of_service.cfm", "why-use-a-float-plan.cfm", "press/floatplanwizard-launches.cfm", "faq/index.cfm",
  "app/contact.cfm", "app/fuel-calculator.cfm", "app/help.cfm", "app/pricing.cfm", "app/user-manual.cfm",
  "boat-fuel-calculator/boat-fuel-calculator.cfm", "boat-loan-calculator/index.cfm",
  "boating-guides/index.cfm", "boating-guides/chesapeake-bay/index.cfm", "boating-guides/bahamas/index.cfm",
  "boating-guides/bahamas/itineraries/fort-lauderdale-bimini/index.cfm",
  "fpw_great_loop_clockwise/index.cfm", "great-loop/trip-planning/index.cfm",
  "great-loop-bridge.cfm", "great-loop/bridges.cfm",
  "great-loop/ports/index.cfm", "app/great-loop-ports.cfm", "app/great-loop-port.cfm",
  "great-loop/locks/index.cfm", "app/great-loop-locks.cfm", "app/great-loop-lock.cfm",
  "great-loop/anchorages/index.cfm", "app/great-loop-anchorages.cfm", "app/great-loop-anchorage.cfm"
];
topNavPublicPrimary = topNavApprovedHome OR (topNavCreditModelEnabled AND arrayFindNoCase(topNavPublicEntries, topNavEntry) GT 0);

if (structKeyExists(request, "fpwBase")) {
  topNavHasRequestBase = true;
  topNavBasePath = trim(toString(request.fpwBase));
}

if (!topNavHasRequestBase AND !len(topNavBasePath) AND structKeyExists(cgi, "script_name")) {
  topNavBasePath = trim(toString(cgi.script_name));
  topNavBasePath = reReplace(topNavBasePath, "[?##].*$", "");
  topNavBasePath = replace(topNavBasePath, "\\", "/", "all");
  topNavBasePath = reReplaceNoCase(topNavBasePath, "/api/v1(/.*)?$", "");
  topNavBasePath = reReplaceNoCase(topNavBasePath, "/great-loop(/.*)?$", "");
  topNavBasePath = reReplaceNoCase(topNavBasePath, "/(app|admin|assets|tests)(/.*)?$", "");
  topNavBasePath = reReplaceNoCase(topNavBasePath, "/boat-fuel-calculator/boat-fuel-calculator\.cfm$", "");
  topNavBasePath = reReplaceNoCase(topNavBasePath, "/[^/]*\.(cfm|cfc)$", "");
  topNavBasePath = reReplace(topNavBasePath, "/$", "");
}

topNavBasePath = reReplace(topNavBasePath, "/$", "");
if (topNavBasePath EQ "/") {
  topNavBasePath = "";
}
if (len(topNavBasePath) AND left(topNavBasePath, 1) NEQ "/") {
  topNavBasePath = "/" & topNavBasePath;
}

if (structKeyExists(request, "fpwTopNavActive")) {
  topNavActive = lCase(trim(toString(request.fpwTopNavActive)));
}

if (structKeyExists(cgi, "request_uri")) {
  topNavRequestPath = toString(cgi.request_uri);
} else if (structKeyExists(cgi, "script_name")) {
  topNavRequestPath = toString(cgi.script_name);
}
topNavRequestPath = lCase(replace(trim(topNavRequestPath), "\", "/", "all"));
topNavRequestPath = reReplace(topNavRequestPath, "[?##].*$", "");

topNavResourceRouteMap = [
  { "pattern" = "/boat-loan-calculator", "active" = "resources-boat-loan-calculator" },
  { "pattern" = "/solo-boating-safety-guide", "active" = "resources-solo-boating-guide" },
  { "pattern" = "/common-boating-emergencies", "active" = "resources-common-boating-emergencies" },
  { "pattern" = "/shore-contact-overdue-boater", "active" = "resources-shore-contact-guide" },
  { "pattern" = "/why-use-a-float-plan", "active" = "resources-why-float-plan" },
  { "pattern" = "/boating-guides/chesapeake-bay", "active" = "resources-chesapeake-guide" },
  { "pattern" = "/faq/", "active" = "resources-faq" }
];

if (!len(topNavActive) OR topNavActive EQ "resources") {
  for (topNavResourceRouteIndex = 1; topNavResourceRouteIndex LTE arrayLen(topNavResourceRouteMap); topNavResourceRouteIndex++) {
    if (findNoCase(topNavResourceRouteMap[topNavResourceRouteIndex].pattern, topNavRequestPath)) {
      topNavActive = topNavResourceRouteMap[topNavResourceRouteIndex].active;
      break;
    }
  }
}

topNavUserManualActive = reFindNoCase("/app/user-manual\.cfm$", topNavRequestPath) GT 0;

topNavSoloBoatingGuideActive = topNavActive EQ "resources-solo-boating-guide";
topNavCommonBoatingEmergenciesActive = topNavActive EQ "resources-common-boating-emergencies";
topNavShoreContactGuideActive = topNavActive EQ "resources-shore-contact-guide";
topNavBoatingSafetyActive = topNavSoloBoatingGuideActive OR topNavCommonBoatingEmergenciesActive OR topNavShoreContactGuideActive;
topNavWhyFloatPlanActive = topNavActive EQ "resources-why-float-plan";
topNavChesapeakeGuideActive = topNavActive EQ "resources-chesapeake-guide";
topNavFaqActive = topNavActive EQ "resources-faq";
topNavFuelActive = topNavActive EQ "fuel";
topNavBoatLoanActive = topNavActive EQ "resources-boat-loan-calculator";
topNavWeatherActive = topNavActive EQ "weather";

topNavHowHref = topNavBasePath & "/how-it-works/";

if (structKeyExists(session, "user") AND isStruct(session.user)) {
  if (structKeyExists(session.user, "firstName")) {
    topNavFirstName = trim(toString(session.user.firstName));
  } else if (structKeyExists(session.user, "FIRSTNAME")) {
    topNavFirstName = trim(toString(session.user.FIRSTNAME));
  } else if (structKeyExists(session.user, "fName")) {
    topNavFirstName = trim(toString(session.user.fName));
  } else if (structKeyExists(session.user, "FNAME")) {
    topNavFirstName = trim(toString(session.user.FNAME));
  }

  if (structKeyExists(session.user, "lastName")) {
    topNavLastName = trim(toString(session.user.lastName));
  } else if (structKeyExists(session.user, "LASTNAME")) {
    topNavLastName = trim(toString(session.user.LASTNAME));
  } else if (structKeyExists(session.user, "lName")) {
    topNavLastName = trim(toString(session.user.lName));
  } else if (structKeyExists(session.user, "LNAME")) {
    topNavLastName = trim(toString(session.user.LNAME));
  }

  if (structKeyExists(session.user, "email")) {
    topNavEmail = trim(toString(session.user.email));
  } else if (structKeyExists(session.user, "EMAIL")) {
    topNavEmail = trim(toString(session.user.EMAIL));
  }

  if (structKeyExists(session.user, "userId") AND isNumeric(session.user.userId)) {
    topNavUserId = val(session.user.userId);
  } else if (structKeyExists(session.user, "id") AND isNumeric(session.user.id)) {
    topNavUserId = val(session.user.id);
  } else if (structKeyExists(session.user, "USERID") AND isNumeric(session.user.USERID)) {
    topNavUserId = val(session.user.USERID);
  } else if (structKeyExists(session.user, "ID") AND isNumeric(session.user.ID)) {
    topNavUserId = val(session.user.ID);
  }

  topNavUserDisplayName = trim(topNavFirstName & " " & topNavLastName);
  if (!len(topNavUserDisplayName)) {
    topNavUserDisplayName = topNavEmail;
  }
}

topNavIsLoggedIn = topNavUserId GT 0;

if (topNavIsLoggedIn) {
  if (!len(topNavUserDisplayName)) {
    topNavUserDisplayName = "Member";
  }

  topNavInitialParts = listToArray(reReplace(topNavUserDisplayName, "\s+", " ", "all"), " ");
  topNavMemberDisplayInitials = "";
  topNavInitialLimit = arrayLen(topNavInitialParts);
  if (topNavInitialLimit GT 2) {
    topNavInitialLimit = 2;
  }
  for (topNavInitialPartIndex = 1; topNavInitialPartIndex LTE topNavInitialLimit; topNavInitialPartIndex++) {
    if (len(topNavInitialParts[topNavInitialPartIndex])) {
      topNavMemberDisplayInitials = topNavMemberDisplayInitials & left(topNavInitialParts[topNavInitialPartIndex], 1);
    }
  }
  if (!len(topNavMemberDisplayInitials)) {
    topNavMemberDisplayInitials = left(topNavUserDisplayName, 2);
  }
  topNavMemberDisplayInitials = uCase(topNavMemberDisplayInitials);

  if (!(structKeyExists(request, "fpwTripPreview") AND request.fpwTripPreview)) {
    try {
      topNavAccess = new fpw.api.v1.MemberEntitlementService().init("fpw").getCurrentAccess(topNavUserId);
      if (structKeyExists(topNavAccess, "hasPremium") AND topNavAccess.hasPremium EQ true) {
        topNavHasPremium = true;
      }
    } catch (any topNavAccessError) {
      topNavHasPremium = false;
    }
  }
}

function renderFpwNavIcon(required string name, string extraClass = "") output=false {
  var iconName = lCase(trim(arguments.name));
  var iconClass = "fpw-svg-icon";
  var iconViewBox = "0 0 48 48";
  var iconPaths = "";

  if (len(trim(arguments.extraClass))) {
    iconClass = iconClass & " " & trim(arguments.extraClass);
  }

  switch (iconName) {
    case "brand-wheel":
      iconClass = iconClass & " fpw-icon-brand-wheel";
      iconViewBox = "0 0 64 64";
      iconPaths = '<circle cx="32" cy="32" r="13"></circle><circle cx="32" cy="32" r="5"></circle><path d="M32 4v10"></path><path d="M32 50v10"></path><path d="M4 32h10"></path><path d="M50 32h10"></path><path d="M12.2 12.2l7.1 7.1"></path><path d="M44.7 44.7l7.1 7.1"></path><path d="M51.8 12.2l-7.1 7.1"></path><path d="M19.3 44.7l-7.1 7.1"></path><circle cx="32" cy="4" r="2.6"></circle><circle cx="32" cy="60" r="2.6"></circle><circle cx="4" cy="32" r="2.6"></circle><circle cx="60" cy="32" r="2.6"></circle><circle cx="12.2" cy="12.2" r="2.3"></circle><circle cx="51.8" cy="12.2" r="2.3"></circle><circle cx="12.2" cy="51.8" r="2.3"></circle><circle cx="51.8" cy="51.8" r="2.3"></circle>';
      break;
    case "how":
      iconClass = iconClass & " fpw-icon-how";
      iconPaths = '<circle cx="24" cy="24" r="15"></circle><path d="M14 34L34 14"></path><path d="M19 16h7"></path><path d="M22 32h7"></path>';
      break;
    case "help":
      iconClass = iconClass & " fpw-icon-help";
      iconPaths = '<circle cx="24" cy="24" r="18"></circle><path d="M18 18a6 6 0 1 1 9 5c-2 1-3 2-3 5"></path><circle cx="24" cy="35" r="1"></circle>';
      break;
    case "message-circle":
      iconPaths = '<path d="M42 23a18 18 0 0 1-18 18c-3 0-6-.7-8.5-2L5 43l4-10.5A18 18 0 1 1 42 23z"></path>';
      break;
    case "mail":
      iconPaths = '<rect x="6" y="11" width="36" height="27" rx="3"></rect><path d="m7 13 17 13 17-13"></path><path d="m7 36 12-12M41 36 29 24"></path>';
      break;
    case "lightbulb":
      iconPaths = '<path d="M17 32c0-6-7-8-7-16a14 14 0 1 1 28 0c0 8-7 10-7 16z"></path><path d="M17 38h14M20 44h8"></path>';
      break;
    case "route":
      iconClass = iconClass & " fpw-icon-route";
      iconPaths = '<path d="M14 38c8-8 13 6 22-3"></path><path d="M16 13c0 5-6 8-6 8s-6-3-6-8a6 6 0 0 1 12 0z"></path><circle cx="10" cy="13" r="2"></circle><path d="M44 17c0 5-6 8-6 8s-6-3-6-8a6 6 0 0 1 12 0z"></path><circle cx="38" cy="17" r="2"></circle><path d="M18 25h5"></path><path d="M27 25h3"></path>';
      break;
    case "map":
      iconClass = iconClass & " fpw-icon-map";
      iconPaths = '<path d="M7 12l10-4 14 4 10-4v28l-10 4-14-4-10 4z"></path><path d="M17 8v28"></path><path d="M31 12v28"></path>';
      break;
    case "tools":
      iconClass = iconClass & " fpw-icon-tools";
      iconPaths = '<path d="M31 6a10 10 0 0 0 11 13L20 41a6 6 0 0 1-8-8l22-22A10 10 0 0 0 31 6z"></path><circle cx="16" cy="36" r="2"></circle>';
      break;
    case "pricing":
      iconClass = iconClass & " fpw-icon-pricing";
      iconPaths = '<path d="M8 21L21 8h17v17L25 38z"></path><circle cx="32" cy="16" r="3"></circle>';
      break;
    case "user":
      iconClass = iconClass & " fpw-icon-user";
      iconPaths = '<circle cx="24" cy="24" r="18"></circle><circle cx="24" cy="18" r="6"></circle><path d="M13 36c3-7 19-7 22 0"></path>';
      break;
    case "lock":
      iconClass = iconClass & " fpw-icon-lock-library";
      iconViewBox = "0 0 64 64";
      iconPaths = '<path d="M22 30v-8a10 10 0 0 1 20 0v8"></path><path d="M16 30h32v18H16z"></path><path d="M24 30v-8"></path><path d="M40 30v-8"></path><path d="M12 48c4 0 4 3 8 3s4-3 8-3 4 3 8 3 4-3 8-3 4 3 8 3"></path><path d="M12 56c4 0 4 3 8 3s4-3 8-3 4 3 8 3 4-3 8-3 4 3 8 3"></path>';
      break;
    case "bridge":
      iconClass = iconClass & " fpw-icon-bridge-library";
      iconViewBox = "0 0 64 64";
      iconPaths = '<path d="M10 42h44"></path><path d="M16 42c5-14 27-14 32 0"></path><path d="M20 42V28"></path><path d="M32 42V22"></path><path d="M44 42V28"></path><path d="M14 34h36"></path><path d="M8 50c4 0 4 3 8 3s4-3 8-3 4 3 8 3 4-3 8-3 4 3 8 3 4-3 8-3"></path>';
      break;
    case "anchor":
      iconClass = iconClass & " fpw-icon-anchor-library";
      iconViewBox = "0 0 64 64";
      iconPaths = '<circle cx="32" cy="12" r="5"></circle><path d="M32 17v32"></path><path d="M22 25h20"></path><path d="M16 38c0 10 7 18 16 18s16-8 16-18"></path><path d="M10 42l6-4 5 6"></path><path d="M54 42l-6-4-5 6"></path>';
      break;
    case "compass":
      iconClass = iconClass & " fpw-icon-compass";
      iconViewBox = "0 0 64 64";
      iconPaths = '<circle cx="32" cy="32" r="24"></circle><path d="M40 20l-6 18-18 6 6-18z"></path><circle cx="32" cy="32" r="2"></circle>';
      break;
    case "fuel":
      iconClass = iconClass & " fpw-icon-fuel";
      iconViewBox = "0 0 64 64";
      iconPaths = '<path d="M16 10h24v44H16z"></path><path d="M22 16h12v12H22z"></path><path d="M40 20h5l7 7v20a5 5 0 0 1-10 0v-9h-2"></path><path d="M45 20v10h7"></path><path d="M12 54h32"></path>';
      break;
    case "calculator":
      iconClass = iconClass & " fpw-icon-calculator";
      iconViewBox = "0 0 64 64";
      iconPaths = '<rect x="14" y="6" width="36" height="52" rx="4"></rect><rect x="21" y="13" width="22" height="12" rx="1"></rect><path d="M22 34h2M31 34h2M40 34h2M22 42h2M31 42h2M40 42h2M22 50h2M31 50h2M40 50h2"></path>';
      break;
    case "weather":
      iconClass = iconClass & " fpw-icon-weather";
      iconViewBox = "0 0 64 64";
      iconPaths = '<path d="M20 42h28a9 9 0 0 0 0-18 14 14 0 0 0-27-4A11 11 0 0 0 20 42z"></path><path d="M16 16l-4-4"></path><path d="M28 10V4"></path><path d="M8 28H2"></path><path d="M12 44l-4 4"></path>';
      break;
    case "checklist":
      iconClass = iconClass & " fpw-icon-checklist";
      iconViewBox = "0 0 64 64";
      iconPaths = '<path d="M18 12h28v44H18z"></path><path d="M26 12a6 6 0 0 1 12 0"></path><path d="M24 26l4 4 8-9"></path><path d="M24 40h16"></path><path d="M24 48h12"></path>';
      break;
    case "book-open":
      iconClass = iconClass & " fpw-icon-book-open";
      iconViewBox = "0 0 64 64";
      iconPaths = '<path d="M32 16C24 10 15 9 6 12v38c9-3 18-2 26 4 8-6 17-7 26-4V12c-9-3-18-2-26 4z"></path><path d="M32 16v38"></path><path d="M13 22c4-1 8 0 12 2M13 30c4-1 8 0 12 2M13 38c4-1 8 0 12 2M39 24c4-2 8-3 12-2M39 32c4-2 8-3 12-2M39 40c4-2 8-3 12-2"></path>';
      break;
    case "kayak":
      iconClass = iconClass & " fpw-icon-kayak";
      iconViewBox = "0 0 64 64";
      iconPaths = '<circle cx="25" cy="14" r="4"></circle><path d="M25 18l5 9 10 3"></path><path d="M29 23l-8 8 11 6"></path><path d="M42 20L25 40"></path><path d="M43 17l5 4-4 5-5-4z"></path><path d="M22 39l-4 6-5-4 5-5z"></path><path d="M8 40h48c-5 8-13 12-24 12S13 48 8 40z"></path><path d="M6 57c4 0 4-3 8-3s4 3 8 3 4-3 8-3 4 3 8 3 4-3 8-3 4 3 8 3"></path>';
      break;
    case "route-cta":
      iconClass = iconClass & " fpw-icon-route-cta";
      iconViewBox = "0 0 64 64";
      iconPaths = '<path d="M14 44c12-14 22 10 36-8"></path><path d="M18 18c0 7-8 12-8 12s-8-5-8-12a8 8 0 0 1 16 0z"></path><circle cx="10" cy="18" r="2.5"></circle><path d="M60 24c0 7-8 12-8 12s-8-5-8-12a8 8 0 0 1 16 0z"></path><circle cx="52" cy="24" r="2.5"></circle><path d="M24 34h6"></path><path d="M36 34h3"></path>';
      break;
    case "launch":
      iconClass = iconClass & " fpw-icon-launch";
      iconPaths = '<path d="M29 5c6 2 11 7 14 14L30 32 16 18z"></path><path d="M16 18l-8 3-4 9 10-4"></path><path d="M30 32l-3 8-9 4 4-10"></path><circle cx="31" cy="17" r="3"></circle><path d="M12 34l-6 6"></path><path d="M18 38l-4 4"></path>';
      break;
    default:
      return "";
  }

  return '<svg class="' & iconClass & '" viewBox="' & iconViewBox & '" aria-hidden="true" focusable="false">' & iconPaths & '</svg>';
}


// Approved navigation asset paths; color and rendered stroke weight are supplied by the header CSS.
function renderFpwApprovedNavIcon(required string name, string className = "") {
  var viewBox = "0 0 64 64";
  var paths = "";
  switch (arguments.name) {
    case "plan":
      viewBox = "0 0 64 64";
      paths = '<path d="m5 10 10-4 12 5 12-5 12 5 8-4v43l-10 4-12-5-12 5-10-5zM15 6v43M39 6v43"/>';
      break;
    case "explore":
      viewBox = "0 0 64 64";
      paths = '<path d="m5 9 16-5 21 8 17-6v49l-17 6-21-8-16 5zM21 4v49M42 12v49"/>';
      break;
    case "learn":
      viewBox = "0 0 64 64";
      paths = '<path d="M21 47v-6c-11-7-16-17-12-27 5-15 29-17 39-4 9 13 1 25-8 31v6zM22 55h18M25 61h12"/>';
      break;
    case "tools":
      viewBox = "0 0 64 64";
      paths = '<path d="M13 7c-1 9 5 13 13 12l25 28a7 7 0 0 1-10 10L18 29C10 30 4 22 7 13l7 7 8-2zM52 6l6 6-18 18-7-7zM8 57l21-21"/>';
      break;
    case "help":
      viewBox = "0 0 64 64";
      paths = '<circle cx="32" cy="32" r="26"/><path d="M23 22c0-14 22-15 22-1 0 11-13 10-13 20M32 49v2"/>';
      break;
    case "user":
      viewBox = "0 0 64 64";
      paths = '<circle cx="32" cy="18" r="11"/><path d="M10 57v-8c0-13 12-20 22-20s22 7 22 20v8z"/>';
      break;
    case "ship":
      viewBox = "0 0 64 64";
      paths = '<path d="M14 28h36l8 13-26 13L6 41zM23 28V15h18v13M32 15V6M6 58c8 4 15 4 23 0 8 4 16 4 29 0"/>';
      break;
    case "anchor":
      viewBox = "0 0 64 64";
      paths = '<circle cx="32" cy="9" r="6"/><path d="M32 15v42M20 25h24M9 39c-1 15 11 22 23 18 12 4 24-3 23-18M9 39l-5 7M55 39l5 7"/>';
      break;
    case "bridge":
      viewBox = "0 0 64 64";
      paths = '<path d="M5 40h54M11 40V18M53 40V18M11 24h42M16 40c2-15 7-20 16-20s14 5 16 20M5 51h54"/>';
      break;
    case "lock":
      viewBox = "0 0 64 64";
      paths = '<rect x="13" y="29" width="38" height="30" rx="4"/><path d="M20 29V20a12 12 0 0 1 24 0v9M32 40v10"/>';
      break;
    case "pin":
      viewBox = "0 0 64 64";
      paths = '<path d="M32 61s-21-23-21-39a21 21 0 0 1 42 0c0 16-21 39-21 39z"/><circle cx="32" cy="23" r="7"/>';
      break;
    case "waves":
      viewBox = "0 0 64 64";
      paths = '<path d="M4 17c8 0 8 7 16 7s8-7 16-7 8 7 16 7 8-7 8-7M4 32c8 0 8 7 16 7s8-7 16-7 8 7 16 7 8-7 8-7M4 47c8 0 8 7 16 7s8-7 16-7 8 7 16 7 8-7 8-7"/>';
      break;
    case "search":
      viewBox = "0 0 64 64";
      paths = '<circle cx="27" cy="27" r="18"/><path d="m41 41 17 17"/>';
      break;
    case "document":
      viewBox = "0 0 64 64";
      paths = '<path d="M16 5h24l11 11v43H16zM40 5v13h11M23 29h19M23 38h19M23 47h12"/>';
      break;
    case "route-planning":
      viewBox = "0 0 24 24";
      paths = '<circle cx="4.5" cy="5" r="2"/><circle cx="19" cy="18" r="2"/><path d="M6.5 5H16a3 3 0 0 1 0 6H8a3.5 3.5 0 1 0 0 7h9"/><path d="m13 2 3 3-3 3"/>';
      break;
    case "float-plan":
      viewBox = "0 0 24 24";
      paths = '<rect x="5" y="4" width="14" height="18" rx="2"/><path d="M9 4V2h6v2M8.5 10l1.5 1.5 3-3M8.5 16h7M8.5 19h5"/>';
      break;
    case "boat-vessel":
      viewBox = "0 0 24 24";
      paths = '<path d="M4 15 12 20l8-5-2-7H6z"/><path d="M12 8V2m0 2 4 4m-4-4L8 8M2 22c2 0 3-2 5-2s3 2 5 2 3-2 5-2 3 2 5 2"/>';
      break;
    case "mileage-override":
      viewBox = "0 0 24 24";
      paths = '<path d="M3 17.5 8 13l3 2 6-7 4 3"/><path d="M15 4h6v6M4 21h16"/><path d="M3 7h7M3 10h4"/>';
      break;
    case "fuel-pump":
      viewBox = "0 0 24 24";
      paths = '<path d="M5 21V5a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v16M3 21h16M7 7h8v6H7z"/><path d="M17 9h2l2 3v6a2 2 0 0 1-4 0v-2"/><path d="m19 9 2 3"/>';
      break;
    case "calculator":
      viewBox = "0 0 24 24";
      paths = '<rect x="5" y="2.5" width="14" height="19" rx="2"/><rect x="8" y="5.5" width="8" height="4" rx=".5"/><path d="M8.5 13h1m4 0h1m-6 3.5h1m4 0h1M8.5 20h1m4 0h1" stroke-width="2.4"/>';
      break;
    case "marine-weather":
      viewBox = "0 0 24 24";
      paths = '<path d="M7.2 18.5H17a4 4 0 1 0-.8-7.9 6 6 0 0 0-11.1 2.6A3 3 0 0 0 7.2 18.5Z"/><path d="M4 5.5 2.7 4M11 2v2M3 9H1M17 3.5l-1.2 1.2"/><path d="M7 21h9"/>';
      break;
    case "clock":
      viewBox = "0 0 24 24";
      paths = '<circle cx="12" cy="12" r="9"/><path d="M12 6.5V12l4 2.5"/>';
      break;
    default:
      return "";
  }
  return '<svg class="fpw-approved-icon ' & encodeForHTMLAttribute(arguments.className) & '" data-fpw-approved-icon="' & encodeForHTMLAttribute(arguments.name) & '" viewBox="' & viewBox & '" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">' & paths & '</svg>';
}

function renderFpwActionIcon(required string name, required string cssClass) output=false {
  var shapes = "";
  switch (arguments.name) {
    case "workspace-dashboard":
      shapes = '<rect x="4" y="4" width="6" height="6"></rect><rect x="14" y="4" width="6" height="6"></rect><rect x="4" y="14" width="6" height="6"></rect><rect x="14" y="14" width="6" height="6"></rect>';
      break;
    case "workspace-cruise":
      shapes = '<path d="M4 19h16"></path><path d="M7 16h8l3-4H9z"></path><path d="M9 12V5l6 7"></path>';
      break;
    case "workspace-monitor":
      shapes = '<path d="M4 17h16"></path><path d="M7 14l4-4 3 3 4-6"></path><path d="M6 21h12"></path>';
      break;
    case "workspace-weather":
      shapes = '<path d="M8 18h9a4 4 0 0 0 .5-8 6 6 0 0 0-11-1.7A5 5 0 0 0 8 18z"></path><path d="M8 7V4"></path>';
      break;
    case "workspace-fuel":
      shapes = '<path d="M5 20V4h9v16"></path><path d="M8 8h3"></path><path d="M14 9h2.5L19 12v6a2 2 0 0 0 4 0v-4"></path>';
      break;
    case "logout":
      shapes = '<path d="M10 17 15 12 10 7"></path><path d="M15 12H3"></path><path d="M21 4v16"></path>';
      break;
    default:
      return renderFpwNavIcon(arguments.name, arguments.cssClass);
  }
  return '<svg class="' & encodeForHTMLAttribute(arguments.cssClass) & '" viewBox="0 0 24 24" aria-hidden="true" focusable="false">' & shapes & '</svg>';
}

topNavPlanActive = listFindNoCase("dashboard,active-cruise", topNavActive) GT 0;
topNavExploreActive = topNavChesapeakeGuideActive OR findNoCase("/boating-guides/bahamas", topNavRequestPath) GT 0 OR listFindNoCase("explore-guides,explore-legs", topNavActive) GT 0 OR findNoCase("/great-loop/", topNavRequestPath) GT 0 OR findNoCase("/great-loop-", topNavRequestPath) GT 0;
topNavLearnActive = topNavBoatingSafetyActive OR topNavWhyFloatPlanActive OR findNoCase("/how-it-works", topNavRequestPath) GT 0;
topNavToolsActive = topNavFuelActive OR topNavBoatLoanActive OR topNavWeatherActive;

topNavHelpActive = listFindNoCase("help,help-contact,help-support,help-feedback", topNavActive) GT 0 OR topNavUserManualActive OR topNavFaqActive;
topNavHelpPage = topNavActive;
if (structKeyExists(request, "fpwTopNavHelpPage")) {
  topNavHelpPage = lCase(trim(toString(request.fpwTopNavHelpPage)));
}
topNavHelpSections = {
  "dashboard" = "1-find-your-way-around-fpw",
  "completed-trip" = "23-view-the-completed-trip-record",
  "active-cruise" = "18-read-active-cruise",
  "monitoring" = "19-check-in-and-understand-monitoring",
  "weather" = "13-use-weather-in-planning-and-underway",
  "fuel" = "14-use-the-linked-fuel-and-range-calculator"
};

topNavShowAppSubnav = topNavIsLoggedIn
  AND listFindNoCase("dashboard,active-cruise,monitoring,weather,fuel", topNavActive) GT 0;

// Global navigation definitions are evaluated for this request only.
// Array order is display order. Reuse a shared destination when two menus lead to the same place.
topNavMenu = {};
topNavMenu.shared = {
  dashboard = {id="dashboard", label="Dashboard", href=topNavBasePath & "/app/dashboard.cfm",
    icon="workspace-dashboard", active=topNavActive EQ "dashboard"},
  activeCruise = {id="active-cruise", label="Active Cruise", href=topNavBasePath & "/app/active-cruise.cfm",
    icon="workspace-cruise", active=topNavActive EQ "active-cruise"},
  weather = {id="weather", label="Weather", href=topNavBasePath & "/app/weather.cfm",
    icon="workspace-weather", active=topNavWeatherActive},
  fuel = {id="fuel", label="Fuel Calculator", href=topNavBasePath & "/boat-fuel-calculator/",
    icon="workspace-fuel", active=topNavFuelActive},
  manual = {id="manual", label="User Manual", href=topNavBasePath & "/app/user-manual.cfm",
    active=topNavUserManualActive},
  join = {id="join", label="Start Free", href=topNavBasePath & "/app/join.cfm"},
  logout = {id="logout", label="Logout", href=topNavBasePath & "/index.cfm",
    icon="logout", description="Sign out securely", logout=true}
};
topNavMenu.brand = {
  label="FloatPlanWizard", ariaLabel="FloatPlanWizard home",
  href=topNavApprovedHome ? topNavBasePath & "/" : (topNavIsLoggedIn ? topNavMenu.shared.dashboard.href : topNavBasePath & "/##top")
};
topNavMenu.launch = {label="Learn More", href=topNavMenu.shared.join.href, visible=NOT topNavIsLoggedIn};

// Arrays preserve display order. Sections and items share the same request-local
// visibility convention as groups: an omitted visible flag means always shown.
topNavMenu.shared.helpCenter = {label="Help Center", href=topNavBasePath & "/help/"};
topNavMenu.shared.contact = {href=topNavBasePath & "/app/contact.cfm"};
topNavMenu.shared.soloGuide = {href=topNavBasePath & "/solo-boating-safety-guide/"};
topNavMenu.shared.loopGuide = {href=topNavBasePath & "/great-loop/trip-planning/"};

topNavMenu.primary = [
  {
    id="Plan", label="Plan a Trip", icon="plan", layout="rows", visible=topNavIsLoggedIn, active=topNavPlanActive,
    headingIcon="route-planning", description="Everything you need to prepare and share a boating trip.",
    sections=[{items=[
      {id="planner", label="Route & Trip Generator", href=topNavMenu.shared.dashboard.href & "?recoveryAction=planner",
       icon="route-planning", tone="yellow", description="Build and customize your route."},
      {id="routes", label="My Routes", href=topNavMenu.shared.dashboard.href & "?recoveryAction=routes",
       icon="route-planning", tone="yellow", description="View and manage saved routes."},
      {id="vessels", label="My Vessels", href=topNavMenu.shared.dashboard.href & "##vesselsPanel",
       icon="ship", tone="yellow", description="Manage vessel specs."},
      {id="floatPlans", label="Float Plan Workspace", href=topNavMenu.shared.dashboard.href & "?recoveryAction=plans",
       icon="float-plan", tone="orange", separator=true, description="View and continue your float plans."},
      {id="activeCruise", label=topNavMenu.shared.activeCruise.label, href=topNavMenu.shared.activeCruise.href,
       active=topNavMenu.shared.activeCruise.active, icon="boat-vessel", description="Monitor your trip in real time."},
      {id="follow", label="How to Follow a Trip", href=topNavMenu.shared.helpCenter.href & "##follow",
       icon="pin", description="Learn how to view a shared trip."}
    ]}]
  },
  {
    id="Explore", label="Explore", icon="explore", layout="explore", active=topNavExploreActive,
    sections=[
      {id="fpwCruisingGuidesTitle", label="Cruising Guides", className="fpw-explore-guides", icon="explore", items=[
        {id="chesapeake", kind="guideCard", labelLines=["Chesapeake Bay", "Cruising Guide"],
         href=topNavBasePath & "/boating-guides/chesapeake-bay/", active=topNavChesapeakeGuideActive,
         image={src=topNavBasePath & "/assets/images/navigation/explore/chesapeake-menu.jpg", width=549, height=438,
                alt="Chesapeake Bay lighthouse at sunset"},
         description="Routes, destinations, travel times and more."},
        {id="greatLoopGuide", kind="guideCard", labelLines=["Great Loop", "Planning Guide"],
         href=topNavMenu.shared.loopGuide.href, active=(findNoCase("/great-loop/trip-planning", topNavRequestPath) GT 0),
         image={src=topNavBasePath & "/assets/images/navigation/explore/great-loop-menu.jpg", width=549, height=396,
                alt="Cruising boat on a tree-lined waterway"},
         description="Plan your entire loop with FPW."},
        {id="allGuides", label="All Cruising Guides", href=topNavBasePath & "/boating-guides/",
         active=(topNavActive EQ "explore-guides"), icon="document", separator=true}
      ]},
      {id="fpwLoopLibrariesTitle", label="Great Loop Libraries", className="fpw-explore-libraries", icon="pin", items=[
        {id="ports", label="Ports", href=topNavBasePath & "/great-loop/ports/", icon="ship",
         active=(findNoCase("/great-loop/ports/", topNavRequestPath) GT 0)},
        {id="anchorages", label="Anchorages", href=topNavBasePath & "/great-loop/anchorages/", icon="anchor",
         active=(findNoCase("/great-loop/anchorages/", topNavRequestPath) GT 0)},
        {id="bridges", label="Bridges", href=topNavBasePath & "/great-loop/bridges/", icon="bridge",
         active=(findNoCase("/great-loop/bridges/", topNavRequestPath) GT 0)},
        {id="locks", label="Locks", href=topNavBasePath & "/great-loop/locks/", icon="lock",
         active=(findNoCase("/great-loop/locks/", topNavRequestPath) GT 0)},
        {id="legs", label="Great Loop Waterway Legs", href=topNavBasePath & "/fpw_great_loop_clockwise/", icon="waves",
         active=(topNavActive EQ "explore-legs")}
      ]},
      {id="fpwFeaturedDestinationTitle", label="Featured Destination", className="fpw-explore-feature", icon="featured-star", items=[
        {id="bahamas", kind="feature", title="Bahamas Guide", label="View Bahamas Guide",
         href=topNavBasePath & "/boating-guides/bahamas/", active=(findNoCase("/boating-guides/bahamas", topNavRequestPath) GT 0),
         image={src=topNavBasePath & "/assets/images/navigation/explore/bahamas-featured.jpg", width=710, height=376,
                alt="Turquoise Bahamas islands and sailboat viewed from above"},
         description="Routes, island destinations, customs, and trip planning for a successful Bahamas cruise."}
      ]}
    ]
  },
  {
    id="Learn", label="Learn", icon="learn", layout="columns", active=topNavLearnActive,
    sections=[
      {id="fpwBoatingSafetyTitle", label="Boating Safety", href=topNavMenu.shared.soloGuide.href,
       tracking={event="public_nav_boating_safety_click", label="Boating Safety", destination="solo_boating_safety_guide"},
       items=[
        {id="soloSafety", label="Solo Boating Safety", href=topNavMenu.shared.soloGuide.href, icon="ship",
         active=topNavSoloBoatingGuideActive, description="Prepare for a safer solo trip.",
         tracking={event="public_nav_solo_boating_safety_guide_click", label="Solo Boating Safety Guide", destination="solo_boating_safety_guide"}},
        {id="shoreContact", label="Shore Contact Guide", href=topNavBasePath & "/shore-contact-overdue-boater/", icon="document",
         active=topNavShoreContactGuideActive, description="What to do when a boater misses a check-in or expected return.",
         tracking={event="public_nav_shore_contact_guide_click", label="Shore Contact Guide", destination="shore_contact_overdue_boater"}},
        {id="emergencies", label="Boating Emergencies", href=topNavBasePath & "/common-boating-emergencies/", icon="help",
         active=topNavCommonBoatingEmergenciesActive, description="Prepare for common situations afloat.",
         tracking={event="public_nav_common_boating_emergencies_click", label="Common Boating Emergencies", destination="common_boating_emergencies"}}
      ]},
      {id="fpwUsingFpwTitle", label="Using FPW", items=[
        {id="why", label="Why Use a Float Plan", href=topNavBasePath & "/why-use-a-float-plan/", icon="document",
         active=topNavWhyFloatPlanActive, description="Understand the purpose of a float plan."},
        {id="how", label="How FPW Works", href=topNavHowHref, icon="plan", description="Plan, share, and manage your trip."},
        {id="features", label="Features", href=topNavBasePath & "/##fpwProductPreview", icon="tools",
         description="Explore FloatPlanWizard."}
      ]}
    ]
  },
  {
    id="Tools", label="Tools", icon="tools", layout="rows", active=topNavToolsActive,
    headingIcon="tools", description="Calculators and information to help make planning decisions.",
    sections=[{items=[
      {id="fuel", label=topNavMenu.shared.fuel.label, href=topNavMenu.shared.fuel.href, active=topNavMenu.shared.fuel.active,
       icon="fuel-pump", tone="yellow", description="Estimate fuel usage, range and costs."},
      {id="loan", label="Boat Loan & Ownership Calculator", href=topNavBasePath & "/boat-loan-calculator/",
       active=topNavBoatLoanActive, icon="calculator", description="Estimate payments and costs."},
      {id="weather", label="Marine Weather", href=topNavMenu.shared.weather.href, active=topNavMenu.shared.weather.active,
       icon="marine-weather", separator=true, description="Current conditions and forecasts."},
      {id="timing", label="Route Timing Guide",
       href=topNavMenu.shared.manual.href & "##12-understand-the-cruise-timeline-time-and-fuel-estimates",
       icon="clock", description="Understand travel time and daily legs."},
      {id="mileage", label="Mileage Override Guide", href=topNavMenu.shared.loopGuide.href & "##mileage-override",
       icon="mileage-override", description="When and how to adjust distances."}
    ]}]
  },
  {
    id="Help", label="Help", icon="help", layout="rows", active=topNavHelpActive, helpHook=true,
    headingIcon="help", description="Guidance and support for your planning.",
    sections=[{items=[
      {id="helpCenter", label=topNavMenu.shared.helpCenter.label, href=topNavMenu.shared.helpCenter.href,
       icon="explore", active=(topNavActive EQ "help" AND NOT topNavUserManualActive),
       description="Guides, tutorials, and frequently asked questions."},
      {id="manual", label=topNavMenu.shared.manual.label, href=topNavMenu.shared.manual.href, active=topNavMenu.shared.manual.active,
       icon="document", description="Step-by-step instructions for FloatPlanWizard."},
      {id="faq", label="FAQ", href=topNavBasePath & "/faq/", active=topNavFaqActive, icon="help",
       separator=true, description="Answers to common questions."},
      {id="contact", label="Contact Support", href=topNavMenu.shared.contact.href, icon="help",
       active=(topNavActive EQ "help-contact"), description="Contact the FloatPlanWizard team."},
      {id="support", label="Submit a Support Request", href=topNavMenu.shared.contact.href & "?mode=support##contactForm",
       active=(topNavActive EQ "help-support"), icon="document", separator=true, description="Report a problem or request assistance."},
      {id="feedback", label="Suggest a Feature", href=topNavMenu.shared.contact.href & "?mode=feedback##contactForm",
       active=(topNavActive EQ "help-feedback"), icon="learn", description="Share ideas to improve FloatPlanWizard."}
    ]}]
  }
];

function renderFpwPublicNavTracking(required struct entry, required boolean signedIn) {
  if (arguments.signedIn OR NOT structKeyExists(arguments.entry, "tracking")) {
    return "";
  }
  var tracking = arguments.entry.tracking;
  return ' data-fpw-nav-track="' & encodeForHTMLAttribute(tracking.event) & '" data-fpw-nav-track-location="public_header"'
    & ' data-fpw-nav-track-menu-group="resources" data-fpw-nav-track-label="' & encodeForHTMLAttribute(tracking.label)
    & '" data-fpw-nav-track-destination-key="' & encodeForHTMLAttribute(tracking.destination) & '" data-fpw-nav-track-auth-state="signed_out"';
}

topNavMenu.actions = [
  {id="pricing", label="Pricing", href=topNavBasePath & "/app/pricing.cfm", visible=NOT topNavIsLoggedIn,
    cssClass="fpw-nav-link fpw-pricing-link", icon="pricing"},
  {id="dashboard", label=topNavMenu.shared.dashboard.label, href=topNavMenu.shared.dashboard.href,
    visible=topNavIsLoggedIn AND NOT topNavShowAppSubnav, active=topNavMenu.shared.dashboard.active,
    cssClass="fpw-nav-link fpw-dashboard-link", icon=topNavMenu.shared.dashboard.icon},
  {id="account", label=topNavUserDisplayName, visible=topNavIsLoggedIn, active=topNavActive EQ "account",
    panelId="fpwAccountMenu", icon="user", children=[
      {id="profile", label="My Account", href=topNavBasePath & "/app/account.cfm", icon="user", description="Profile and settings"},
      topNavMenu.shared.logout
    ]},
  {id="logout", label=topNavMenu.shared.logout.label, href=topNavMenu.shared.logout.href, visible=topNavIsLoggedIn,
    cssClass="fpw-nav-link fpw-logout-direct", logout=true, textOnly=true},
  {id="join", label=topNavMenu.shared.join.label, href=topNavMenu.shared.join.href, visible=NOT topNavIsLoggedIn,
    cssClass="fpw-cta fpw-cta-primary", arrow=true},
  {id="login", label=topNavPublicPrimary ? "Log In" : "Login", href=topNavBasePath & "/app/login.cfm", visible=NOT topNavIsLoggedIn,
    cssClass="fpw-nav-link fpw-login-link", icon="user", approvedIcon=true, authIntent="dashboard", authLabel="Account"}
];

// The responsive controller moves existing guest action nodes to preserve keyboard order.
// Each pair names the node to move and the sibling it precedes in that layout.
topNavMenu.guestPlacement = {
  mobile = ["signup", "pricing"],
  desktopHome = [["login", "signup"], ["pricing", "login"]],
  desktopInner = ["pricing", "signup"]
};

topNavMenu.workspace = [
  topNavMenu.shared.dashboard,
  topNavMenu.shared.activeCruise,
  {id="monitoring", label="Monitor", href=topNavBasePath & "/app/monitoring.cfm",
    icon="workspace-monitor", active=topNavActive EQ "monitoring"},
  topNavMenu.shared.weather,
  topNavMenu.shared.fuel
];
if (structKeyExists(topNavHelpSections, topNavHelpPage)) {
  arrayAppend(topNavMenu.workspace, {
    id="context-help", label="Help for this page", icon="help", cssClass="fpw-context-help",
    href=topNavMenu.shared.manual.href & "##" & topNavHelpSections[topNavHelpPage], active=false
  });
}
</cfscript>

<cfoutput>
  <header class="fpw-site-header fpw-nav-v2<cfif topNavPublicPrimary> fpw-site-header--public-primary</cfif><cfif topNavIsLoggedIn> fpw-site-header--logged-in</cfif><cfif topNavShowAppSubnav> fpw-site-header--app</cfif>" role="banner" data-fpw-nav>
    <cfif topNavMenu.launch.visible>
      <div class="fpw-launch-strip">
        <div class="fpw-launch-inner">
          <span class="fpw-launch-icon" aria-hidden="true">#renderFpwNavIcon("launch", "fpw-launch-svg")#</span>
          <cfif topNavCreditModelEnabled>
            <span class="fpw-launch-copy"><strong>Free Membership</strong> &mdash; Full planning and Basic sending included <span aria-hidden="true">&bull;</span> First complete Premium trip included for new members</span>
          <cfelse>
            <span class="fpw-launch-copy"><strong>FloatPlanWizard</strong> &mdash; Plan routes, create float plans, and organize trip details <span aria-hidden="true">&bull;</span> No Credit Card Required</span>
          </cfif>
          <a class="fpw-launch-link" href="#topNavMenu.launch.href#">#topNavMenu.launch.label# <span aria-hidden="true">&rarr;</span></a>
        </div>
      </div>
    </cfif>

    <div class="fpw-nav-shell">
      <div class="fpw-nav-inner">
        <a class="fpw-brand" href="#topNavMenu.brand.href#" aria-label="#topNavMenu.brand.ariaLabel#">
          <cfif topNavPublicPrimary>
            <span class="fpw-home-wordmark">
              <svg width="27" height="27" viewBox="0 0 27 27" aria-hidden="true" focusable="false">
                <ellipse cx="13.2" cy="13.4" rx="7.8" ry="7.9" fill="none" stroke="currentColor" stroke-width="1.25"/>
                <path fill="currentColor" d="M13.2 0 14.8 11.9 27 13.4 15.2 14.9 13.2 27 12.1 14.9 0 13.7 11.9 11.7Z"/>
              </svg>
              <span>#topNavMenu.brand.label#</span>
            </span>
          <cfelse>
            <span class="fpw-brand__mark" aria-hidden="true">
              #renderFpwNavIcon("brand-wheel", "fpw-helm-icon")#
            </span>

            <span class="fpw-brand__text">
              <span class="fpw-brand__name">#topNavMenu.brand.label#</span>
              <span class="fpw-brand__tagline">Built for serious recreational boaters</span>
            </span>
          </cfif>
        </a>

        <button
          class="fpw-mobile-toggle"
          type="button"
          aria-label="Open menu"
          aria-controls="fpwPrimaryNav"
          aria-expanded="false"
          data-fpw-mobile-toggle>
          <span></span>
          <span></span>
          <span></span>
        </button>

        <div class="fpw-nav-menu" id="fpwPrimaryNav" data-fpw-nav-menu>
          <div class="fpw-mobile-drawer-head">
            <a class="fpw-mobile-brand" href="#topNavMenu.brand.href#" aria-label="#topNavMenu.brand.ariaLabel#">
              <span class="fpw-brand__mark" aria-hidden="true">
                #renderFpwNavIcon("brand-wheel", "fpw-helm-icon")#
              </span>
              <span>#topNavMenu.brand.label#</span>
            </a>
            <button class="fpw-mobile-close" type="button" aria-label="Close menu" data-fpw-mobile-close>&times;</button>
          </div>

          <nav class="fpw-primary-nav<cfif topNavIsLoggedIn> fpw-primary-nav--member</cfif>" aria-label="Primary navigation">
            <cfloop array="#topNavMenu.primary#" index="topNavGroup">
              <cfif structKeyExists(topNavGroup, "visible") AND NOT topNavGroup.visible><cfcontinue></cfif>
              <cfset topNavGroupClass = lCase(topNavGroup.id)>
              <cfset topNavToggleId = "fpw" & topNavGroup.id & "Toggle">
              <cfset topNavPanelId = "fpw" & topNavGroup.id & "Menu">
              <div class="fpw-dropdown fpw-dropdown--#topNavGroupClass#<cfif structKeyExists(topNavGroup, 'helpHook') AND topNavGroup.helpHook> fpw-help-dropdown</cfif>"
                   data-fpw-dropdown<cfif structKeyExists(topNavGroup, "helpHook") AND topNavGroup.helpHook> data-fpw-help-dropdown</cfif>>
                <button class="fpw-nav-link fpw-dropdown-toggle<cfif topNavGroup.active> is-active</cfif>" id="#topNavToggleId#" type="button"
                        aria-expanded="false" aria-controls="#topNavPanelId#" data-fpw-dropdown-toggle>#renderFpwApprovedNavIcon(topNavGroup.icon, "fpw-nav-icon")#<span>#encodeForHTML(topNavGroup.label)#</span><svg class="fpw-chevron" viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path d="m6 9 6 6 6-6"></path></svg></button>
                <div class="fpw-dropdown-menu fpw-#topNavGroupClass#-menu" id="#topNavPanelId#" aria-labelledby="#topNavToggleId#" hidden>
                  <div class="fpw-menu-scroll">
                    <cfif topNavGroup.layout EQ "rows">
                      <div class="fpw-menu-heading">#renderFpwApprovedNavIcon(topNavGroup.headingIcon, "")#<div><h2>#encodeForHTML(topNavGroup.label)#</h2><p>#encodeForHTML(topNavGroup.description)#</p></div></div>
                    <cfelseif topNavGroup.layout EQ "explore">
                      <div class="fpw-explore-grid">
                    <cfelse>
                      <div class="fpw-menu-columns">
                    </cfif>

                    <cfloop array="#topNavGroup.sections#" index="topNavSection">
                      <cfif structKeyExists(topNavSection, "visible") AND NOT topNavSection.visible><cfcontinue></cfif>
                      <cfif topNavGroup.layout NEQ "rows">
                        <section<cfif structKeyExists(topNavSection, "className")> class="#topNavSection.className#"</cfif> aria-labelledby="#topNavSection.id#">
                        <h2 id="#topNavSection.id#"><cfif structKeyExists(topNavSection, "icon")><cfif topNavSection.icon EQ "featured-star"><svg class="fpw-explore-feature-icon" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false"><path d="m12 3 2.7 5.47 6.03.88-4.36 4.25 1.03 6-5.4-2.84-5.4 2.84 1.03-6-4.36-4.25 6.03-.88z"/></svg><cfelse>#renderFpwApprovedNavIcon(topNavSection.icon, "")#</cfif></cfif><cfif structKeyExists(topNavSection, "href")><a class="fpw-resource-section-link" href="#encodeForHTMLAttribute(topNavSection.href)#"#renderFpwPublicNavTracking(topNavSection, topNavIsLoggedIn)#>#encodeForHTML(topNavSection.label)#</a><cfelse>#encodeForHTML(topNavSection.label)#</cfif></h2>
                      </cfif>

                      <cfloop array="#topNavSection.items#" index="topNavItem">
                        <cfif structKeyExists(topNavItem, "visible") AND NOT topNavItem.visible><cfcontinue></cfif>
                        <cfset topNavCurrent = structKeyExists(topNavItem, "active") AND topNavItem.active>
                        <cfif structKeyExists(topNavItem, "kind") AND topNavItem.kind EQ "guideCard">
                          <a class="fpw-guide-menu-card" href="#encodeForHTMLAttribute(topNavItem.href)#"<cfif topNavCurrent> aria-current="page"</cfif>><img
                             src="#encodeForHTMLAttribute(topNavItem.image.src)#" width="#topNavItem.image.width#" height="#topNavItem.image.height#"
                             alt="#encodeForHTMLAttribute(topNavItem.image.alt)#"><span><strong><cfloop from="1" to="#arrayLen(topNavItem.labelLines)#" index="topNavLine"><cfif topNavLine GT 1><br> </cfif>#encodeForHTML(topNavItem.labelLines[topNavLine])#</cfloop></strong><small>#encodeForHTML(topNavItem.description)#</small></span></a>
                        <cfelseif structKeyExists(topNavItem, "kind") AND topNavItem.kind EQ "feature">
                          <img src="#encodeForHTMLAttribute(topNavItem.image.src)#" width="#topNavItem.image.width#" height="#topNavItem.image.height#" alt="#encodeForHTMLAttribute(topNavItem.image.alt)#">
                          <h3>#encodeForHTML(topNavItem.title)#</h3>
                          <p>#encodeForHTML(topNavItem.description)#</p>
                          <a class="fpw-explore-cta" href="#encodeForHTMLAttribute(topNavItem.href)#"<cfif topNavCurrent> aria-current="page"</cfif>><span>#encodeForHTML(topNavItem.label)#</span><span class="fpw-menu-arrow" aria-hidden="true">&rarr;</span></a>
                        <cfelse>
                          <cfset topNavRowIconClass = "fpw-menu-row-icon">
                          <cfif structKeyExists(topNavItem, "tone")>
                            <cfset topNavRowIconClass &= " fpw-icon--" & topNavItem.tone>
                          </cfif>
                          <a class="fpw-menu-row<cfif structKeyExists(topNavItem, 'separator') AND topNavItem.separator> fpw-menu-row--separator</cfif>"
                             href="#encodeForHTMLAttribute(topNavItem.href)#"<cfif topNavCurrent> aria-current="page"</cfif>#renderFpwPublicNavTracking(topNavItem, topNavIsLoggedIn)#>#renderFpwApprovedNavIcon(topNavItem.icon, topNavRowIconClass)#<span><strong>#encodeForHTML(topNavItem.label)#</strong><cfif structKeyExists(topNavItem, "description")><small>#encodeForHTML(topNavItem.description)#</small></cfif></span><span class="fpw-menu-arrow" aria-hidden="true">&rarr;</span></a>
                        </cfif>
                      </cfloop>
                      <cfif topNavGroup.layout NEQ "rows"></section></cfif>
                    </cfloop>
                    <cfif topNavGroup.layout NEQ "rows"></div></cfif>
                  </div>
                </div>
              </div>
            </cfloop>
          </nav>

          <div class="fpw-nav-actions">
            <cfloop array="#topNavMenu.actions#" index="topNavAction">
              <cfif NOT structKeyExists(topNavAction, "visible") OR topNavAction.visible>
                <cfif structKeyExists(topNavAction, "children")>
                  <div class="fpw-dropdown fpw-account-dropdown" data-fpw-dropdown>
                    <button class="fpw-nav-link fpw-dropdown-toggle<cfif topNavAction.active> is-active</cfif>" type="button" aria-expanded="false" aria-controls="#topNavAction.panelId#" data-fpw-dropdown-toggle>
                      #renderFpwApprovedNavIcon(topNavAction.icon, "fpw-nav-icon")#
                      <span class="fpw-member-identity" data-fpw-member-identity data-fpw-member-email="#encodeForHTMLAttribute(topNavEmail)#" data-clarity-mask="True">#encodeForHTML(topNavAction.label)#</span>
                      <svg class="fpw-chevron" viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path d="m6 9 6 6 6-6"></path></svg>
                    </button>
                    <div class="fpw-dropdown-menu fpw-dropdown-menu-right" id="#topNavAction.panelId#" hidden><div class="fpw-menu-scroll">
                      <cfloop array="#topNavAction.children#" index="topNavAccountItem">
                        <cfif structKeyExists(topNavAccountItem, "visible") AND NOT topNavAccountItem.visible><cfcontinue></cfif>
                        <a href="#topNavAccountItem.href#"<cfif structKeyExists(topNavAccountItem, "logout") AND topNavAccountItem.logout> data-fpw-member-logout</cfif>>
                          #renderFpwActionIcon(topNavAccountItem.icon, "fpw-dropdown-icon")#
                          <span><strong>#encodeForHTML(topNavAccountItem.label)#</strong><small>#encodeForHTML(topNavAccountItem.description)#</small></span>
                        </a>
                      </cfloop>
                    </div></div>
                  </div>
                <cfelse>
                  <a class="#topNavAction.cssClass#<cfif structKeyExists(topNavAction, 'active') AND topNavAction.active> is-active</cfif>" href="#topNavAction.href#"<cfif structKeyExists(topNavAction, "active") AND topNavAction.active> aria-current="page"</cfif><cfif structKeyExists(topNavAction, "logout") AND topNavAction.logout> data-fpw-member-logout</cfif><cfif structKeyExists(topNavAction, "authIntent")> data-fpw-auth-intent="#topNavAction.authIntent#" data-fpw-auth-source-page="top_nav" data-fpw-auth-section="top_nav" data-fpw-auth-cta-type="account" data-fpw-auth-label="#topNavAction.authLabel#"</cfif>><cfif structKeyExists(topNavAction, "textOnly") AND topNavAction.textOnly>#encodeForHTML(topNavAction.label)#<cfelse>
                    <cfif structKeyExists(topNavAction, "icon")><cfif structKeyExists(topNavAction, "approvedIcon") AND topNavAction.approvedIcon>#renderFpwApprovedNavIcon(topNavAction.icon, "fpw-nav-icon")#<cfelse>#renderFpwActionIcon(topNavAction.icon, "fpw-nav-icon")#</cfif></cfif>
                    <span>#encodeForHTML(topNavAction.label)#</span>
                    <cfif structKeyExists(topNavAction, "arrow") AND topNavAction.arrow><span class="fpw-cta-arrow" aria-hidden="true">&rarr;</span></cfif>
                  </cfif></a>
                </cfif>
              </cfif>
            </cfloop>
          </div>
        </div>
      </div>
    </div>

    <div class="fpw-mobile-backdrop" data-fpw-mobile-backdrop hidden></div>

    <cfif topNavShowAppSubnav>
      <nav class="fpw-app-subnav" aria-label="Member workspace navigation">
        <div class="fpw-app-subnav-inner">
          <cfloop array="#topNavMenu.workspace#" index="topNavWorkspaceItem">
            <cfif structKeyExists(topNavWorkspaceItem, "visible") AND NOT topNavWorkspaceItem.visible><cfcontinue></cfif>
            <a class="fpw-app-link<cfif structKeyExists(topNavWorkspaceItem, 'cssClass')> #topNavWorkspaceItem.cssClass#</cfif><cfif topNavWorkspaceItem.active> is-active</cfif>" href="#topNavWorkspaceItem.href#"<cfif topNavWorkspaceItem.active> aria-current="page"</cfif>>
              #renderFpwActionIcon(topNavWorkspaceItem.icon, "fpw-subnav-icon")#<span>#encodeForHTML(topNavWorkspaceItem.label)#</span>
            </a>
          </cfloop>
        </div>
      </nav>
    </cfif>
  </header>


  <script src="#topNavBasePath#/assets/js/top-nav.js?v=20261128-navigation"
          data-fpw-base="#encodeForHTMLAttribute(topNavBasePath)#"
          data-fpw-mobile-placement="#encodeForHTMLAttribute(serializeJSON(topNavMenu.guestPlacement.mobile))#"
          data-fpw-home-placement="#encodeForHTMLAttribute(serializeJSON(topNavMenu.guestPlacement.desktopHome))#"
          data-fpw-inner-placement="#encodeForHTMLAttribute(serializeJSON(topNavMenu.guestPlacement.desktopInner))#"></script>

  <script>
    window.FPW_BASE = "#JSStringFormat(topNavBasePath)#";
    window.FPW_API_BASE = "#JSStringFormat(topNavBasePath)#/api/v1";
  </script>
  <cfif NOT structKeyExists(request, "fpwApiScriptRendered")>
    <cfset request.fpwApiScriptRendered = true>
    <script src="#topNavBasePath#/assets/js/app/api.js?v=20261001-unified-auth"></script>
  </cfif>
  <cfif NOT structKeyExists(request, "fpwAuthScriptRendered")>
    <cfset request.fpwAuthScriptRendered = true>
    <script src="#topNavBasePath#/assets/js/app/auth.js?v=20261115-bahamas-full-rollback"></script>
  </cfif>
  <cfif NOT topNavIsLoggedIn>
    <script src="#topNavBasePath#/assets/js/app/core.js?v=20261001-unified-auth"></script>
  </cfif>
</cfoutput>
<cfinclude template="../partials/fpw-auth-modal.cfm">
<cfif topNavShowAppSubnav AND NOT reFindNoCase("/app/fuel-calculator\.cfm$", topNavRequestPath)>
  <cfinclude template="../partials/help-drawer.cfm">
</cfif>
