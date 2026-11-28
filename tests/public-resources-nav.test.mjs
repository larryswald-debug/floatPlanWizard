import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const repositoryRoot = fileURLToPath(new URL("../", import.meta.url));
const read = (relativePath) => readFileSync(path.join(repositoryRoot, relativePath), "utf8");
const topNav = read("includes/top_nav.cfm");
const topNavJs = read("assets/js/top-nav.js");
const topNavCss = read("assets/css/top-nav.css");
const footer = read("includes/public_footer.cfm");
const homepage = read("partials/fpw-conversion-landing.cfm");
const homepageCss = read("assets/css/fpw-conversion-landing.css");
const webConfig = read("web.config");
const stylesheetHosts = [
  "about.cfm", "app/active-cruise.cfm", "app/fuel-calculator.cfm", "app/great-loop-anchorage.cfm",
  "app/great-loop-anchorages.cfm", "app/great-loop-lock.cfm", "app/great-loop-locks.cfm",
  "app/great-loop-port.cfm", "app/great-loop-ports.cfm",
  "boat-fuel-calculator/boat-fuel-calculator.cfm", "boat-loan-calculator/index.cfm",
  "boating-guides/index.cfm", "boating-guides/bahamas/_head.cfm", "boating-guides/chesapeake-bay/index.cfm",
  "common-boating-emergencies.cfm", "faq/index.cfm", "fpw_great_loop_clockwise/index.cfm", "great-loop-bridge.cfm",
  "great-loop/bridges.cfm", "great-loop/trip-planning/index.cfm", "how-it-works.cfm",
  "includes/header_styles.cfm", "index.cfm", "shore-contact-overdue-boater.cfm",
  "solo-boating-safety-guide.cfm", "why-use-a-float-plan.cfm"
];

function count(source, pattern) {
  return [...source.matchAll(pattern)].length;
}

