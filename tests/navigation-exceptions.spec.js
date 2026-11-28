const { test, expect } = require("@playwright/test");

const baseUrl = (process.env.FPW_BASE_URL || "http://127.0.0.1:8500/fpw").replace(/\/$/, "");
const homePath = new URL(baseUrl + "/").pathname;
const forms = [
  ["login.cfm", "loginForm"],
  ["join.cfm", "joinForm"],
  ["forgot-password.cfm", "forgotForm"],
  ["reset-password.cfm", "resetForm"]
];

for (const [route, formId] of forms) {
  test(`${route} keeps its standalone account form and home link`, async ({ page }) => {
    const response = await page.goto(`${baseUrl}/app/${route}`, { waitUntil: "domcontentloaded" });
    expect(response.status()).toBe(200);
    await expect(page.locator(`form#${formId}`)).toBeVisible();
    await expect(page.locator("[data-fpw-nav], #fpwAuthModal")).toHaveCount(0);
    await expect(page.locator('script[src*="/assets/js/top-nav.js"]')).toHaveCount(0);

    const home = page.getByRole("link", { name: "FloatPlanWizard home", exact: true });
    await expect(home).toHaveAttribute("href", homePath);
    await home.click();
    await expect(page).toHaveURL(baseUrl + "/");
    await expect(page.locator("header[data-fpw-nav]")).toBeVisible();
  });
}
