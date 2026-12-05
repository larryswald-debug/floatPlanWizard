const { test, expect } = require('@playwright/test');
const path = require('node:path');
const fs = require('node:fs');

const project = path.resolve(__dirname, '..');
const adminUrl = 'http://localhost:8500/fpw/admin/tracking-checkin-monitor.cfm';
const dataUrl = 'http://localhost:8500/fpw/admin/tracking-checkin-monitor-data.cfm';
const ui = (page, hook) => page.locator('[data-ui="' + hook + '"]');

test('the ordinary page and reader deny an anonymous browser', async ({ browser }) => {
  const context = await browser.newContext();
  try {
    const page = await context.newPage();
    for (const url of [adminUrl, dataUrl + '?action=report']) {
      const res = await page.goto(url);
      expect(res.status()).toBe(401);
      expect(res.headers()['cache-control']).toContain('no-store');
      await expect(page.locator('#trackingMonitor')).toHaveCount(0);
    }
  } finally {
    await context.close();
  }
});

test('the already-authorized administrator sees the disposable five-request fixture', async ({ page }) => {
  const captain = process.env.FPW_MONITOR_FIXTURE_CAPTAIN_ID;
  test.skip(!captain, 'Requires an approved signed-in admin context and the disposable acceptance fixture.');
  expect(captain).toMatch(/^[1-9][0-9]*$/);
  const response = await page.goto(adminUrl);
  expect(response.status()).toBe(200);
  expect(response.headers()['cache-control']).toContain('private');
  expect(response.headers()['cache-control']).toContain('no-store');
  await ui(page, 'live').uncheck();
  await page.locator('[name="captainId"]').fill(captain);
  await page.getByRole('button', { name: 'Apply filters' }).click();
  await expect(ui(page, 'activeFilters')).toContainText(captain);
  await expect(ui(page, 'count')).toHaveText('5 matching transmissions');
  await expect(ui(page, 'tableBody').locator('tr')).toHaveCount(5);
  await expect(ui(page, 'cards').locator('strong')).toHaveText(['5', '2', '7', '2', '2', '1']);
  await page.getByRole('tab', { name: 'GPS Positions' }).click();
  await expect(ui(page, 'count')).toHaveText('9 matching GPS items');
  await expect(ui(page, 'tableBody').locator('button[data-item]')).toHaveCount(9);
  await ui(page, 'tableBody').locator('button[data-item]').first().click();
  await expect(ui(page, 'detailContent').getByRole('heading', { name: 'GPS position', exact: true })).toBeVisible();
});

