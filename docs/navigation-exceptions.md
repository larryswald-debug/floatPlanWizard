# FPW navigation exceptions

Use this register when changing the shared navigation or checking header counts. Count the rendered `header[data-fpw-nav]` separately from task-specific navigation. A reference to the shared stylesheet in the page head does not establish that the page renders the master header.

## Public primary navigation and workspace navigation

[The master renderer](../includes/top_nav.cfm) owns the primary global navigation and the optional contextual workspace row. The approved homepage wordmark and primary styles also apply to supported public inner pages when the approved homepage is active. Presentation follows the physical page entry, including directory dispatchers for friendly URLs. Account state selects menu contents. The brand retains its page-specific destination.

Every eligible public primary row uses the homepage’s inner width and horizontal alignment at each viewport. This includes guides whose content uses a different width under LAYOUT-06. The guide’s content and footer continue to follow their existing layout rules.

Measure `.fpw-nav-shell` against the homepage at the same viewport and authentication state. Use `header[data-fpw-nav]` to measure the full header and determine content clearance. On both public Fuel Calculators, signed-in members have a second row, `.fpw-app-subnav`. Dashboard stays in that row with Active Cruise, Monitor, Weather, Fuel Calculator and Help for this page. The friendly calculator opens its Help drawer. The alternate calculator links to the manual chapter. Guests receive the public primary row alone.

Dashboard, Active Cruise, Completed Trip, Monitor and Weather keep their application primary navigation and workspace navigation. The admin, account-entry and private-view exceptions below retain their existing renderers.

## Administrative pages

[Application.cfc](../Application.cfc) checks the session and administrator entitlement before rendering an admin page. An anonymous visitor gets HTTP 401. A signed-in member without administrative access gets HTTP 403. Neither response includes administrative navigation.

The [Admin Reports switcher](../admin/includes/admin_reports_nav.cfm) owns its 28 ordered tool links and marks the current report with `.is-active`. It is used by 31 canonical UI templates. The 28 switcher-only templates have zero master headers. These three templates render one master header followed by the switcher.

- [Port State Backfill](../admin/port_state_backfill.cfm)
- [Segment Geometry](../admin/segment_geometry.cfm)
- [WPI Port Populate](../admin/wpi_port_populate.cfm)

Application Reload, Great Loop Bridge Edit and the Recovery Center User Manual include the switcher but have no corresponding item to mark active. The monitor timezone diagnostic, scheduler listing, recovery data response and retired scheduler-port-repair endpoint have their own response formats. They are excluded from the 31 UI callers.

## Account entry

[Login](../app/login.cfm), [Join](../app/join.cfm), [Forgot Password](../app/forgot-password.cfm) and [Reset Password](../app/reset-password.cfm) each own one dedicated form and a “FloatPlanWizard home” link to the site root under the configured base path. Each renders zero master headers. The public header’s inline login dialog belongs to the public page that opens it. Preserve the existing continuation through dedicated account-entry links when the visitor starts at a protected destination.

## Private Trip and Follow

| Entry and audience | Master headers | Navigation owned by the view |
| --- | ---: | --- |
| [Active Cruise](../app/active-cruise.cfm), authenticated captain | 1 | Workspace navigation and operational trip controls. The captain’s saved Draft preview adds the two-view switcher and Continue Float Plan. |
| [Completed Trip](../app/completed-trip.cfm), signed-in owner | 1 | Workspace navigation and contextual Help for the completed record. |
| [Follow](../app/follow.cfm), recipient with a private invitation | 0 | The active Trip Page provides its own map and sharing controls. A completed trip opens the read-only completion view. The [directory entry](../follow/index.cfm) delegates to the same renderer. |
| Follow in owner-only Draft preview | 0 | Captain View, Shore Contact View and Continue Float Plan use the same saved Draft. Operational and sharing controls are disabled. |
| [Follow full map](../app/follow-full-map.cfm), recipient | 0 | The active map owns its zoom, Back and Close controls. A completed trip displays the completion message and a return link. |

A Follow shell can return HTTP 200 before it loads trip data. Verify a disposable invitation in a separate anonymous browser context as well as the missing-invitation state. For owner previews, exercise both view switches and both Continue Float Plan links, confirm the saved Draft reopens, and compare trip state before and after viewing.

## Historical routes awaiting owner disposition

The original navigation audit identified an independently reachable calculator at `api/app/fuel-calculator.cfm`, a failing mirror at `assets/app/fuel-calculator.cfm`, and historical includes beneath `api/api_assets`, `assets/admin` and `assets/js`. Production support, traffic and deployment ownership for these paths require owner confirmation before any removal or redirect. The working member Active Cruise V2 entry is `app/active-cruise.cfm`. The standalone `app/active-cruise-v2.cfm` and `nautical-charts/` remain recorded local 404s.
