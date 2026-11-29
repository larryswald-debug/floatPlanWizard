# FloatPlanWizard layout standards

Choose a layout for the task a page supports. A signed-in visitor reading a public guide gets the same content frame as a guest. Authorization controls the available actions. The [page register](layout-pages.csv) identifies the intended category for each existing template. Apply the standard when adding a page or migrating an approved template. Use the [contributor checklist](../CONTRIBUTING.md) to verify the change.

The [state and exception register](layout-exceptions.csv) names the applicable source files, accepted behavior and checks. In the page register, `category` records the approved family and `implementation` records what the template uses today. Three templates use the shared frame. The full map has its own shell. Follow a template’s `state_ids` to find special render states, media and known limitations. Each known limitation applies only to its recorded conditions.

## Choose a frame

| Category | Use it for | Approved implementation |
| --- | --- | --- |
| A · Public | Libraries, calculators, pricing and mixed visual content. Use the public tiers below. | The [Great Loop lock detail](../app/great-loop-lock.cfm) sets `data-fpw-layout="public"` on its body and `data-fpw-frame` on the hero and visible detail section. The lock directory has its own layout. |
| B · Reading | Sustained reading, including guides and legal prose. Use the A outer frame. Center primary prose in its available track up to 800 px. A figure, table or map can use the wider space. | The [Bahamas shared head](../boating-guides/bahamas/_head.cfm) sets `data-fpw-layout="reading"` and designates the frame on the hub. Its [hub template](../boating-guides/bahamas/index.cfm) identifies the prose with `.fpw-reading-column`. Itineraries sharing the head retain their own layout. |
| C · Workspace | Dashboards, administration and multi-panel work. Center the screen frame, filling the available width up to 1600 px. | The [Dashboard](../app/dashboard.cfm) sets `data-fpw-layout="workspace"` on its body and `data-fpw-frame` on its main element. Dialogs and embedded editors size to their available host. |
| D · Interactive | A dedicated full map, full-screen tracking or an active interactive workspace. Fill the usable parent in the intended axes, allowing space for sidebars, controls and safe areas. | The [private Follow full map](../app/follow-full-map.cfm) owns its shell, safe-area padding and control placement locally. The shared sheet also supports an explicit `data-fpw-layout="interactive"` context with an uncapped frame and zero standard inline inset. |
| Registered exception | Focused forms, unsubscribe, print, embeds and approved compositions. | Use the geometry and interaction contract for the specific template or state. Obtain owner approval for an additional exception. |

An outer frame can contain an independent interactive surface. Keep a full-width section background on its band and put the single content inset on the designated frame. Apply existing component padding where its approved composition calls for it.

## Width and spacing

Widths and insets below are CSS pixels. Select the tier from the CSS viewport. The frame width is the smaller of the tier cap and the actual containing block’s available width. A, B and C use a centered border box with the inline padding **inside** the selected width.

| Viewport | A/B frame cap | A/B/C inset per side |
| --- | ---: | ---: |
| Below 576 | Available width | 16 |
| 576 to below 768 | 540 | 16 |
| 768 to below 992 | 720 | 16 |
| 992 to below 1200 | 960 | 24 |
| 1200 to below 1400 | 1140 | 24 |
| 1400 and above | 1320 | 24 |

For a 1440 px parent with no reserved scrollbar, the 1320 px A/B frame starts at x=60. Its content runs from x=84 to 1356. The C frame fills the same parent and its content runs from x=24 to 1416. At 390 px both content areas run from x=16 to 374. In B, the prose maximum applies to the space left after borders, padding, sidebars and gaps.

| Measurement | Below 992 px | From 992 px | Token |
| --- | ---: | ---: | --- |
| Horizontal page padding | 16 | 24 | `--fpw-layout-inset` |
| Space below navigation | 24 | 32 | `--fpw-layout-after-nav` |
| Between major public sections | 48 | 80 | `--fpw-layout-public-section-gap` |
| Between workspace sections | 24 | 32 | `--fpw-layout-workspace-section-gap` |
| Card padding | 16 | 24 | `--fpw-layout-card-padding` |
| Between cards | 16 | 24 | `--fpw-layout-card-gap` |
| Between form fields | 16 | 16 | `--fpw-layout-field-gap` |
| Before footer | 40 | 64 | `--fpw-layout-before-footer` |