// This test uses the report's static body, scoped styles and production controller. It runs in
// about:blank, with synthetic values only. No local application, session or network is involved.
async function syntheticPage(page) {
  const template = fs.readFileSync(path.join(project, 'admin/tracking-checkin-monitor.cfm'), 'utf8');
  const body = template.slice(template.indexOf('</cfoutput>', template.indexOf('<main id="trackingMonitor"')) + 11,
    template.indexOf('</main>'));
  const style = fs.readFileSync(path.join(project, 'assets/css/admin-tracking-checkin-monitor.css'), 'utf8');
  await page.setContent('<html><head><style>' + style + '</style></head><body class="tracking-monitor-page">' +
    '<main id="trackingMonitor" data-endpoint="data:text/plain,monitor-fixture">' + body + '</main></body></html>');
  await page.evaluate(() => {
    const stamp = '2026-12-02T12:00:00.000Z';
    const parentOutcomes = ['ACCEPTED', 'ACCEPTED', 'DUPLICATE', 'PARTIAL', 'ACCEPTED'];
    const itemOutcomes = [['ACCEPTED'], ['ACCEPTED'], ['DUPLICATE'],
      ['ACCEPTED', 'DUPLICATE', 'ACCEPTED', 'REJECTED', 'ACCEPTED'], Array(4).fill('ACCEPTED')];
    const parents = parentOutcomes.map((outcome, n) => ({
      REQUESTID: String(n + 1), REQUESTOUTCOME: outcome, RECEIVEDATUTC: stamp,
      CAPTAINID: '2', FLOATPLANID: '3', CAPTAINNAME: 'Synthetic Captain', FLOATPLANNAME: 'Fixture <Plan>',
      APPLICATIONSOURCE: n ? 'COMPANION_APP' : 'MAIN_APP', TRACKINGMETHOD: n < 3 ? 'CAPTAIN_INITIATED' : 'AUTOMATIC',
      EVENTCATEGORY: n < 3 ? 'CAPTAIN_CHECKIN' : 'GPS_BATCH', SUBMITTEDITEMS: itemOutcomes[n].length
    }));
    const items = parents.flatMap((p, n) => itemOutcomes[n].map((disposition, i) => ({
      ...p, ITEMID: p.REQUESTID + '0' + (i + 1), ITEMORDINAL: i + 1, DISPOSITION: disposition,
      ITEMTYPE: n < 3 ? 'CAPTAIN_CHECKIN' : 'GPS_SAMPLE', ACQUIREDATUTC: stamp, POSITIONSTATE: 'NO_LINK'
    })));
    const gps = items.filter(row => row.ITEMTYPE === 'GPS_SAMPLE');
    const category = (CATEGORY, REQUESTCOUNT) => ({ CATEGORY, REQUESTCOUNT });
    const breakdown = [category('mainCaptain', 1), category('companionCaptain', 2), category('companionAutomatic', 2),
      category('arrivals', 0), category('other', 0)];
    const summary = { INCOMINGTRANSMISSIONS: 5, AUTOMATICTRACKINGREQUESTS: 2, ACCEPTEDGPSITEMS: 7,
      ACCEPTEDCAPTAINCHECKINS: 2, DUPLICATEITEMS: 2, REJECTEDFAILEDITEMS: 1, SUBMITTEDGPSITEMS: 9 };
    const chart = { GROUPING: 'hour', TIMEZONE: 'UTC', RANGESTARTUTC: '2026-12-02 00:00:00.000',
      RANGEENDUTC: '2026-12-03 00:00:00.000',
      INCOMINGTRANSMISSIONS: breakdown.filter(row => row.REQUESTCOUNT).map(row => ({
        CATEGORY: row.CATEGORY, BUCKETUTC: stamp, OBSERVEDCOUNT: row.REQUESTCOUNT })),
      SUBMITTEDGPSITEMS: [{ CATEGORY: 'companionAutomatic', BUCKETUTC: stamp, OBSERVEDCOUNT: 9 }] };
    const stub = window.synthetic = { mode: 'records', calls: [], running: 0, peak: 0 };
    window.fetch = async (input, init) => {
      const url = new URL(input);
      if (url.protocol !== 'data:' || init.method !== 'GET') throw Error('Unexpected network request');
      const q = Object.fromEntries(url.searchParams);
      stub.calls.push(q);
      stub.running++;
      stub.peak = Math.max(stub.peak, stub.running);
      try {
        await Promise.resolve();
        const HEALTH = { STORAGE: 'AVAILABLE', RECORDINGENABLED: stub.mode !== 'disabled', COVERAGE: 'UNKNOWN',
          RETAINEDREQUESTS: 5, RETAINEDITEMS: 12, RETENTIONDAYS: 90 };
        if (stub.mode === 'missing') return Response.json({ SUCCESS: false, CODE: 'SCHEMA_UNAVAILABLE',
          DATA: { HEALTH: { STORAGE: 'SCHEMA_UNAVAILABLE', RECORDINGENABLED: false } } }, { status: 503 });
        if (stub.mode === 'outage') return Response.json({ SUCCESS: false, CODE: 'REPORT_UNAVAILABLE' }, { status: 503 });
        if (q.action === 'export') return Response.json({ SUCCESS: false, CODE: 'EXPORT_LIMIT' }, { status: 422 });
        const data = { ANCHORID: '5', ASOFUTC: stamp, HEALTH, CHART: chart, SUMMARY: summary, BREAKDOWN: breakdown };
        const result = stub.mode === 'empty' ? [] : q.view === 'gpsPositions' ? gps : parents;
        data.LIST = { PAGE: 1, PAGESIZE: 50, TOTALPAGES: result.length ? 1 : 0, TOTAL: result.length, ROWS: result };
        if (q.action === 'detail' || q.action === 'itemDetail') {
          data.DETAIL = { FOUND: true, REQUEST: parents.find(row => row.REQUESTID === q.requestId),
            ITEMS: items.filter(row => row.REQUESTID === q.requestId), SELECTEDITEMID: q.itemId };
        }
        if (q.action === 'options') data.OPTIONS = { OPTIONS: { CAPTAIN: [] } };
        return Response.json({ SUCCESS: true, DATA: data });
      } finally {
        stub.running--;
      }
    };
  });
  await page.addScriptTag({ content: fs.readFileSync(path.join(project, 'assets/js/app/admin/tracking-checkin-monitor.js'), 'utf8') });
  await expect(ui(page, 'count')).toHaveText('5 matching transmissions');
}

