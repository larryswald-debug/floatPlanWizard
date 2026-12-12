const { test } = require('@playwright/test');

async function verifyFollowPositions(browser, base, fixture) {
  if (!['localhost', '127.0.0.1'].includes(new URL(base).hostname)) {
    throw new Error('Disposable check-in tests require a local FPW server.');
  }
  const captain = await browser.newContext({
    permissions: ['geolocation'], geolocation: { latitude: 27.11111, longitude: -82.22222, accuracy: 9 }
  });
  const visitor = await browser.newContext();
  const page = await captain.newPage();
  const follow = await visitor.newPage();
  const requireResult = (ok, message) => { if (!ok) throw new Error(message); };
  try {
    requireResult(fixture.SUCCESS, 'Fixture setup failed.');
    await page.goto(base + '/app/login.cfm');
    await page.waitForFunction(() => typeof window.Api?.login === 'function');
    const loggedIn = await page.evaluate(async ([email, password]) => (await window.Api.login(email, password)).SUCCESS,
      [fixture.ownerEmail, fixture.fixture + 'owner']);
    requireResult(loggedIn, 'Fixture login failed.');
    const cruise = base + '/app/active-cruise.cfm?floatPlanId=' + fixture.floatPlanId;
    const checkin = async () => {
      const button = page.locator('[data-ac-v2-action="checkin"]').filter({hasText: /On Track/i}).first();
      const [response] = await Promise.all([
        page.waitForResponse(r => r.request().method() === 'POST' && r.url().includes('action=checkin')),
        button.click()
      ]);
      const result = await response.json();
      requireResult(result.SUCCESS || result.success, 'Web check-in failed (' + (result.ERROR || response.status()) + ').');
      await page.waitForFunction(() => !Object.keys(sessionStorage).some(key => key.startsWith('fpw.web.checkin.')));
      return response.request().postDataJSON();
    };
    // Activation and the first check-in's route start have whole-second timestamps.
    // Capture newer operational fixes strictly after their recorded second.
    async function afterOperationalSecond() {
      const response = await captain.request.get(base + '/api/v1/companion.cfc?method=handle&action=current&returnFormat=json');
      const current = await response.json();
      await page.waitForFunction(stamp => Date.now() >= Date.parse(stamp) + 1000, current.generatedAtUtc);
    }
    await page.goto(cruise);
    await afterOperationalSecond();
    const first = await checkin();
    await afterOperationalSecond();
    requireResult(first.location.latitude === 27.11111 && first.location.longitude === -82.22222,
      'The website did not send the acquired coordinates.');
    await page.goto(cruise);
    await page.evaluate(() => Object.defineProperty(navigator.geolocation, 'getCurrentPosition', {
      value: (_ok, fail) => fail({code: 1}), configurable: true
    }));
    const denied = await checkin();
    requireResult(!denied.location && denied.webSubmissionId !== first.webSubmissionId,
      'A denied location must produce an independent GPS-free check-in.');

    await page.goto(cruise);
    await captain.setGeolocation({latitude: 31.25252, longitude: -80.35353, accuracy: 8});
    const checkinRoute = /floatplan\.cfc\?.*action=checkin/i;
    let attempted;
    await page.route(checkinRoute, async route => {
      attempted = route.request().postDataJSON();
      await route.abort('internetdisconnected');
    }, {times: 1});
    await page.locator('[data-ac-v2-action="checkin"]').filter({hasText: /On Track/i}).first().click();
    await page.locator('#fpwV2ActionFeedback').filter({hasText: /not yet been confirmed/}).waitFor({state: 'attached'});
    requireResult(attempted?.location.latitude === 31.25252 && !!attempted.offlineCreatedAtUtc, 'Offline web report lost its original fix or time.');
    await page.reload();
    await captain.setGeolocation({latitude: 35, longitude: -79, accuracy: 5});
    const retry = page.waitForResponse(r => r.request().method() === 'POST' && checkinRoute.test(r.url()) &&
      !r.request().postDataJSON().reconcileOnly);
    await page.locator('[data-ac-v2-action="checkin"]').filter({hasText: /On Track/i}).first().click();
    const replay = await retry;
    const replayResult = await replay.json();
    requireResult(replayResult.SUCCESS || replayResult.success, 'Offline web retry failed.');
    const retried = replay.request().postDataJSON();
    requireResult(retried.webSubmissionId === attempted.webSubmissionId &&
      retried.offlineCreatedAtUtc === attempted.offlineCreatedAtUtc &&
      JSON.stringify(retried.location) === JSON.stringify(attempted.location), 'Offline retry replaced the original coordinates or time.');

    const mobile = {
      floatPlanId: fixture.floatPlanId, mobileSubmissionId: 'fpw-mobile-' + first.webSubmissionId, status: 'Delayed',
      offlineCreatedAtUtc: '2026-01-03T10:01:00.345Z',
      location: {latitude: 0, longitude: 45.12345, accuracyMeters: 5, capturedAtUtc: '2026-01-03T10:00:00.123Z'}
    };
    const token = await page.evaluate(() => window.Api.getAuthCsrfToken());
    const sync = async () => (await captain.request.post(base + '/api/v1/companion.cfc?method=handle&action=checkin', {
      headers: {'X-CSRF-Token': token}, data: mobile
    })).json();
    const historical = await sync();
    requireResult(historical.SUCCESS && historical.historyOnly && (await sync()).duplicate, 'Historical Companion sync or replay failed.');

    const gps = async invite => {
      const response = await visitor.request.post(base + '/api/v1/followGps.cfc?method=latest', {
        data: {streamId: fixture.streamId, invite, includeEntries: true}
      });
      requireResult(response.headers()['cache-control'] === 'private, no-store', 'GPS response may be cached.');
      return response.json();
    };
    const latest = await gps(fixture.followToken);
    requireResult(latest.latitude === 31.25252 && latest.longitude === -80.35353 && Object.keys(latest.entries).length === 3,
      'The Follow map must keep the newest acquired position when an older fix synchronizes.');
    const wrong = await gps('invalid-invitation');
    requireResult(!wrong.hasLocation && Object.keys(wrong.entries).length === 0, 'An invalid invite received coordinates.');
    const url = base + '/app/follow.cfm?slug=' + encodeURIComponent(fixture.followSlug) + '&t=';
    await follow.goto(url + encodeURIComponent(fixture.followToken));
    const rows = follow.locator('#followTrackLogList .follow-track-log-row');
    await rows.filter({hasText: '0.00000, 45.12345'}).waitFor();
    requireResult(await rows.count() === 4, 'The Track Log did not contain exactly four separate check-ins.');
    requireResult(await rows.filter({hasText: 'No GPS attached'}).count() === 1 &&
      await rows.filter({hasText: '27.11111, -82.22222'}).count() === 1, 'Track Log entries borrowed or lost GPS.');
    await follow.locator('.follow-reported-gps-pin').waitFor();
    await follow.evaluate(() => {
      const focus = window.FPWFollowMap.focusPoint;
      window.FPWFollowMap.focusPoint = (lat, lon, label) => {
        window.selectedCheckinPoint = [lat, lon];
        return focus(lat, lon, label);
      };
    });
    await rows.filter({hasText: '0.00000, 45.12345'}).click();
    await follow.locator('.leaflet-tooltip').filter({hasText: 'Delayed check-in'}).waitFor();
    const focused = await follow.evaluate(() => window.selectedCheckinPoint);
    requireResult(focused[0] === 0 && focused[1] === 45.12345, 'The selected entry focused a different position.');
    const fullMap = url.replace('/app/follow.cfm?', '/app/follow-full-map.cfm?');
    await follow.goto(fullMap + encodeURIComponent(fixture.followToken));
    await follow.locator('.follow-reported-gps-pin').waitFor();
    await follow.goto(url + 'invalid-invitation');
    requireResult(!/45\.12345|27\.11111/.test(await follow.locator('body').innerText()), 'The revoked view displayed coordinates.');
    await page.goto(base + '/app/monitoring.cfm?floatPlanId=' + fixture.floatPlanId);
    const history = page.locator('.fpw-monitoring-history-card');
    await history.filter({hasText: '31.252520, -80.353530'}).waitFor();
    await history.filter({hasText: '27.111110, -82.222220'}).waitFor();
    await history.filter({hasText: '0.000000, 45.123450'}).waitFor();
    requireResult(await history.filter({hasText: 'No GPS with this check-in'}).count() === 1, 'Monitoring misreported the GPS-free check-in.');
    return {checkins: 4, withGps: 3, withoutGps: 1, offlineWebReplay: true, offlineCompanionReplay: true, map: true, fullMap: true, monitoring: true, inviteAccess: true};
  } finally {
    await visitor.close();
    await captain.close();
  }
}

test('a permitted web fix and a synchronized Companion fix reach the exact Follow entries', async ({browser, request}) => {
  test.setTimeout(120000);
  const base = process.env.FPW_GPS02_BASE || 'http://localhost:8500/fpw';
  if (!['localhost', '127.0.0.1'].includes(new URL(base).hostname)) throw new Error('Local test stack required.');
  const harness = base + '/tests/trip-preview-runner.cfm?confirm=RUN_TRIP_PREVIEW_TESTS&action=';
  const fixture = await (await request.get(harness + 'setup&activeScheduled=1')).json();
  if (!fixture.SUCCESS) throw new Error('The local disposable fixture endpoint is required.');
  try {
    await verifyFollowPositions(browser, base, fixture);
  } finally {
    const cleaned = await (await request.get(harness + 'cleanup&fixture=' + encodeURIComponent(fixture.fixture))).json();
    if (!cleaned.SUCCESS) throw new Error('Disposable fixture cleanup failed.');
  }
});
