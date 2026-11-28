const { test, expect } = require("@playwright/test");

const baseUrl = process.env.FPW_BASE_URL || "http://localhost:8500/fpw";
const alternateUrl = baseUrl + "/app/fuel-calculator.cfm";
const friendlyPath = new URL(baseUrl + "/boat-fuel-calculator/").pathname;

for (const width of [390, 1440]) {
  test("alternate calculator uses the shared guest navigation at " + width + "px", async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    const response = await page.goto(alternateUrl, { waitUntil: "domcontentloaded" });
    expect(response.status()).toBe(200);
    await expect(page).toHaveURL(alternateUrl);

    const header = page.locator("header[data-fpw-nav]");
    await expect(header).toHaveCount(1);
    await expect(header).toHaveAttribute("data-fpw-nav-bound", "true");
    await expect(page.locator("header.topbar, #fpwPlanToggle, #fpwPlanMenu")).toHaveCount(0);
    await expect(page.locator("link[rel=stylesheet][href*='/css/top-nav.css']")).toHaveCount(1);
    await expect(page.locator("link[rel=stylesheet][href*='/css/explore-menu.css']")).toHaveCount(0);
    await expect(page.locator("script[src*='/js/top-nav.js']")).toHaveCount(1);

    if (width === 390) await header.locator("[data-fpw-mobile-toggle]").click();
    await header.locator("#fpwExploreToggle").click();
    const featureTitle = header.locator("#fpwExploreMenu .fpw-explore-feature h3");
    await expect(featureTitle).toBeVisible();
    await expect(featureTitle).toHaveCSS("font-size", width === 390 ? "22px" : "26px");
    await header.locator("#fpwExploreToggle").click();
    await header.locator("#fpwToolsToggle").click();
    const calculator = header.locator("#fpwToolsMenu a[aria-current=page]");
    await expect(calculator).toBeVisible();
    await expect(calculator).toHaveAttribute("href", friendlyPath);
    await calculator.click();
    await expect(page).toHaveURL(baseUrl + "/boat-fuel-calculator/");
  });
}

test("the results table scrolls within the calculator at 320px", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 844 });
  await page.goto(alternateUrl);
  const region = page.getByRole("region", { name: "Fuel calculation breakdown" });
  await expect(region.getByRole("columnheader", { name: "How computed" })).toHaveCount(1);
  expect(await region.evaluate(el => el.scrollWidth)).toBeGreaterThan(await region.evaluate(el => el.clientWidth));
  await region.focus();
  await page.keyboard.press("ArrowRight");
  await expect.poll(() => region.evaluate(el => el.scrollLeft)).toBeGreaterThan(0);
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(320);
});
