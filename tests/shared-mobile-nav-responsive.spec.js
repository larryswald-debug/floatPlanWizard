const { test, expect } = require("@playwright/test");

const baseUrl = "http://localhost:8500/fpw";
const cleanupUrl = `${baseUrl}/tests/onboarding-runner.cfm`
  + "?confirm=RUN_DISPOSABLE_WELCOME_ONBOARDING_TESTS&reporter=json";
const password = "QaSharedNav!2026";

let needsCleanup = false;

test.describe.configure({ mode: "serial" });

function collectRuntimeFailures(page) {
  const failures = [];
  page.on("console", (message) => {
    if (message.type() === "error") {
      failures.push(`console: ${message.text()}`);
    }
  });
  page.on("pageerror", (error) => failures.push(`pageerror: ${error.message}`));
  page.on("requestfailed", (request) => {
    const failure = request.failure();
    failures.push(`requestfailed: ${request.url()} (${failure ? failure.errorText : "unknown"})`);
  });
  page.on("response", (response) => {
    if (response.status() >= 500) {
      failures.push(`response ${response.status()}: ${response.url()}`);
    }
  });
  return failures;
}

async function dismissWelcomeIfVisible(page) {
  await page.waitForTimeout(500);
  const modal = page.locator("#welcomeOnboardingModal");
  if (await modal.isVisible()) {
    await page.locator("#welcomeOnboardingCloseBtn").click();
    await expect(modal).toBeHidden();
    await page.waitForTimeout(250);
  }
}

async function createDisposableMember(page) {
  const nonce = `${Date.now()}-${Math.random().toString(16).slice(2)}`;
  const email = `codex-welcome-onboarding-shared-nav-${nonce}@example.test`;
  const response = await page.goto(`${baseUrl}/app/join.cfm`, { waitUntil: "domcontentloaded" });
  expect(response && response.status()).toBe(200);
  await page.locator("#firstName").fill("QA Shared");
  await page.locator("#lastName").fill("Navigation");
  await page.locator("#email").fill(email);
  await page.locator("#password").fill(password);
  await page.locator("#confirmPassword").fill(password);
  await page.locator("#termsAccepted").check();
  await Promise.all([
    page.waitForURL(/\/fpw\/app\/dashboard\.cfm/),
    page.locator("#joinButton").click()
  ]);
  needsCleanup = true;
  await dismissWelcomeIfVisible(page);
}

async function documentMetrics(page) {
  return page.evaluate(() => {
    const header = document.querySelector("[data-fpw-nav]");
    const nav = document.querySelector("#fpwPrimaryNav");
    const rect = nav.getBoundingClientRect();
    const style = getComputedStyle(nav);
    return {
      viewport: window.innerWidth,
      documentWidth: document.documentElement.scrollWidth,
      bodyWidth: document.body.scrollWidth,
      menuOpen: header.classList.contains("is-menu-open"),
      nav: {
        left: rect.left,
        right: rect.right,
        width: rect.width,
        position: style.position,
        display: style.display,
        transform: style.transform,
        opacity: style.opacity,
        visibility: style.visibility,
        pointerEvents: style.pointerEvents
      }
    };
  });
}

async function expectDocumentContained(page) {
  const metrics = await documentMetrics(page);
  expect(metrics.documentWidth).toBeLessThanOrEqual(metrics.viewport + 1);
  return metrics;
}