test("one shared navigation contains the approved categories in order", () => {
  const groupIds = [...topNav.matchAll(/id="(Plan|Explore|Learn|Tools|Help)", label=/g)].map(match => match[1]);
  assert.deepEqual(groupIds, ["Plan", "Explore", "Learn", "Tools", "Help"]);
  assert.equal(count(topNav, /<cfloop array="#topNavMenu\.primary#" index="topNavGroup">/g), 1);
  assert.match(topNav, /topNavGroupClass = lCase\(topNavGroup\.id\)/);
  assert.equal(count(topNav, /class="fpw-dropdown fpw-dropdown--#topNavGroupClass#/g), 1);
  assert.match(topNav, /id="fpwPrimaryNav"/);
  assert.match(topNav, /data-fpw-nav-menu/);
  assert.doesNotMatch(topNav, /fpwResourcesMenu|fpw-dropdown--resources/);
  assert.doesNotMatch(topNav, /class="[^"]*\bsearch-trigger\b/);
});

test("the authenticated subnav, account, privacy, and logout contracts remain intact", () => {
  const workspace = topNav.match(/topNavMenu\.workspace\s*=\s*\[([\s\S]*?)\];/)?.[1];
  assert.ok(workspace, "workspace definitions must exist");
  const orderedItems = [...workspace.matchAll(/topNavMenu\.shared\.(\w+)|\{id="([^"]+)"/g)]
    .map(match => match[1] || match[2]);
  assert.deepEqual(orderedItems, ["dashboard", "activeCruise", "monitoring", "weather", "fuel"]);
  for (const [key, label] of [["dashboard", "Dashboard"], ["activeCruise", "Active Cruise"],
    ["weather", "Weather"], ["fuel", "Fuel Calculator"]]) {
    assert.match(topNav, new RegExp(key + ' = \\{id="[^"]+", label="' + label + '"'));
  }
  assert.match(workspace, /id="monitoring", label="Monitor"/);
  const start = topNav.indexOf('<nav class="fpw-app-subnav"');
  const subnav = topNav.slice(start, topNav.indexOf("</nav>", start));
  assert.ok(start > -1);
  assert.match(subnav, /<cfloop array="#topNavMenu\.workspace#" index="topNavWorkspaceItem">/);
  assert.match(subnav, /#encodeForHTML\(topNavWorkspaceItem\.label\)#<\/span>/);
  for (const attribute of ["data-fpw-member-identity", "data-fpw-member-email", 'data-clarity-mask="True"', "data-fpw-member-logout"]) {
    assert.ok(topNav.includes(attribute), attribute + " must remain");
  }
  assert.match(topNav, /id="profile", label="My Account", href=topNavBasePath & "\/app\/account\.cfm"/);
  assert.match(topNav, /topNavIsLoggedIn/);
  assert.match(topNav, /fpw-context-help/);
  assert.match(topNav, /fpw-auth-modal\.cfm/);
});

test("approved menus retain real route, guide, and documentation destinations", () => {
  for (const route of [
    "/app/active-cruise.cfm",
    "/boating-guides/", "/boating-guides/chesapeake-bay/", "/great-loop/trip-planning/",
    "/great-loop/ports/", "/great-loop/anchorages/", "/great-loop/bridges/", "/great-loop/locks/",
    "/fpw_great_loop_clockwise/", "/solo-boating-safety-guide/",
    "/shore-contact-overdue-boater/", "/common-boating-emergencies/", "/why-use-a-float-plan/",
    "/boat-fuel-calculator/", "/boat-loan-calculator/", "/app/weather.cfm",
    "/app/user-manual.cfm", "/faq/"
  ]) assert.ok(topNav.includes(route), "Missing approved destination: " + route);
  assert.match(topNav, /dashboard = \{id="dashboard", label="Dashboard", href=topNavBasePath & "\/app\/dashboard\.cfm"/);
  assert.match(topNav, /topNavMenu\.shared\.contact = \{href=topNavBasePath & "\/app\/contact\.cfm"/);
  for (const [destination, suffix] of [
    ["dashboard", "?recoveryAction=planner"], ["dashboard", "?recoveryAction=routes"],
    ["dashboard", "?recoveryAction=plans"], ["contact", "?mode=support##contactForm"],
    ["contact", "?mode=feedback##contactForm"]
  ]) assert.ok(topNav.includes('href=topNavMenu.shared.' + destination + '.href & "' + suffix + '"'), suffix);
  for (const fragment of ["vesselsPanel", "#follow", "#mileage-override",
    "#12-understand-the-cruise-timeline-time-and-fuel-estimates", "#fpwProductPreview"]) {
    assert.ok(topNav.includes(fragment), "Missing approved anchor: " + fragment);
  }
  for (const label of ["Float Plan Workspace", "How to Follow a Trip", "Great Loop Waterway Legs",
    "Route Timing Guide", "Mileage Override Guide", "Features",
    "Submit a Support Request", "Suggest a Feature"]) assert.ok(topNav.includes(label), label);
  assert.doesNotMatch(topNav, /href="#"/);
});

test("menu controls have unique panel targets and accessible selected state", () => {
  for (const category of ["Plan", "Explore", "Learn", "Tools", "Help"]) {
    assert.equal(count(topNav, new RegExp('id="' + category + '", label=', "g")), 1);
  }
  assert.match(topNav, /topNavPanelId = "fpw" & topNavGroup\.id & "Menu"/);
  assert.equal(count(topNav, /id="#topNavPanelId#"/g), 1);
  assert.equal(count(topNav, /aria-controls="#topNavPanelId#"/g), 1);
  assert.match(topNav, /aria-current="page"/);
  assert.match(topNav, /aria-expanded="false"/);
  assert.match(topNav, /data-fpw-dropdown-toggle/);
  for (const marker of ["resources-solo-boating-guide", "resources-common-boating-emergencies",
    "resources-shore-contact-guide", "resources-boat-loan-calculator"]) assert.ok(topNav.includes(marker));
});

test("guide analytics remain one-event, non-sensitive, and navigation-independent", () => {
  for (const name of ["public_nav_shore_contact_guide_click", "public_nav_solo_boating_safety_guide_click",
    "public_nav_common_boating_emergencies_click", "public_nav_boating_safety_click"]) {
    assert.equal(count(topNav, new RegExp('event="' + name + '"', "g")), 1);
  }
  assert.match(topNav, /data-fpw-nav-track="' & encodeForHTMLAttribute\(tracking\.event\)/);
  for (const entry of ["topNavSection", "topNavItem"]) {
    assert.ok(topNav.includes("renderFpwPublicNavTracking(" + entry + ", topNavIsLoggedIn)"));
  }
  assert.match(topNav, /data-fpw-nav-track-location="public_header"/);
  assert.match(topNav, /data-fpw-nav-track-menu-group="resources"/);
  assert.match(topNav, /data-fpw-nav-track-auth-state="signed_out"/);
  assert.doesNotMatch(topNav, /public_nav_resources_open/);
  assert.doesNotMatch(topNavJs, /public_nav_resources_open/);
  const tracking = topNavJs.match(/^([ \t]*)function trackPublicNavClick\(link\) \{([\s\S]*?)^\1\}/m)?.[2];
  assert.ok(tracking, "the shared controller must define the tracking handler");
  for (const field of ["source_page", "nav_location", "menu_group", "label", "destination_key", "auth_state"]) {
    assert.ok(tracking.includes(field + ":"), "Missing analytics field: " + field);
  }
  assert.match(tracking, /try \{/);
  assert.match(tracking, /catch \(error\) \{\}/);
  assert.doesNotMatch(tracking, /preventDefault/);
  assert.match(topNavJs, /getAttribute\("data-fpw-nav-bound"\) === "true"\) return/);
  assert.match(topNavJs, /setAttribute\("data-fpw-nav-bound", "true"\)/);
});

test("responsive styles preserve visible focus and explicit hidden-panel containment", () => {
  assert.match(topNavCss, /max-width:\s*1040px/);
  assert.match(topNavJs, /max-width:\s*1040px/);
  assert.match(topNavCss, /focus-visible/);
  assert.match(topNavCss, /prefers-reduced-motion/);
  assert.match(topNavCss, /position:\s*sticky/);
  // Hidden panels must stay hidden even while legacy selectors match focus.
  // Actual click-only behavior is exercised in the browser suite.
  assert.match(topNavCss, /\[hidden\]\s*\{\s*display:\s*none\s*!important;/);
});

test("primary stylesheet hosts and the master nav load the consolidated assets once", () => {
  for (const host of stylesheetHosts) {
    const content = read(host);
    assert.equal(count(content, /top-nav\.css\b/g), 1, host);
    assert.match(content, /top-nav\.css\?v=20261128-navigation"/, host);
    assert.doesNotMatch(content, /explore-menu\.css|assets\/js\/top-nav\.js/, host);
  }
  assert.doesNotMatch(topNav, /explore-menu\.css|function trackPublicNavClick\(/);
  assert.equal(count(topNav, /assets\/js\/top-nav\.js/g), 1);
  const script = topNav.match(/<script\b[^>]*src="[^"]*\/assets\/js\/top-nav\.js\?v=20261128-navigation"[^>]*>/)?.[0];
  assert.ok(script, "the master nav must load the versioned controller");
  assert.ok(topNav.includes("</header>") && topNav.indexOf(script) > topNav.indexOf("</header>"));
  assert.doesNotMatch(script, /\s(?:async\b|defer\b|type="module")/);
  for (const setting of ["base", "mobile-placement", "home-placement", "inner-placement"]) {
    assert.ok(script.includes("data-fpw-" + setting + "="), setting);
  }
});

test("footer groups the live Boating Safety destinations without changing the homepage link", () => {
  assert.equal(count(footer, /shore-contact-overdue-boater\//g), 1);
  assert.equal(count(footer, /solo-boating-safety-guide\//g), 2);
  assert.equal(count(footer, /common-boating-emergencies\//g), 1);
  assert.match(
    footer,
    /<section class="fpw-footer__group" aria-labelledby="fpw-footer-safety"[\s\S]*?<a href="#footerBasePath#\/solo-boating-safety-guide\/">Boating Safety<\/a>[\s\S]*?<a href="#footerBasePath#\/solo-boating-safety-guide\/">Solo Boating Safety Guide<\/a>[\s\S]*?<a href="#footerBasePath#\/common-boating-emergencies\/">Common Boating Emergencies<\/a>[\s\S]*?<a href="#footerBasePath#\/shore-contact-overdue-boater\/">Shore Contact \/ Overdue Boater Guide<\/a>/
  );
  assert.equal(count(homepage, /shore-contact-overdue-boater\//g), 1);
  assert.match(homepage, /fpw-audience-safety-note[\s\S]*?Read the Shore Contact Guide/);
  assert.match(homepageCss, /\.fpw-audience-safety-note__link/);
});

test("canonical clean guide routes remain contract-backed", () => {
  assert.match(webConfig, /\^shore-contact-overdue-boater\/\$/);
  assert.match(webConfig, /url="\/shore-contact-overdue-boater\.cfm"/);
  assert.match(webConfig, /\^common-boating-emergencies\/\$/);
  assert.match(webConfig, /url="\/common-boating-emergencies\.cfm"/);
  assert.match(webConfig, /\^why-use-a-float-plan\/\$/);
  assert.match(webConfig, /url="\/why-use-a-float-plan\.cfm"/);
});
