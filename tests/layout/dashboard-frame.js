// Run this function with Playwright MCP on a signed-in, settled local Dashboard.
async (page) => {
  const url = new URL(page.url());
  if (!["localhost", "127.0.0.1"].includes(url.hostname) || url.pathname !== "/fpw/app/dashboard.cfm") {
    throw new Error("Open the local member Dashboard before running the frame check.");
  }
  const dashboard = page.locator('body[data-fpw-page="dashboard"][data-fpw-layout="workspace"]');
  if (await dashboard.count() !== 1 || await dashboard.locator("[data-fpw-member-identity]").count() === 0) {
    throw new Error("The signed-in member Dashboard is required.");
  }
  if (await dashboard.locator(".modal.show").count() || await dashboard.locator('[data-fpw-mobile-toggle][aria-expanded="true"]').count()) {
    throw new Error("Close the open dialog or navigation drawer before measuring the Dashboard.");
  }
  const original = page.viewportSize();
  if (!original) throw new Error("Use a Playwright page with a configured viewport.");
  const standardViewports = [
    [320, 568], [390, 844], [430, 932], [768, 1024], [1024, 768],
    [1280, 800], [1366, 768], [1440, 900], [1920, 1080], [2560, 1440]
  ];
  const boundaryWidths = [991, 992, 1050, 1051, 1599, 1600, 1601];
  const viewports = [...standardViewports, ...boundaryWidths.map(width => [width, 900])];
  const rows = [];
  try {
    for (const [width, height] of viewports) {
      await page.setViewportSize({ width, height });
      const measured = await page.evaluate(async () => {
        await document.fonts.ready;
        await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)));
        function visible(element) {
          return element && element.getClientRects().length > 0 && getComputedStyle(element).visibility !== "hidden";
        }
        function edges(element, label) {
          if (!visible(element)) throw new Error("Missing visible " + label);
          const { left, right } = element.getBoundingClientRect();
          return [left, right];
        }
        const main = document.querySelector(".fpw-dashboard-main[data-fpw-frame]");
        const frame = edges(main, "marked Dashboard frame");
        const style = getComputedStyle(main);
        const brand = document.querySelector(".fpw-nav-inner .fpw-brand");
        const toggle = document.querySelector("[data-fpw-mobile-toggle]");
        const actions = document.querySelectorAll(".fpw-nav-actions > *");
        const rightControl = visible(toggle) ? toggle : Array.from(actions).filter(visible).at(-1);
        return {
          available: document.documentElement.clientWidth,
          documentWidth: document.scrollingElement.scrollWidth,
          frame,
          content: [
            frame[0] + parseFloat(style.borderLeftWidth) + parseFloat(style.paddingLeft),
            frame[1] - parseFloat(style.borderRightWidth) - parseFloat(style.paddingRight)
          ],
          primary: [edges(brand, "brand")[0], edges(rightControl, "last navigation control")[1]],
          workspace: edges(document.querySelector(".fpw-app-subnav-inner"), "workspace strip"),
          footer: edges(document.querySelector(".fpw-footer-shell .fpw-footer-grid"), "member footer content")
        };
      });
      const cap = Math.min(1600, measured.available);
      const left = (measured.available - cap) / 2;
      const inset = width < 992 ? 16 : 24;
      const outer = [left, left + cap];
      const inner = [left + inset, left + cap - inset];
      if (measured.documentWidth > measured.available + 1) {
        throw new Error(width + "px Dashboard document overflows by " + (measured.documentWidth - measured.available) + "px.");
      }
      for (const key of ["frame", "content", "primary", "workspace", "footer"]) {
        const target = key === "frame" ? outer : inner;
        if (measured[key].some((edge, side) => !Number.isFinite(edge) || Math.abs(edge - target[side]) > 1)) {
          throw new Error(width + "px " + key + " edges " + measured[key].join(", ") + " expected " + target.join(", ") + " (1px tolerance).");
        }
      }
      rows.push({ width, height, ...measured });
    }
    return rows;
  } finally {
    await page.setViewportSize(original);
  }
}
