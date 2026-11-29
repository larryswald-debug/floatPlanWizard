const { test, expect } = require("@playwright/test");

const baseUrl = process.env.FPW_BASE_URL || "http://localhost:8500/fpw";
const representativePages = [
  ["Homepage", "/"],
  ["Solo Guide", "/solo-boating-safety-guide/"],
  ["Shore Contact", "/shore-contact-overdue-boater/"],
  ["Pricing", "/app/pricing.cfm"],
  ["Boat Fuel Calculator", "/boat-fuel-calculator/"],
  ["Great Loop", "/great-loop/locks/"]
];

function collectRuntimeFailures(page) {
  const failures = [];
  page.on("console", (message) => {
    if (message.type() === "error") failures.push(`console: ${message.text()}`);
  });
  page.on("pageerror", (error) => failures.push(`pageerror: ${error.message}`));
  page.on("requestfailed", (request) => {
    const failure = request.failure();
    const errorText = failure ? failure.errorText : "unknown";
    if (!/ERR_ABORTED|cancelled/i.test(errorText)) {
      failures.push(`requestfailed: ${request.url()} (${errorText})`);
    }
  });
  page.on("response", (response) => {
    if (response.status() >= 500) failures.push(`response ${response.status()}: ${response.url()}`);
  });
  return failures;
}

async function loadPage(page, path) {
  const response = await page.goto(`${baseUrl}${path}`, { waitUntil: "domcontentloaded" });
  expect(response && response.status(), path).toBe(200);
  await expect(page.locator(".fpw-site-footer")).toBeVisible();
}

async function footerMetrics(page) {
  return page.evaluate(() => {
    const footer = document.querySelector(".fpw-site-footer");
    const shell = footer.querySelector(".fpw-footer__wrap");
    const grid = footer.querySelector(".fpw-footer__nav");
    const footerRect = footer.getBoundingClientRect();
    const shellRect = shell.getBoundingClientRect();
    const columns = Array.from(grid.children).map((element) => {
      const rect = element.getBoundingClientRect();
      return {
        left: rect.left,
        right: rect.right,
        top: rect.top,
        width: rect.width
      };
    });
    const focusables = Array.from(footer.querySelectorAll("a[href]"));

    return {
      viewportWidth: window.innerWidth,
      documentWidth: document.documentElement.scrollWidth,
      bodyWidth: document.body.scrollWidth,
      footerRect: { left: footerRect.left, right: footerRect.right, width: footerRect.width },
      shellRect: { left: shellRect.left, right: shellRect.right, width: shellRect.width },
      gridWidth: grid.clientWidth,
      gridScrollWidth: grid.scrollWidth,
      template: getComputedStyle(grid).gridTemplateColumns,
      distinctColumnLefts: new Set(columns.map((rect) => Math.round(rect.left))).size,
      distinctRows: new Set(columns.map((rect) => Math.round(rect.top))).size,
      columns,
      focusablesContained: focusables.every((element) => {
        const rect = element.getBoundingClientRect();
        return rect.left >= -1 && rect.right <= window.innerWidth + 1;
      })
    };
  });
}

async function expectFooterContained(page, expectedWidth) {
  const metrics = await footerMetrics(page);
  expect(metrics.viewportWidth).toBe(expectedWidth);
  expect(metrics.documentWidth).toBeLessThanOrEqual(expectedWidth + 1);
  expect(metrics.bodyWidth).toBeLessThanOrEqual(expectedWidth + 1);
  expect(metrics.gridScrollWidth).toBeLessThanOrEqual(metrics.gridWidth + 1);
  expect(metrics.focusablesContained).toBe(true);

  for (const column of metrics.columns) {
    expect(column.left).toBeGreaterThanOrEqual(metrics.shellRect.left - 1);
    expect(column.right).toBeLessThanOrEqual(metrics.shellRect.right + 1);
    expect(column.left).toBeGreaterThanOrEqual(metrics.footerRect.left - 1);
    expect(column.right).toBeLessThanOrEqual(metrics.footerRect.right + 1);
  }

  return metrics;
}

test("1024px shared-footer regression keeps every column inside the page", async ({ page }) => {
  const failures = collectRuntimeFailures(page);
  await page.setViewportSize({ width: 1024, height: 900 });
  await loadPage(page, "/solo-boating-safety-guide/");
  const metrics = await expectFooterContained(page, 1024);
  expect(metrics.distinctColumnLefts).toBe(3);
  expect(failures).toEqual([]);
});

test("the public footer follows its responsive column breakpoints", async ({ page }) => {
  const failures = collectRuntimeFailures(page);
  for (const [width, columns] of [[320, 1], [350, 1], [351, 2], [680, 2], [681, 3], [1090, 3], [1091, 6]]) {
    await page.setViewportSize({ width, height: 900 });
    await loadPage(page, "/solo-boating-safety-guide/");
    const metrics = await expectFooterContained(page, width);
    expect(metrics.distinctColumnLefts, `${width}px`).toBe(columns);
  }
  expect(failures).toEqual([]);
});