Give each gap one owner. Measure navigation spacing below the last relevant in-flow row. Check sticky-header clearance independently when a link moves focus or scrolls to a heading. The spacing tokens are available for participating boxes. Existing heroes, forms and cards retain their approved internal spacing until included in a migration.

## Apply the shared styles

The screen-only contract is in [layout.css](../assets/css/layout.css). Place the layout marker on the owning root and `data-fpw-frame` on the descendant element that supplies the content edges. A designated frame consumes `--fpw-layout-max` and `--fpw-layout-inset` from its nearest layout context. A reading body supplies `--fpw-reading-max`. Use `min-width: 0` on a shrinking grid or flex track when intrinsic content would otherwise widen it.

Check stylesheet order on the actual route. The [shared header include](../includes/header_styles.cfm) loads Bootstrap, app.css, layout.css and top-nav.css in that order. Some public templates load their own heads and later page styles. Existing unmarked pages can use legacy 1200, 1320, 860 or 680 px caps and exterior gutters. Scope a migration to its designated frames so sibling pages using the same stylesheet keep their measured geometry.

## Navigation, footers and special surfaces

- **Public lock details and Bahamas hub.** Through 1040 px, align the brand and menu toggle with the padded content edges. The existing desktop header resumes at 1041 px to accommodate both guest and member controls. Align the public footer’s brand row, six link groups and notices to the inner A/B edges at every width. Preserve all 23 link destinations and the 1/2, 2/3 and 3/6 column transitions at 350/351, 680/681 and 1090/1091 px.
- **Dashboard.** Align the main navigation, workspace links and content inside the dark footer card to the workspace’s padded edges. The card’s 1 px border contributes to its inset. The compact workspace link strip can scroll to its final action. For both approved footer types the background spans the available page width, including when a scrollbar takes space.
- **Homepage.** Use the approved homepage as a visual control. Its proportional hero, adventure cards, closing CTA, header and light footer have independent widths. Check both sides of 1040/1041 px and obtain separate owner approval for a visible change. [Homepage stylesheet](../assets/css/fpw-homepage.css)
- **Focused forms and outputs.** Preserve each auth form’s shell, field width, message wrapping and keyboard order. The unsubscribe page uses a 720 px content maximum plus 16 px padding per side. Print media owns the printable area. Size embedded PDF and email frames to their hosts and verify the rendered content inside them. [Unsubscribe template](../unsubscribe.cfm)
- **Wide controls.** Contain a table or results breakdown in a labelled region that can scroll by keyboard and touch. Check reachability of the last column while the document stays still. A dedicated map can pan inside its own canvas. Verify its Back or Close control, zoom controls, sidebar and safe-area clearance after resizing. [Alternate Fuel Calculator regression](../tests/alternate-fuel-navigation.spec.js) · [Private full-map regression](../tests/follow-full-map-layout.spec.js)

## Acceptance

Measure the intended frame’s border box, parent content area and visible control edges after the correct page state and fonts have loaded. Allow 1 CSS px absolute tolerance per geometry measurement. Document overflow can exceed the usable width by at most 1 px attributable to rounding. Test keyboard focus, hit targets and labels independently of document width. Carry a baseline finding under its named route, role, state and viewport. A new clipped control or changed visual requires review.

Use these ten CSS-pixel viewports with the matching role and render state.

| Phone | Tablet | Desktop |
| --- | --- | --- |
| 320 × 568 | 768 × 1024 | 1280 × 800 |
| 390 × 844 | 1024 × 768 | 1366 × 768 |
| 430 × 932 | | 1440 × 900 |
| | | 1920 × 1080 |
| | | 2560 × 1440 |

For changes to A/B geometry, check 575/576, 767/768, 991/992, 1199/1200 and 1399/1400 px. For the C inset and cap, check 991/992 and 1599/1600/1601 px. Keep height fixed within a boundary comparison. Check the ordinary Follow sidebar at 980/981 px and the Dashboard navigation transition at 1050/1051 px when affected.

Primary review sizes are 390 × 844 and 1440 × 900. Compare visual controls in the same engine, at the same scale, media, scroll position and content state. Preserve the before/after evidence and remove private link parameters and account identifiers from review artifacts. [Contributor checklist](../CONTRIBUTING.md)
