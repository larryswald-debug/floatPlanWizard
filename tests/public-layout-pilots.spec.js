const { test, expect } = require("@playwright/test");

const base = process.env.FPW_BASE_URL || "http://localhost:8500/fpw";
const viewports = [
  // Width, height, approved outer cap. A fluid frame uses the available parent width.
  [320, 568, Infinity], [390, 844, Infinity], [430, 932, Infinity],
  [575, 900, Infinity], [576, 900, 540], [767, 1024, 540], [768, 1024, 720],
  [991, 900, 720], [992, 900, 960], [1024, 768, 960],
  [1199, 900, 960], [1200, 900, 1140], [1280, 800, 1140], [1366, 768, 1140],
  [1399, 900, 1140], [1400, 900, 1320], [1440, 900, 1320],
  [1920, 1080, 1320], [2560, 1440, 1320]
];

function near(actual, expected, label) {
  expect(Math.abs(actual - expected), label).toBeLessThanOrEqual(1);
}

const pilots = [
  { mode: "public", path: "/great-loop/locks/aberdeen-lock-and-dam/", frames: [".fpw-lock-compact-hero", ".fpw-lock-detail-preview"] },
  { mode: "reading", path: "/boating-guides/bahamas/", frames: [".bh-shell"] }
];

for (const pilot of pilots) {
  test("approved " + pilot.mode + " frame fits its tier and inset", async ({ page }) => {
    const response = await page.goto(base + pilot.path, { waitUntil: "domcontentloaded" });
    expect(response.status()).toBe(200);
    await expect(page.locator("body")).toHaveAttribute("data-fpw-layout", pilot.mode);
    await expect(page.locator("[data-fpw-frame]")).toHaveCount(pilot.frames.length);
    for (const [width, height, cap] of viewports) {
      await page.setViewportSize({ width, height });
      const geometry = await page.evaluate(selectors => {
        const root = document.documentElement;
        return {
          available: root.clientWidth,
          documentWidth: document.scrollingElement.scrollWidth,
          frames: selectors.map(selector => {
            const node = document.querySelector(selector);
            const rect = node.getBoundingClientRect();
            const style = getComputedStyle(node);
            return { selector, marked: node.hasAttribute("data-fpw-frame"), x: rect.x,
              width: rect.width, boxSizing: style.boxSizing,
              leftInset: parseFloat(style.paddingLeft), rightInset: parseFloat(style.paddingRight) };
          })
        };
      }, pilot.frames);
      const targetWidth = Math.min(cap, geometry.available);
      const inset = width < 992 ? 16 : 24;
      expect(geometry.documentWidth, "page overflow at " + width).toBeLessThanOrEqual(geometry.available + 1);
      for (const frame of geometry.frames) {
        const label = width + "px " + frame.selector;
        expect(frame.marked, label).toBe(true);
        expect(frame.boxSizing, label).toBe("border-box");
        near(frame.x, (geometry.available - targetWidth) / 2, label + " left edge");
        near(frame.width, targetWidth, label + " width");
        near(frame.leftInset, inset, label + " left inset");
        near(frame.rightInset, inset, label + " right inset");
      }
      if (pilot.mode === "reading") {
        const section = page.locator("#regions");
        const track = await section.evaluate(node => {
          const style = getComputedStyle(node);
          return node.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight);
        });
        const expectedProse = Math.min(800, track);
        const title = await section.locator("#regions-title").boundingBox();
        const prose = await section.locator(":scope > p").first().boundingBox();
        near(prose.width, expectedProse, "prose width at " + width);
        near(title.x, prose.x, "heading alignment at " + width);
        near(prose.x, (geometry.available - expectedProse) / 2, "prose alignment at " + width);
        const hero = await page.locator(".bh-guide-hero").boundingBox();
        near(hero.x, 0, "hero left edge at " + width);
        near(hero.width, geometry.available, "hero spans viewport at " + width);
      }
    }
  });
}

const legacyPages = [
  { path: "/great-loop/locks/", selector: ".fpw-lock-shell" },
  { path: "/boating-guides/bahamas/itineraries/fort-lauderdale-bimini/", selector: ".bh-shell" }
];

for (const control of legacyPages) {
  test("unmigrated shared-template control at " + control.path, async ({ page }) => {
    const response = await page.goto(base + control.path, { waitUntil: "domcontentloaded" });
    expect(response.status()).toBe(200);
    await expect(page.locator("[data-fpw-layout], [data-fpw-frame]")).toHaveCount(0);
    await page.setViewportSize({ width: 390, height: 844 });
    const oldFrame = await page.locator(control.selector).boundingBox();
    near(oldFrame.x, 16, "existing outer gutter");
    near(oldFrame.width, 358, "existing compact width");
  });
}

test("homepage retains the approved compact-to-desktop hero transition", async ({ page }) => {
  const response = await page.goto(base + "/", { waitUntil: "domcontentloaded" });
  expect(response.status()).toBe(200);
  await expect(page.locator("[data-fpw-layout], [data-fpw-frame]")).toHaveCount(0);
  for (const [width, expected] of [[1040, 553.84], [1041, 1041]]) {
    await page.setViewportSize({ width, height: 900 });
    const frame = await page.locator(".home-hero .home-frame").boundingBox();
    near(frame.width, expected, "approved home hero width at " + width);
  }
});