test("390px footer uses two columns with visible keyboard focus", async ({ page }) => {
  const failures = collectRuntimeFailures(page);
  await page.setViewportSize({ width: 390, height: 844 });
  await loadPage(page, "/solo-boating-safety-guide/");
  const metrics = await expectFooterContained(page, 390);
  expect(metrics.distinctColumnLefts).toBe(2);

  const firstLink = page.locator(".fpw-site-footer a[href]").first();
  await firstLink.focus();
  await expect(firstLink).toBeFocused();
  const focusState = await firstLink.evaluate((element) => {
    const style = getComputedStyle(element);
    const rect = element.getBoundingClientRect();
    return {
      visible: rect.width > 0 && rect.height > 0,
      contained: rect.left >= -1 && rect.right <= window.innerWidth + 1,
      hasFocusIndicator: style.outlineStyle !== "none" || style.boxShadow !== "none"
    };
  });
  expect(focusState).toEqual({ visible: true, contained: true, hasFocusIndicator: true });
  expect(failures).toEqual([]);
});

test("desktop footer shows six groups in the approved order", async ({ page }) => {
  const failures = collectRuntimeFailures(page);
  await page.setViewportSize({ width: 1440, height: 900 });
  await loadPage(page, "/solo-boating-safety-guide/");
  const metrics = await expectFooterContained(page, 1440);
  expect(metrics.distinctColumnLefts).toBe(6);
  await expect(page.locator(".fpw-footer__group h2")).toHaveText(["Plan", "Safety", "Great Loop", "Account", "Help", "Legal"]);
  await expect(page.locator(".fpw-footer__nav a")).toHaveCount(23);
  expect(metrics.distinctRows).toBe(1);
  expect(failures).toEqual([]);
});

test("representative shared-footer pages remain contained across required widths", async ({ page }) => {
  const failures = collectRuntimeFailures(page);
  for (const [name, path] of representativePages) {
    for (const width of [390, 760, 1024, 1440]) {
      await page.setViewportSize({ width, height: width === 390 ? 844 : 900 });
      await loadPage(page, path);
      await expectFooterContained(page, width);
    }
    await expect(page.locator(".fpw-site-footer"), name).toBeVisible();
  }
  expect(failures).toEqual([]);
});

const layoutViewports = [
  [320, 568], [390, 844], [430, 932], [768, 1024], [1024, 768],
  [1280, 800], [1366, 768], [1440, 900], [1920, 1080], [2560, 1440]
];

for (const [name, path, frameSelector] of [
  ["Great Loop lock detail", "/great-loop/locks/aberdeen-lock-and-dam/", ".fpw-lock-compact-hero[data-fpw-frame]"],
  ["Bahamas hub", "/boating-guides/bahamas/", ".bh-shell[data-fpw-frame]"]
]) {
  test(`the public footer aligns with the content on the ${name}`, async ({ page }) => {
    await loadPage(page, path);
    const frame = page.locator(frameSelector);
    const footer = page.locator("body > footer.fpw-public-footer");
    const rows = footer.locator(".fpw-footer__wrap");
    await expect(frame).toBeVisible();
    await expect(rows).toHaveCount(3);

    for (const [width, height] of layoutViewports) {
      await page.setViewportSize({ width, height });
      const content = await frame.evaluate(element => {
        const box = element.getBoundingClientRect();
        const style = getComputedStyle(element);
        return {
          left: box.left + parseFloat(style.borderLeftWidth) + parseFloat(style.paddingLeft),
          right: box.right - parseFloat(style.borderRightWidth) - parseFloat(style.paddingRight)
        };
      });
      const pageEdges = await footer.evaluate(element => ({
        left: element.getBoundingClientRect().left,
        right: element.getBoundingClientRect().right,
        availableWidth: document.documentElement.clientWidth,
        documentWidth: document.scrollingElement.scrollWidth
      }));
      expect(Math.abs(pageEdges.left), `${width}px footer left`).toBeLessThanOrEqual(1);
      expect(Math.abs(pageEdges.right - pageEdges.availableWidth), `${width}px footer right`).toBeLessThanOrEqual(1);
      expect(pageEdges.documentWidth, `${width}px document`).toBeLessThanOrEqual(pageEdges.availableWidth + 1);
      const edges = await rows.evaluateAll(elements => elements.map(element => {
        const { left, right } = element.getBoundingClientRect();
        return { left, right };
      }));
      for (const row of edges) {
        expect(Math.abs(row.left - content.left), `${width}px row left`).toBeLessThanOrEqual(1);
        expect(Math.abs(row.right - content.right), `${width}px row right`).toBeLessThanOrEqual(1);
      }
    }
  });
}
