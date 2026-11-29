const { test, expect } = require("@playwright/test");

const base = process.env.FPW_BASE_URL || "http://localhost:8500/fpw";

// These checks exercise the real shell without a trip invitation or member account.
async function openMapShell(page) {
  const response = await page.goto(base + "/app/follow-full-map.cfm", { waitUntil: "domcontentloaded" });
  expect(response.status()).toBe(200);
  await expect(page.locator("#followFullMapTitle")).toHaveText("Unable to load map");
}

function mapGeometry(page) {
  return page.evaluate(() => {
    function bounds(selector) {
      return document.querySelector(selector).getBoundingClientRect().toJSON();
    }
    const range = document.createRange();
    range.selectNodeContents(document.querySelector("#followFullMapSubtitle"));
    return {
      shell: bounds(".follow-full-map-shell"),
      stage: bounds(".follow-full-map-stage"),
      track: bounds(".follow-full-map-header > div"),
      subtitleLines: Array.from(range.getClientRects(), rect => rect.toJSON()),
      close: bounds("#closeFullMapBtn"),
      back: bounds("#backToFollowPageLink"),
      viewport: document.documentElement.clientWidth,
      documentWidth: document.scrollingElement.scrollWidth
    };
  });
}

function expectFullWidth(boxes) {
  expect(Math.abs(boxes.shell.left)).toBeLessThanOrEqual(1);
  expect(Math.abs(boxes.shell.width - boxes.viewport)).toBeLessThanOrEqual(1);
  expect(boxes.documentWidth).toBeLessThanOrEqual(boxes.viewport + 1);
}

test("full map shell keeps its header text and controls clear at phone widths", async ({ page }) => {
  await openMapShell(page);
  for (const [width, height] of [[320, 568], [390, 844], [430, 932]]) {
    await page.setViewportSize({ width, height });
    const boxes = await mapGeometry(page);
    expectFullWidth(boxes);
    expect(boxes.stage.left).toBe(14);
    expect(boxes.close.top).toBe(14);
    expect(boxes.back.top).toBeGreaterThan(boxes.close.bottom);
    expect(boxes.track.width).toBeGreaterThan(0);
    expect(boxes.subtitleLines.length).toBeGreaterThan(0);
    for (const control of [boxes.close, boxes.back]) {
      expect(boxes.track.right, "text track at " + width).toBeLessThanOrEqual(control.left);
      for (const line of boxes.subtitleLines) {
        if (line.top < control.bottom && line.bottom > control.top) {
          expect(line.right, "subtitle at " + width).toBeLessThanOrEqual(control.left);
        }
      }
    }
  }

  await page.setViewportSize({ width: 1440, height: 900 });
  const desktop = await mapGeometry(page);
  expectFullWidth(desktop);
  expect(desktop.stage.left).toBe(18);
  expect(desktop.close.top).toBe(18);
  expect(desktop.viewport - desktop.close.right).toBe(18);
});

test("map shell and focus rings clear simulated portrait and landscape cutouts", async ({ page, browserName }) => {
  test.skip(browserName !== "chromium", "Safe-area overrides use Chromium DevTools Protocol.");
  const cdp = await page.context().newCDPSession(page);
  await openMapShell(page);
  const cases = [
    { width: 390, height: 844, insets: { top: 47, right: 0, bottom: 34, left: 0 } },
    { width: 844, height: 390, insets: { top: 0, right: 47, bottom: 21, left: 47 } }
  ];
  for (const { width, height, insets } of cases) {
    await page.setViewportSize({ width, height });
    await cdp.send("Emulation.setSafeAreaInsetsOverride", { insets });
    const boxes = await mapGeometry(page);
    expectFullWidth(boxes);
    expect(boxes.stage.left).toBeGreaterThanOrEqual(insets.left);
    expect(boxes.stage.right).toBeLessThanOrEqual(boxes.viewport - insets.right);
    for (const control of [boxes.close, boxes.back]) {
      // The buttons draw a 2px outline with a 2px offset.
      expect(control.top - 4).toBeGreaterThanOrEqual(insets.top);
      expect(control.right + 4).toBeLessThanOrEqual(boxes.viewport - insets.right);
    }
  }
});