test('synthetic UI reconciles counts and renders scoped controls and details', async ({ page }) => {
  await syntheticPage(page);
  await expect(ui(page, 'cards').locator('strong')).toHaveText(['5', '2', '7', '2', '2', '1']);
  await expect(ui(page, 'breakdown').locator('button')).toHaveCount(5);
  await expect(ui(page, 'chart')).toContainText('5');
  await ui(page, 'chartMode').selectOption('submittedGpsItems');
  await expect(ui(page, 'chart')).toContainText('9');
  await page.locator('[data-request="4"]').click();
  await expect(ui(page, 'detailContent').locator('tbody tr')).toHaveCount(5);
  await expect(ui(page, 'detailContent').locator('tbody tr td:first-child')).toHaveText(['1', '2', '3', '4', '5']);
  expect(await page.evaluate(() => window.synthetic.calls.at(-1).action)).toBe('detail');
  await ui(page, 'closeDrawer').click();
  await page.getByRole('tab', { name: 'GPS Positions' }).click();
  await expect(ui(page, 'count')).toHaveText('9 matching GPS items');
  await expect(ui(page, 'tableBody').locator('button[data-item]')).toHaveCount(9);
  await ui(page, 'tableBody').locator('button[data-item]').first().click();
  await expect(ui(page, 'detailContent').getByRole('heading', { name: 'GPS position', exact: true })).toBeVisible();
  expect(await page.evaluate(() => window.synthetic.calls.at(-1).action)).toBe('itemDetail');
  await ui(page, 'closeDrawer').click();
  await ui(page, 'direction').selectOption('asc');
  await expect.poll(() => page.evaluate(() => window.synthetic.calls.at(-1).direction)).toBe('asc');
  await ui(page, 'export').click();
  await expect(ui(page, 'exportStatus')).toContainText('5,000');
  expect(await page.evaluate(() => window.synthetic.peak)).toBe(1);
});

test('synthetic UI handles missing storage, stopped recording, empty results and refresh failure', async ({ page }) => {
  await syntheticPage(page);
  async function mode(value) {
    await page.evaluate(state => { window.synthetic.mode = state; }, value);
    await ui(page, 'refresh').click();
  }
  await mode('outage');
  await expect(ui(page, 'status')).toContainText('Stale');
  await expect(ui(page, 'tableBody').locator('tr')).toHaveCount(5);
  await mode('disabled');
  await expect(ui(page, 'health')).toContainText(/Disabled/i);
  await expect(ui(page, 'tableBody').locator('tr')).toHaveCount(5);
  await mode('empty');
  await expect(ui(page, 'empty')).toContainText('No matching recorded');
  await mode('missing');
  await expect(ui(page, 'notice')).toHaveText('Transmission audit unavailable.');
  await expect(ui(page, 'cards')).not.toContainText(/\b0\b/);
  await expect(ui(page, 'export')).toBeDisabled();
});

test('synthetic UI suspends historical polling and preserves an open drawer', async ({ page }) => {
  await page.clock.install();
  await syntheticPage(page);
  const callCount = () => page.evaluate(() => window.synthetic.calls.length);
  await ui(page, 'interval').selectOption('5');
  await ui(page, 'pause').click();
  const paused = await callCount();
  await page.clock.fastForward(15000);
  expect(await callCount()).toBe(paused);
  await ui(page, 'pause').click();
  await page.clock.fastForward(5100);
  await expect.poll(callCount).toBeGreaterThan(paused);
  await page.locator('[data-request="4"]').click();
  await expect(ui(page, 'detailContent').locator('tbody tr')).toHaveCount(5);
  await page.clock.fastForward(5100);
  await expect(ui(page, 'drawer')).toBeVisible();
  expect(await page.evaluate(() => window.synthetic.calls.at(-1).anchorId)).toBe('5');
  await ui(page, 'closeDrawer').click();
  await page.locator('[name="dateRange"]').selectOption('yesterday');
  await page.getByRole('button', { name: 'Apply filters' }).click();
  await expect(ui(page, 'status')).toContainText('Historical');
  const past = await callCount();
  await page.clock.fastForward(90000);
  expect(await callCount()).toBe(past);
});

test('synthetic UI keeps report controls reachable at desktop, tablet and phone widths', async ({ page }) => {
  await syntheticPage(page);
  for (const width of [1440, 768, 390]) {
    await page.setViewportSize({ width, height: 900 });
    await expect(ui(page, 'tableBody').locator('button[data-request]')).toHaveCount(5);
    const bounds = await page.evaluate(() => {
      const root = document.querySelector('#trackingMonitor').getBoundingClientRect();
      const frame = document.querySelector('.tm-table-scroll');
      return { pageWidth: document.documentElement.scrollWidth, viewportWidth: innerWidth,
        reportRight: root.right, tableScrollRight: frame.getBoundingClientRect().right,
        tableOverflow: getComputedStyle(frame).overflowX, canScrollTable: frame.scrollWidth > frame.clientWidth };
    });
    expect(bounds.pageWidth).toBeLessThanOrEqual(bounds.viewportWidth + 1);
    expect(bounds.reportRight).toBeLessThanOrEqual(bounds.viewportWidth + 1);
    expect(bounds.tableScrollRight).toBeLessThanOrEqual(bounds.viewportWidth + 1);
    expect(['auto', 'scroll']).toContain(bounds.tableOverflow);
    if (width === 390) expect(bounds.canScrollTable).toBe(true);
    await expect(ui(page, 'direction')).toBeVisible();
    await ui(page, 'direction').selectOption(width === 768 ? 'asc' : 'desc');
    await ui(page, 'tableBody').locator('button[data-request]').first().click();
    await expect(ui(page, 'drawer')).toBeVisible();
    await ui(page, 'closeDrawer').click();
  }
});