async function expectMemberPlanMenu(page) {
  const group = page.locator(".fpw-primary-nav > .fpw-dropdown--plan");
  const toggle = group.locator("#fpwPlanToggle");
  const panel = group.locator("#fpwPlanMenu");
  await expect(group).toHaveCount(1);
  await expect(toggle).toHaveCount(1);
  await expect(panel).toHaveCount(1);
  await toggle.click();
  await expect(toggle).toHaveAttribute("aria-expanded", "true");
  await expect(panel).toBeVisible();
  const links = panel.locator("a");
  await expect(links.locator("strong")).toHaveText([
    "Route & Trip Generator", "My Routes", "My Vessels", "Float Plan Workspace", "Active Cruise", "How to Follow a Trip"
  ]);
  expect(await links.evaluateAll(nodes => nodes.map(node => node.href))).toEqual([
    "/app/dashboard.cfm?recoveryAction=planner", "/app/dashboard.cfm?recoveryAction=routes",
    "/app/dashboard.cfm#vesselsPanel", "/app/dashboard.cfm?recoveryAction=plans", "/app/active-cruise.cfm", "/help/#follow"
  ].map(path => baseUrl + path));
  const active = panel.locator('a[href$="/app/active-cruise.cfm"] svg');
  await expect(active).toHaveAttribute("data-fpw-approved-icon", /(?:icon-)?boat-vessel(?:\.svg)?$/);
  await toggle.click();
  await expect(panel).toBeHidden();
}

async function expectClosedMenu(page) {
  const toggle = page.locator("[data-fpw-mobile-toggle]");
  const nav = page.locator("#fpwPrimaryNav");
  await expect(toggle).toHaveAttribute("aria-expanded", "false");
  await expect(toggle).toHaveAttribute("aria-label", "Open menu");
  await expect(nav).toHaveCSS("visibility", "hidden");
  await expect(nav).toHaveCSS("pointer-events", "none");
  await page.waitForTimeout(220);
  const metrics = await expectDocumentContained(page);
  expect(metrics.menuOpen).toBe(false);
  await expect(nav).toBeHidden();
  // A translated, hidden drawer may keep its width while remaining non-interactive.
  expect(metrics.nav.visibility).toBe("hidden");
  return metrics;
}

async function expectOpenMenu(page) {
  const toggle = page.locator("[data-fpw-mobile-toggle]");
  const nav = page.locator("#fpwPrimaryNav");
  await expect(toggle).toHaveAttribute("aria-expanded", "true");
  await expect(toggle).toHaveAttribute("aria-label", "Close menu");
  await expect(nav).toHaveCSS("visibility", "visible");
  await expect(nav).toHaveCSS("pointer-events", "auto");
  await expect(page.locator("[data-fpw-mobile-backdrop]")).toBeVisible();
  await page.waitForTimeout(220);
  const metrics = await expectDocumentContained(page);
  expect(metrics.menuOpen).toBe(true);
  expect(metrics.nav.display).toBe("flex");
  expect(metrics.nav.left).toBeGreaterThanOrEqual(-1);
  expect(metrics.nav.right).toBeLessThanOrEqual(metrics.viewport + 1);
  return metrics;
}

test.afterEach(async ({ page }) => {
  if (!needsCleanup) return;
  await page.goto(cleanupUrl, { waitUntil: "domcontentloaded" });
  needsCleanup = false;
});

