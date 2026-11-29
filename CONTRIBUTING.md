# Contributing layout changes

Start with the **physical CFML or HTML template** that renders the route. Look up its registered layout, access and exceptions before choosing its frame. A public guide keeps its public frame when a member visits. A generated detail route shares the contract of its rendering template. [Layout standards](docs/layout-standards.md) · [Page register](docs/layout-pages.csv)

Run `python3 scripts/check-layout-register.py` from the checkout after editing either CSV. It checks the catalogued source paths, layout values and references to the [state and exception register](docs/layout-exceptions.csv). Review template coverage when adding a route or a new rendering mode.

## Contributor checklist

- [ ] Trace the route through its access checks, includes and stylesheets. Identify the element that controls the visible width and the parent that supplies its available space. Record the current result at the affected sizes before editing.
- [ ] For a new page, select the approved category and reuse the appropriate frame or existing exception. For a change to a registered page, identify the affected screen, component or print state. For a new exception, record the route, owning template and selector, reason, width or fill policy, insets, accessibility expectations, regression case and review trigger. Obtain owner approval before adopting it.
- [ ] Update the register for a new or reclassified template. For a shared renderer or stylesheet, include a second generated record or an unchanged sibling as applicable. Add a regression assertion if the existing cases would miss the change.
- [ ] Verify the actual route, role, heading and state. Use separate local sessions for anonymous and signed-in public views and clean disposable fixtures for protected screens. Check the working page even if a redirect or an error also returns HTML.
- [ ] Check the affected family at all ten standard viewports in Chromium. In Firefox and WebKit, check mobile, the affected transition and desktop. For a sitewide regression review, repeat all ten sizes in all three engines as in LAYOUT-07. Test both sides of each changed breakpoint at equal heights. Measure the frame and its *content* edges independently, and check the visible navigation controls, footer and local scroll regions that the change touches. Use the tolerances and exceptions in the standards.
- [ ] Follow the changed workflow with keyboard and pointer. Check focus visibility and return, sticky-anchor arrival, reflow at 320 CSS px and zoom where applicable. On an interactive map or scrollable table, reach the last required control or column and confirm the document stays in place.
- [ ] Attach the route, engine/version, viewport, role/state, comparison source and result to the review. Capture the affected family at 390, 768, 1440 and 1920 px for a visual change. Record visible differences and uncovered device or accessibility checks. Keep credentials and private trip links out of shared evidence. Confirm fixture cleanup.

## Run the regression checks

Run these examples from the FPW checkout with the local ColdFusion application available at `http://localhost:8500/fpw`. They use the installed Playwright CLI and its browser binaries. For MCPCFC sessions, start source and runtime discovery with MCPCFC and browser verification with the registered Playwright tool. The command-line examples require a Node-capable runner.

The public pilot spec checks both marked frames, their tiers and insets, the Bahamas reading column, two unchanged sibling routes and the approved homepage transition. The dedicated map spec opens the unavailable full-map shell and checks its phone/desktop controls. Its simulated safe-area check uses Chromium DevTools Protocol.

```sh
./node_modules/.bin/playwright test \
  tests/public-layout-pilots.spec.js tests/follow-full-map-layout.spec.js \
  --browser=chromium --workers=1
```

Run the public frame and footer geometry cases in all three engines. The footer cases compare each of the three actual rows with the page’s inner content edges at all ten widths.

```sh
./node_modules/.bin/playwright test \
  tests/public-layout-pilots.spec.js tests/shared-footer-responsive.spec.js \
  --grep 'approved (public|reading) frame fits its tier and inset|the public footer aligns with the content' \
  --browser=all --workers=1
```

For the authenticated workspace check, open `http://localhost:8500/fpw/app/dashboard.cfm` in a disposable local member session. Finish or dismiss Welcome and close any open drawer or dialog. Use MCPCFC `readFPWRepoFile` to read the complete [Dashboard frame check](tests/layout/dashboard-frame.js). In the registered Playwright tool, pass the returned file content as `code` to `browser_run_code_unsafe` on the signed-in page. This also works when Playwright’s file-access root is the Companion checkout. Run it against the affected member roles and engines. The check restores the original viewport and returns measurements at ten standard viewports and seven additional widths around the inset, navigation and workspace cap transitions. It checks the 1600 px workspace cap, document overflow and the left and right edges of the actual primary controls, workspace strip and member footer content. Clean up the disposable fixture after the run.

Choose additional checks for the changed workflow.

| Affected area | Checks |
| --- | --- |
| Public navigation, footers and entry forms | Exercise guest and signed-in menus, verify the 23 public footer destinations, and test actual hash arrivals and compact keyboard behavior. [Menu](tests/shared-mobile-nav-responsive.spec.js) · [Footer](tests/shared-footer-responsive.spec.js) · [Anchors](tests/navigation-anchor-arrival.spec.js) · [Entry forms](tests/navigation-exceptions.spec.js) |
| Public guides and calculators | Verify published list/detail identity and link behavior, or exercise a known calculation, validation, reset and local table scrolling. [Library details](tests/great-loop-library-detail.spec.js) · [Friendly fuel](tests/boat-fuel-range.spec.js) · [Alternate fuel](tests/alternate-fuel-navigation.spec.js) · [Boat cost](tests/boat-cost.spec.js) |
| Dashboard and member footer | Use a disposable Free or temporarily entitled Premium session as appropriate. Compare the Dashboard frame’s padded edges with the actual primary controls, workspace strip and visible content inside the bordered footer. Exercise Welcome, returning and populated editor states when affected. |
| Private Trip/Follow and admin | Use an eligible local fixture for the actual captain or recipient renderer. Verify ordinary, map, terminal and unavailable states as applicable. On admin screens exercise table access or map controls with a disposable administrator. Review the selected test’s setup before running it. The Active Cruise suite can save and send disposable plans. [Active Cruise](tests/active-cruise-responsive.spec.js) · [Trip preview](tests/trip-preview.spec.js) · [Full-map shell](tests/follow-full-map-layout.spec.js) |

For print or embedded output, verify screen-chrome suppression, host and content bounds, and the actual output type. For device-specific acceptance, record physical Safari/iOS or assistive-technology results separately from desktop WebKit and browser emulation.
