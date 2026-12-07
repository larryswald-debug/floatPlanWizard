import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { runInNewContext } from 'node:vm';

const renderer = readFileSync(new URL('../assets/js/app/follow/followReportedGps.js', import.meta.url), 'utf8');
const now = Date.parse('2026-12-01T12:00:00Z');
class TestClock extends Date {
  static now() { return now; }
}

function report(age, source = 'MANUAL_COMPANION') {
  return {hasLocation: true, latitude: 36.5, longitude: -75.5, source,
    accuracyMeters: 15, capturedAtUtc: new Date(now - age).toISOString()};
}

async function openMap(first, mode = 'invite', invite = 'disposable-invite', withEntries = false) {
  const panel = Object.assign(new EventTarget(), {hidden: true, replaceChildren(...children) { this.children = children; }});
  const document = Object.assign(new EventTarget(), {hidden: false, getElementById: () => panel,
    createTextNode: text => ({textContent: text}),
    createElement: () => Object.assign(new EventTarget(), {textContent: '', setAttribute() {}})});
  const pins = new Set();
  const requests = [];
  const pans = [];
  const map = {panTo: coords => pans.push(coords)};
  const leaflet = {
    divIcon: options => options,
    marker(coords, options) {
      let tooltip;
      const pin = {options, coords, addTo() { pins.add(pin); return pin; }, remove() { pins.delete(pin); },
        setLatLng(next) { pin.coords = next; }, getLatLng: () => pin.coords,
        bindTooltip(content) { tooltip = {getContent: () => content, update() {}}; }, getTooltip: () => tooltip};
      return pin;
    }
  };
  let interval, delay, next = first;
  const window = Object.assign(new EventTarget(), {L: leaflet, FPW_BASE: '/fpw',
    fetch: async (url, options) => { requests.push({url, options}); const body = await next; return {ok: true, json: async () => body}; },
    setInterval(fn, ms) { interval = fn; delay = ms; return 1; }, clearInterval() { interval = undefined; },
    setTimeout() {return 2;}, clearTimeout() {}});
  runInNewContext(renderer, {window, document, Date: TestClock, AbortController});
  const entries = [];
  window.FPWFollowReportedGps.start(map, {id: 5, privacy_mode: mode}, invite, withEntries ? points => entries.push(points) : undefined);
  const settle = () => new Promise(resolve => setImmediate(resolve));
  await settle();
  return {pins, panel, requests, pans, entries, window, document, delay, settle,
    text: () => panel.children?.[0]?.textContent || '',
    refresh: async value => { next = value; await interval(); },
    replaceResponse(value) { next = value; }};
}

test('one pin follows the newest report and its accuracy and elapsed time without moving the map', async () => {
  const app = await openMap(report(299999));
  assert.equal(app.delay, 30000);
  assert.equal(app.pins.size, 1);
  const [first] = app.pins;
  assert.match(first.options.icon.html, /fill="#176ac0"/);
  assert.match(first.options.icon.html, /stroke="white"/);
  assert.match(app.text(), /Recently reported · 4 minutes ago/);
  assert.match(app.text(), /Captured .+Manual check-in \(Companion\) · Accuracy ±15 m/);
  for (const [age, expected] of [[300000, 'Last reported 5 minutes ago'], [1800000, 'Last reported 30 minutes ago'],
      [1800001, 'Older position — no recent GPS update · 30 minutes ago']]) {
    await app.refresh({...report(age, 'MANUAL_WEB'), latitude: 36.6});
    assert.equal(app.pins.size, 1);
    assert.equal([...app.pins][0], first);
    assert.equal(first.coords[0], 36.6);
    assert.ok(app.text().includes(expected));
    assert.match(app.text(), /Manual check-in \(website\)/);
    assert.equal(first.getTooltip().getContent().textContent, app.text());
  }
  assert.equal(app.pans.length, 0);
  app.panel.children[2].dispatchEvent(new Event('click'));
  assert.equal(app.pans[0], first.coords);
  await app.refresh(report(1000, 'MANUAL_WEB'));
  assert.match(app.text(), /Manual check-in \(website\)/);
  await app.refresh(report(0, 'AUTOMATIC'));
  assert.equal(app.pins.size, 0);
  await app.refresh({hasLocation: false});
  assert.equal(app.pins.size, 0);
  assert.equal(app.panel.hidden, true);
  assert.equal(app.text(), '');
});

test('only invite views request a position and send the token in a private POST', async () => {
  for (const [mode, token] of [['public', 'key'], ['password', 'key'], ['invite', '']]) {
    assert.equal((await openMap(report(0), mode, token)).requests.length, 0);
  }
  const app = await openMap(report(0));
  const {url, options} = app.requests[0];
  assert.ok(!url.includes('disposable-invite'));
  assert.equal(options.method, 'POST');
  assert.equal(options.cache, 'no-store');
  assert.equal(options.credentials, 'omit');
  assert.equal(options.referrerPolicy, 'no-referrer');
  assert.deepEqual(JSON.parse(options.body), {streamId: 5, invite: 'disposable-invite'});
});

test('a late response after hiding the page cannot restore withdrawn coordinates', async () => {
  const app = await openMap(report(1000));
  let finish;
  const pending = app.refresh(new Promise(resolve => { finish = resolve; }));
  app.document.hidden = true;
  app.document.dispatchEvent(new Event('visibilitychange'));
  assert.equal(app.pins.size, 0);
  assert.equal(app.requests.at(-1).options.signal.aborted, true);
  app.replaceResponse({hasLocation: false});
  app.document.hidden = false;
  app.document.dispatchEvent(new Event('visibilitychange'));
  await app.settle();
  finish(report(0));
  await pending;
  assert.equal(app.panel.hidden, true);
  assert.equal(app.pins.size, 0);
});

test('a revoked invitation clears both the visible Track Log positions and the map pin', async () => {
  const positions = {'checkin-17': {latitude: 0, longitude: -42}};
  const app = await openMap({...report(0), entries: positions}, 'invite', 'disposable-invite', true);
  assert.equal(JSON.parse(app.requests[0].options.body).includeEntries, true);
  assert.deepEqual(app.entries.at(-1), positions);
  assert.equal(app.pins.size, 1);
  await app.refresh({hasLocation: false, entries: {}});
  assert.deepEqual(Object.keys(app.entries.at(-1)), []);
  assert.equal(app.pins.size, 0);
});