test("shared mobile navigation remains contained, usable, and accessible", async ({ page }) => {
  const runtimeFailures = collectRuntimeFailures(page);
  await page.setViewportSize({ width: 390, height: 844 });
  await createDisposableMember(page);

  const representativePages = [
    ["Homepage", "/index.cfm"],
    ["Dashboard", "/app/dashboard.cfm"],
    ["Active Cruise", "/app/active-cruise.cfm"],
    ["Solo Guide", "/solo-boating-safety-guide/"],
    ["Pricing", "/app/pricing.cfm"]
  ];

  for (const [name, path] of representativePages) {
    const response = await page.goto(`${baseUrl}${path}`, { waitUntil: "domcontentloaded" });
    expect(response && response.status(), name).toBe(200);
    await dismissWelcomeIfVisible(page);
    await expect(page.locator("[data-fpw-nav]")).toHaveClass(/fpw-site-header--logged-in/);
    await expectClosedMenu(page);
  }

  await page.goto(`${baseUrl}/app/dashboard.cfm`, { waitUntil: "domcontentloaded" });
  await dismissWelcomeIfVisible(page);
  const toggle = page.locator("[data-fpw-mobile-toggle]");
  const closeButton = page.locator("[data-fpw-mobile-close]");
  const backdrop = page.locator("[data-fpw-mobile-backdrop]");

  await toggle.click();
  await expectOpenMenu(page);
  await expectMemberPlanMenu(page);
  await closeButton.click();
  await expectClosedMenu(page);

  await toggle.focus();
  await page.keyboard.press("Enter");
  await expectOpenMenu(page);
  await page.keyboard.press("Escape");
  await expectClosedMenu(page);
  expect(await page.evaluate(() => document.activeElement && document.activeElement.closest("#fpwPrimaryNav") === null)).toBe(true);

  await toggle.click();
  await expectOpenMenu(page);
  await backdrop.click({ position: { x: 8, y: 200 } });
  await expectClosedMenu(page);

  await toggle.click();
  await expectOpenMenu(page);
  await closeButton.click();
  await expectClosedMenu(page);

  await toggle.click();
  await expectOpenMenu(page);
  await closeButton.click();
  await expectClosedMenu(page);
  await expect(backdrop).toHaveCount(1);

  await toggle.focus();
  await page.keyboard.press("Tab");
  expect(await page.evaluate(() => document.activeElement && document.activeElement.closest("#fpwPrimaryNav") === null)).toBe(true);

  for (const viewport of [
    { width: 360, height: 844 },
    { width: 390, height: 844 },
    { width: 760, height: 900 },
    { width: 1024, height: 900 }
  ]) {
    await page.setViewportSize(viewport);
    await expect(toggle).toBeVisible();
    await expectClosedMenu(page);
    await toggle.click();
    await expectOpenMenu(page);
    await closeButton.click();
    await expectClosedMenu(page);
  }

  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto(`${baseUrl}/app/pricing.cfm`, { waitUntil: "domcontentloaded" });
  await page.locator("[data-fpw-mobile-toggle]").click();
  await expectOpenMenu(page);
  await Promise.all([
    page.waitForURL(/\/fpw\/app\/dashboard\.cfm/),
    page.locator("#fpwPrimaryNav a[href*='/app/dashboard.cfm']").first().click()
  ]);
  await expectClosedMenu(page);

  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto(`${baseUrl}/app/pricing.cfm`, { waitUntil: "domcontentloaded" });
  await expect(page.locator("[data-fpw-mobile-toggle]")).toBeHidden();
  await expect(page.locator("#fpwPrimaryNav")).toBeVisible();
  for (const width of [1041, 1099, 1100, 1280, 1440]) {
    await page.setViewportSize({ width, height: 900 });
    await expect(page.locator("[data-fpw-mobile-toggle]")).toBeHidden();
    const controls = page.locator(".fpw-brand:visible, .fpw-primary-nav > .fpw-dropdown > button:visible, .fpw-primary-nav > a:visible, .fpw-nav-actions > a:visible, .fpw-nav-actions > .fpw-dropdown > button:visible");
    const boxes = await controls.evaluateAll(nodes => nodes.map(node => {
      const r = node.getBoundingClientRect();
      return { text: node.textContent.trim(), left: r.left, right: r.right, top: r.top, bottom: r.bottom };
    }));
    for (const box of boxes) {
      expect(box.left, box.text + " at " + width).toBeGreaterThanOrEqual(-1);
      expect(box.right, box.text + " at " + width).toBeLessThanOrEqual(width + 1);
    }
    for (let i = 0; i < boxes.length; i++) for (let j = i + 1; j < boxes.length; j++) {
      const a = boxes[i], b = boxes[j];
      const overlaps = Math.min(a.right, b.right) - Math.max(a.left, b.left) > 1 &&
        Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top) > 1;
      expect(overlaps, a.text + " / " + b.text + " at " + width).toBe(false);
    }
    await expectDocumentContained(page);
  }
  await expectMemberPlanMenu(page);
  const desktopMetrics = await expectDocumentContained(page);
  expect(desktopMetrics.nav.position).not.toBe("fixed");
  expect(runtimeFailures).toEqual([]);
});
