import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import vm from "node:vm";

const source = fs.readFileSync(new URL("../assets/js/app/floatplanWizard.js", import.meta.url), "utf8");
const eastern = "US/Eastern";
const basePlan = {
  FLOATPLANID: 25, ROUTE_INSTANCE_ID: 10, STATUS: "DRAFT",
  DEPARTURE_TIME: "2026-12-07 08:00:00", DEPARTURE_TIME_UTC: "2026-12-07 13:00:00",
  DEPARTURE_TIMEZONE: eastern, RETURN_TIMEZONE: eastern
};

function wizard({ plan = {}, legs = 1, suggest, save, bootstrap, options = {} }) {
  const window = {
    FPW_BASE: "/fpw", location: {pathname: "/fpw/app/dashboard.cfm", search: ""},
    Api: {suggestFloatPlanReturnTime: suggest, saveFloatPlan: save, getFloatPlanBootstrap: bootstrap}, validate: () => undefined,
    Vue: {createApp(definition) {
      const instance = definition.data();
      for (const [name, method] of Object.entries(definition.methods)) instance[name] = method.bind(instance);
      for (const [name, getter] of Object.entries(definition.computed)) {
        Object.defineProperty(instance, name, {get: getter.bind(instance)});
      }
      instance.$nextTick = callback => Promise.resolve().then(callback);
      return {mount: () => instance};
    }}
  };
  const document = {currentScript: null, getElementById: () => null, querySelector: () => null};
  class TestClock extends Date {
    constructor(...args) { super(...(args.length ? args : ["2026-12-01T00:00:00Z"])); }
  }
  vm.runInNewContext(source, {window, document, URLSearchParams, Date: TestClock});
  const app = window.FloatPlanWizard.init({...options, mountEl: {dataset: {}, innerHTML: "", addEventListener() {}}});
  app.routeDefaults.LEGS = Array.from({length: legs}, (_, index) => ({
    legOrder: index + 1, startName: "Port " + index, endName: "Port " + (index + 1)
  }));
  app.applySaveResponse({FLOATPLAN: {...basePlan, ...plan}});
  app.isLoading = false;
  return app;
}

function suggestion(local, utc) {
  return {SUGGESTED_RETURN_TIME: local, SUGGESTED_RETURN_TIMEZONE: eastern,
    SUGGESTED_RETURN_TIME_UTC: utc, SCHEDULED_LEGS: [{legOrder: 1, arrivalUtc: utc}]};
}

for (const legs of [1, 2]) {
  test(legs + "-leg zero-delay draft displays minutes and saves the precise projection through reopen", async () => {
    let preview;
    const app = wizard({legs, suggest: async payload => {
      preview = payload;
      return suggestion("2026-12-07 10:00:36", "2026-12-07T15:00:36Z");
    }});
    assert.equal(await app.requestRouteReturnSuggestion(), true);
    assert.equal(preview.DEPARTURE_TIME_UTC, "2026-12-07T13:00:00.000Z");
    assert.equal(app.fp.FLOATPLAN.RETURN_TIME, "2026-12-07T10:00");
    assert.match(app.scheduleByLeg[1].arrival, /10:00 AM EST/);
    const saved = app.buildSavePayload().FLOATPLAN;
    assert.equal(saved.RETURN_TIME, "2026-12-07 10:00:36");
    assert.equal(saved.RETURN_TIME_UTC, "2026-12-07T15:00:36.000Z");
    const reopened = wizard({legs, plan: saved});
    assert.equal(reopened.fp.FLOATPLAN.RETURN_TIME, "2026-12-07T10:00");
    assert.equal(reopened.buildSavePayload().FLOATPLAN.RETURN_TIME_UTC, saved.RETURN_TIME_UTC);
    assert.equal(reopened.buildSavePayload().FLOATPLAN.RETURN_TIME, saved.RETURN_TIME);
  });
  test(legs + "-leg zero-delay draft waits for the departure edit's queued preview before saving", async () => {
    let reply, saved;
    const app = wizard({legs, suggest: () => new Promise(resolve => { reply = resolve; }),
      save: payload => { saved = payload.FLOATPLAN; }});
    const first = app.requestRouteReturnSuggestion();
    reply(suggestion("2026-12-07 10:00:36", "2026-12-07T15:00:36Z"));
    await first;
    app.fp.FLOATPLAN.DEPARTURE_TIME = "2026-12-07T08:15";
    app.handleDepartureTimingChanged("DEPARTURE_TIME");
    const saving = app.saveCurrentPlan();
    await Promise.resolve();
    assert.equal(saved, undefined);
    reply(suggestion("2026-12-07 10:15:36", "2026-12-07T15:15:36Z"));
    await saving;
    assert.equal(saved.RETURN_TIME_UTC, "2026-12-07T15:15:36.000Z");
  });
}

test("validation and saving distinguish the two occurrences of an autumn local hour", async () => {
  let sent;
  const app = wizard({plan: {
    DEPARTURE_TIME: "2027-11-07 01:50:17", DEPARTURE_TIME_UTC: "2027-11-07 05:50:17"
  }, suggest: async payload => {
    sent = payload;
    return suggestion("2027-11-07 01:30:17", "2027-11-07T06:30:17Z");
  }});
  await app.requestRouteReturnSuggestion();
  assert.equal(sent.DEPARTURE_TIME, "2027-11-07 01:50:17");
  assert.equal(sent.DEPARTURE_TIME_UTC, "2027-11-07T05:50:17.000Z");
  assert.match(app.scheduleByLeg[1].arrival, /1:30 AM EST/);
  assert.equal(app.validateStep(2), true);
  const saved = app.buildSavePayload().FLOATPLAN;
  assert.equal(saved.DEPARTURE_TIME_UTC, "2027-11-07T05:50:17.000Z");
  assert.equal(saved.RETURN_TIME_UTC, "2027-11-07T06:30:17.000Z");
});

test("a saved captain return retains its exact local and UTC values when another suggestion arrives", async () => {
  const app = wizard({legs: 2, plan: {
    RETURN_TIME: "2027-11-07 01:45:23", RETURN_TIME_UTC: "2027-11-07 06:45:23"
  }, suggest: async () => suggestion("2026-12-07 10:00:36", "2026-12-07T15:00:36Z")});
  await app.requestRouteReturnSuggestion();
  assert.match(app.suggestedReturnLabel, /10:00 AM EST/);
  const saved = app.buildSavePayload().FLOATPLAN;
  assert.equal(saved.RETURN_TIME, "2027-11-07 01:45:23");
  assert.equal(saved.RETURN_TIME_UTC, "2027-11-07T06:45:23.000Z");
});

test("an outstanding zero-delay preview does not block saving a captain-declared return", async () => {
  let reply, saved;
  const app = wizard({legs: 2, plan: {
    RETURN_TIME: "2027-01-01 15:00:00", RETURN_TIME_UTC: "2027-01-01 20:00:00"
  }, suggest: () => new Promise(resolve => { reply = resolve; }),
  save: payload => { saved = payload.FLOATPLAN; }});
  const pending = app.requestRouteReturnSuggestion();
  await app.saveCurrentPlan();
  assert.equal(saved.RETURN_TIME_UTC, "2027-01-01T20:00:00.000Z");
  reply(suggestion("2026-12-07 10:00:36", "2026-12-07T15:00:36Z"));
  await pending;
  assert.equal(app.fp.FLOATPLAN.RETURN_TIME, "2027-01-01T15:00");
});

const declaredNoon = {RETURN_TIME: "2026-12-07 12:00:00", RETURN_TIME_UTC: "2026-12-07 17:00:00"};

function reschedule(app, departure) {
  app.fp.FLOATPLAN.DEPARTURE_TIME = departure;
  app.handleDepartureTimingChanged("DEPARTURE_TIME");
}

for (const totalSteps of [6, 7]) {
  test(totalSteps + "-step wizard waits for the revised ETA when departure equals the saved deadline", async () => {
    let finish, saved, previews = 0;
    const app = wizard({options: {totalSteps}, plan: declaredNoon,
      suggest: () => new Promise(resolve => { finish = resolve; }),
      save: payload => { saved = payload.FLOATPLAN; return payload; }});
    app.memberProfile.hasName = true;
    app.step = 2;
    reschedule(app, "2026-12-07T12:00");
    const next = app.nextStep();
    await Promise.resolve();
    assert.equal(app.step, 2);
    finish(suggestion("2026-12-07 14:00:36", "2026-12-07T19:00:36Z"));
    await next;
    assert.equal(app.step, 3);
    assert.match(app.statusMessage.message, /Declared return updated to .*2:00 PM EST/);
    app.step = totalSteps - 1;
    app.selectedRescueCenterId = 1;
    app.loadPdfPreview = () => { previews++; };
    await app.nextStep();
    assert.equal(previews, 1);
    assert.equal(saved.RETURN_TIME_UTC, "2026-12-07T19:00:36.000Z");
    assert.equal(wizard({plan: saved}).buildSavePayload().FLOATPLAN.RETURN_TIME_UTC, saved.RETURN_TIME_UTC);
  });
}

test("a reschedule preserves a still-valid declared deadline to the second even when the revised ETA is later", async () => {
  const app = wizard({plan: {RETURN_TIME: "2026-12-07 12:00:05", RETURN_TIME_UTC: "2026-12-07 17:00:05"},
    suggest: async () => suggestion("2026-12-07 14:00:36", "2026-12-07T19:00:36Z")});
  reschedule(app, "2026-12-07T12:00");
  await app.$nextTick();
  await app.routeReturnSuggestion.pending;
  assert.equal(app.validateStep(2), true);
  assert.match(app.suggestedReturnLabel, /2:00 PM EST/);
  assert.equal(app.buildSavePayload().FLOATPLAN.RETURN_TIME_UTC, "2026-12-07T17:00:05.000Z");
  assert.equal(app.statusMessage, null);
});

test("an immediate save keeps the revised leg times and the still-valid deadline in the open wizard", async () => {
  let finish, saved;
  const app = wizard({plan: declaredNoon, suggest: () => new Promise(resolve => { finish = resolve; }),
    save: payload => { saved = payload.FLOATPLAN; return payload; }});
  reschedule(app, "2026-12-07T11:00");
  const saving = app.saveCurrentPlan().then(response => app.applySaveResponse(response));
  await app.$nextTick();
  assert.equal(saved, undefined);
  finish(suggestion("2026-12-07 13:00:36", "2026-12-07T18:00:36Z"));
  await saving;
  assert.equal(saved.RETURN_TIME_UTC, "2026-12-07T17:00:00.000Z");
  assert.equal(app.scheduleByLeg[1].arrivalUtc, "2026-12-07T18:00:36Z");
});

test("an invalidated deadline is preserved on failed or unusable previews and can be retried from Step 2", async () => {
  let answer, saves = 0;
  const app = wizard({plan: declaredNoon, suggest: async () => {
    if (!answer) throw Error("Preview unavailable");
    return answer;
  }, save: () => { saves++; }});
  app.step = 2;
  app.memberProfile.hasName = true;
  reschedule(app, "2027-11-07T00:30");
  for (const response of [null, {}, suggestion("2027-11-07 00:30:00", "2027-11-07T04:30:00Z")]) {
    answer = response;
    await app.nextStep();
    assert.equal(app.step, 2);
    assert.match(app.fieldErrors.DEPARTURE_TIME, /Check the route/);
    assert.equal(app.fieldErrors.RETURN_TIME, undefined);
    assert.equal(app.buildSavePayload().FLOATPLAN.RETURN_TIME_UTC, "2026-12-07T17:00:00.000Z");
    await app.submitPlan();
    assert.equal(saves, 0);
  }
  answer = suggestion("2027-11-07 01:30:36", "2027-11-07T06:30:36Z");
  await app.nextStep();
  assert.equal(app.step, 3);
  assert.match(app.statusMessage.message, /1:30 AM EST/);
  assert.equal(app.buildSavePayload().FLOATPLAN.RETURN_TIME_UTC, "2027-11-07T06:30:36.000Z");
});

test("only the latest reschedule can replace the deadline, and later edits preserve it while valid", async () => {
  const replies = [];
  const app = wizard({plan: declaredNoon, suggest: () => new Promise(resolve => replies.push(resolve))});
  reschedule(app, "2026-12-08T08:00");
  await app.$nextTick();
  const first = app.routeReturnSuggestion.pending;
  reschedule(app, "2026-12-09T08:00");
  await app.$nextTick();
  const second = app.routeReturnSuggestion.pending;
  replies[1](suggestion("2026-12-09 10:00:36", "2026-12-09T15:00:36Z"));
  await second;
  replies[0](suggestion("2026-12-08 10:00:36", "2026-12-08T15:00:36Z"));
  await first;
  reschedule(app, "2026-12-09T09:00");
  await app.$nextTick();
  replies[2](suggestion("2026-12-09 11:00:36", "2026-12-09T16:00:36Z"));
  await app.routeReturnSuggestion.pending;
  assert.equal(app.buildSavePayload().FLOATPLAN.RETURN_TIME_UTC, "2026-12-09T15:00:36.000Z");
  assert.match(app.suggestedReturnLabel, /11:00 AM/);
});

test("an unlinked draft reports an invalidated deadline without a route estimate; active plans are excluded", async () => {
  let calls = 0;
  for (const status of ["DRAFT", "ACTIVE"]) {
    const app = wizard({plan: {...declaredNoon, STATUS: status, ROUTE_INSTANCE_ID: status === "DRAFT" ? 0 : 10},
      suggest: () => { calls++; }});
    app.memberProfile.hasName = true;
    app.step = 2;
    reschedule(app, "2026-12-08T08:00");
    await app.$nextTick();
    assert.equal(app.needsRescheduledReturn, status === "DRAFT");
    if (status === "DRAFT") {
      await app.nextStep();
      assert.equal(app.step, 2);
      assert.match(app.fieldErrors.DEPARTURE_TIME, /choose a departure before the saved return/);
    }
    assert.equal(app.fp.FLOATPLAN.RETURN_TIME, "2026-12-07T12:00");
  }
  assert.equal(calls, 0);
});

test("opening an existing draft alone never replaces its deadline", async () => {
  const app = wizard({plan: {...declaredNoon, DEPARTURE_TIME: "2026-12-08 08:00:00",
    DEPARTURE_TIME_UTC: "2026-12-08 13:00:00"},
    suggest: async () => suggestion("2026-12-08 10:00:36", "2026-12-08T15:00:36Z")});
  await app.requestRouteReturnSuggestion();
  assert.equal(app.needsRescheduledReturn, false);
  assert.equal(app.buildSavePayload().FLOATPLAN.RETURN_TIME_UTC, "2026-12-07T17:00:00.000Z");
  assert.equal(app.statusMessage, null);
});

test("a failed preview reports an actionable error even when the saved deadline still works", async () => {
  const app = wizard({plan: declaredNoon, suggest: async () => ({SUCCESS: false})});
  reschedule(app, "2026-12-07T09:00");
  await app.$nextTick();
  await app.routeReturnSuggestion.pending;
  assert.match(app.statusMessage.message, /Check the route and try again/);
  assert.equal(app.buildSavePayload().FLOATPLAN.RETURN_TIME_UTC, "2026-12-07T17:00:00.000Z");
});

test("a native captain edit at the displayed minute takes precedence over an in-flight recalculation", async () => {
  let reply;
  const app = wizard({legs: 2, suggest: () => new Promise(resolve => { reply = resolve; })});
  const first = app.requestRouteReturnSuggestion();
  reply(suggestion("2026-12-07 10:00:36", "2026-12-07T15:00:36Z"));
  await first;
  const recalculation = app.requestRouteReturnSuggestion();
  app.handleReturnTimeInput();
  reply(suggestion("2026-12-07 12:00:36", "2026-12-07T17:00:36Z"));
  await recalculation;
  const saved = app.buildSavePayload().FLOATPLAN;
  assert.equal(saved.RETURN_TIME, "2026-12-07T10:00");
  assert.equal(saved.RETURN_TIME_UTC, "2026-12-07T15:00:00.000Z");
});

test("automatic suggestions respect a different configured return zone on successive previews", async () => {
  const app = wizard({plan: {RETURN_TIMEZONE: "US/Central"}, suggest: async () =>
    suggestion("2026-12-07 10:00:36", "2026-12-07T15:00:36Z")});
  await app.requestRouteReturnSuggestion();
  await app.requestRouteReturnSuggestion();
  const saved = app.buildSavePayload().FLOATPLAN;
  assert.equal(app.fp.FLOATPLAN.RETURN_TIME, "2026-12-07T09:00");
  assert.equal(saved.RETURN_TIMEZONE, "US/Central");
  assert.equal(saved.RETURN_TIME_UTC, "2026-12-07T15:00:36.000Z");
  assert.equal(saved.RETURN_TIME, "2026-12-07T09:00:36");
});

test("a Step 2 departure zone edit synchronizes a saved return zone before the preview completes", async () => {
  let finishPreview;
  const app = wizard({legs: 2, plan: {
    RETURN_TIME: "2026-12-18 19:16:00", RETURN_TIME_UTC: "2026-12-19 00:16:00"
  }, suggest: () => new Promise(resolve => { finishPreview = resolve; })});
  for (const [zone, previewUtc, expectedUtc] of [
    ["US/Central", "2026-12-07T16:00:00Z", "2026-12-19T01:16:00.000Z"],
    ["US/Pacific", "2026-12-07T18:00:00Z", "2026-12-19T03:16:00.000Z"],
    ["US/Eastern", "2026-12-07T15:00:00Z", "2026-12-19T00:16:00.000Z"]
  ]) {
    app.fp.FLOATPLAN.DEPARTURE_TIMEZONE = zone;
    app.handleDepartureTimingChanged("DEPARTURE_TIMEZONE");
    assert.equal(app.fp.FLOATPLAN.RETURN_TIMEZONE, zone);
    await Promise.resolve();
    const pending = app.routeReturnSuggestion.pending;
    finishPreview({...suggestion("2026-12-07 10:00:00", previewUtc), SUGGESTED_RETURN_TIMEZONE: zone});
    await pending;
    const saved = app.buildSavePayload().FLOATPLAN;
    assert.equal(saved.RETURN_TIMEZONE, zone);
    assert.equal(app.fp.FLOATPLAN.RETURN_TIME, "2026-12-18T19:16");
    assert.equal(saved.RETURN_TIME_UTC, expectedUtc);
  }
});

test("an unlinked plan continues through the existing minute-based path without requesting a projection", async () => {
  let calls = 0;
  const app = wizard({plan: {ROUTE_INSTANCE_ID: 0, RETURN_TIME: "2026-12-07 11:00:00"},
    suggest: async () => { calls++; }});
  await app.requestRouteReturnSuggestion();
  assert.equal(calls, 0);
  const saved = app.buildSavePayload().FLOATPLAN;
  assert.equal(saved.RETURN_TIME, "2026-12-07T11:00");
  assert.equal(saved.RETURN_TIME_UTC, "2026-12-07T16:00:00.000Z");
});

function savedStay(legOrder, minutes) {
  return {legOrder, minutes, startName: "Port " + (legOrder - 1), endName: "Port " + legOrder};
}

function routePreview(arrivals, departures = []) {
  const finalUtc = arrivals.at(-1);
  const finalLocal = new Intl.DateTimeFormat("sv-SE", {timeZone: eastern, year: "numeric",
    month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", second: "2-digit",
    hourCycle: "h23"}).format(new Date(finalUtc));
  return {...suggestion(finalLocal, finalUtc), SCHEDULED_LEGS: arrivals.map((arrivalUtc, index) => ({
    legOrder: index + 1, arrivalUtc,
    departureUtc: departures[index] || (index ? arrivals[index - 1] : basePlan.DEPARTURE_TIME_UTC.replace(" ", "T") + "Z")
  }))};
}

async function openStay({arrival = "2026-12-07T15:00:36Z", final = "2026-12-07T18:00:36Z",
    plan = {}, suggest, save, legs = 2} = {}) {
  const app = wizard({legs, plan, save, suggest: suggest || (async () => routePreview([arrival, final]))});
  await app.requestRouteReturnSuggestion();
  return app;
}

const minutesAfter = (app, order = 1) => app.plannedDelayPayload().find(stay => stay.legOrder === order)?.minutes;
const departureDisplay = row => [row.departureDate, row.departureTime].join("T");

test("opening a zero-stay draft shows the precise arrival minute without a write or final-leg controls", async () => {
  let saves = 0;
  const app = await openStay({save: () => { saves++; }});
  assert.equal(app.plannedDelayRows.length, 1);
  assert.equal(departureDisplay(app.plannedDelayRows[0]), "2026-12-07T10:00");
  assert.equal(minutesAfter(app), 0);
  assert.equal(app.formatStayLength(app.plannedDelayRows[0].delayMinutes), "0 days, 0 hours, 0 minutes");
  assert.equal(app.plannedDelayEdited, false);
  assert.equal(saves, 0);
});

for (const arrival of ["2026-12-07T15:00:36Z", "2026-12-07T15:00:59.999999999Z"]) {
  test("selecting the arrival minute or five minutes later preserves precision for " + arrival, async () => {
    const app = await openStay({arrival});
    assert.equal(app.scheduleByLeg[1].arrivalUtc, arrival);
    const row = app.plannedDelayRows[0];
    await app.editPlannedDeparture(row, "departureTime", "10:00");
    assert.equal(minutesAfter(app), 0);
    assert.equal(app.plannedDelayError, "");
    await app.editPlannedDeparture(row, "departureTime", "10:05");
    assert.equal(minutesAfter(app), 5);
    assert.equal(app.plannedDelayError, "");
  });
}

test("a departure one minute before arrival is inline-invalid and blocks both saving and reviewing", async () => {
  let saves = 0;
  const app = await openStay({save: () => { saves++; }});
  const row = app.plannedDelayRows[0];
  await app.editPlannedDeparture(row, "departureTime", "09:59");
  assert.equal(row.error, "Planned departure cannot be earlier than the projected arrival.");
  assert.equal(row.departureTime, "09:59");
  assert.equal(app.validateStep(5), false);
  await assert.rejects(app.saveCurrentPlan());
  assert.equal(saves, 0);
  await app.editPlannedDeparture(row, "departureTime", "");
  assert.ok(row.error);
  assert.equal(row.departureTime, "");
  assert.equal(app.validateStep(5), false);
});

for (const [description, arrival, date, time, expected] of [
  ["same-day", "2026-12-07T16:00:00Z", "2026-12-07", "16:00", 300],
  ["overnight", "2026-12-07T20:00:00Z", "2026-12-08", "09:00", 1080],
  ["multi-day", "2026-12-07T20:25:36Z", "2026-12-10", "09:00", 3935],
  ["spring clock change", "2027-03-14T04:30:36Z", "2027-03-14", "03:30", 180],
  ["autumn clock change", "2027-11-07T03:30:36Z", "2027-11-07", "02:30", 240]
]) {
  test("planned stay counts elapsed minutes across " + description, async () => {
    const app = await openStay({arrival, final: new Date(Date.parse(arrival) + 86400000).toISOString()});
    const row = app.plannedDelayRows[0];
    await app.editPlannedDeparture(row, "departureDate", date);
    await app.editPlannedDeparture(row, "departureTime", time);
    assert.equal(minutesAfter(app), expected);
    assert.equal(row.error, "");
  });
}

test("a skipped local departure stays invalid until corrected", async () => {
  const app = await openStay({arrival: "2027-03-14T06:30:36Z", final: "2027-03-14T08:00:36Z"});
  const row = app.plannedDelayRows[0];
  await app.editPlannedDeparture(row, "departureTime", "02:30");
  assert.ok(row.error);
  assert.equal(app.itineraryLegs[0].plannedDepartureUtcLabel, "");
  assert.equal(row.departureTime, "02:30");
  assert.equal(app.validateStep(5), false);
  await app.editPlannedDeparture(row, "departureTime", "03:30");
  assert.equal(minutesAfter(app), 60);
  assert.equal(row.error, "");
  assert.equal(app.itineraryLegs[0].plannedDepartureUtcLabel, "Mar 14, 07:30 UTC");
});

test("the selected same minute retains its known second occurrence on the autumn change", async () => {
  const app = await openStay({arrival: "2027-11-07T06:30:36Z", final: "2027-11-07T08:00:36Z"});
  const row = app.plannedDelayRows[0];
  await app.editPlannedDeparture(row, "departureTime", "01:30");
  assert.equal(minutesAfter(app), 0);
  assert.equal(row.error, "");
});

test("a new repeated minute follows the existing draft route departure convention", async () => {
  const app = await openStay({arrival: "2027-11-07T04:30:36Z", final: "2027-11-07T08:00:36Z"});
  const row = app.plannedDelayRows[0];
  await app.editPlannedDeparture(row, "departureTime", "01:30");
  assert.equal(minutesAfter(app), 60);
  assert.equal(row.error, "");
});

test("saved stays and the captain deadline survive three save/reopen round trips without drift", async () => {
  let plan = {RETURN_TIME: "2026-12-17 20:10:52", RETURN_TIME_UTC: "2026-12-18 01:10:52",
    PLANNED_LEG_DELAYS: [savedStay(1, 3935)]};
  let saves = 0;
  for (let i = 0; i < 3; i++) {
    const app = await openStay({arrival: "2026-12-07T20:25:36.123456Z", final: "2026-12-10T18:00:36.123456Z", plan,
      save: payload => { saves++; plan = payload.FLOATPLAN; }});
    assert.equal(saves, i);
    const row = app.plannedDelayRows[0];
    assert.equal(departureDisplay(row), "2026-12-10T09:00");
    assert.equal(minutesAfter(app), 3935);
    assert.equal(app.formatStayLength(row.delayMinutes), "2 days, 17 hours, 35 minutes");
    await app.saveCurrentPlan();
    assert.equal(plan.PLANNED_LEG_DELAYS[0].minutes, 3935);
    assert.equal(plan.RETURN_TIME, "2026-12-17 20:10:52");
    assert.equal(plan.RETURN_TIME_UTC, "2026-12-18T01:10:52.000Z");
  }
});

function threeLegReply(payload) {
  // A table of independent server replies keeps the scheduler out of the Wizard harness.
  const delays = payload.PLANNED_LEG_DELAYS.map(row => row.minutes).join(",");
  const stops = {
    "0,0": ["16:00", "17:00"], "0,60": ["16:00", "18:00"],
    "30,60": ["16:30", "18:30"], "30,0": ["16:30", "17:30"], "30,30": ["16:30", "18:00"],
    "90,30": ["17:30", "19:00"], "90,0": ["17:30", "18:30"],
    "0,45": ["16:00", "17:45"], "30,45": ["16:30", "18:15"]
  };
  assert.ok(stops[delays], "Unexpected fixture delay pair " + delays);
  return routePreview(["15:00", ...stops[delays]].map(time => "2026-12-07T" + time + ":36Z"));
}

test("an explicit downstream departure retains its selected minute and revalidates after upstream edits", async () => {
  const app = await openStay({legs: 3, suggest: async payload => threeLegReply(payload)});
  const [upstream, downstream] = app.plannedDelayRows;
  await app.editPlannedDeparture(downstream, "departureTime", "12:00");
  assert.equal(minutesAfter(app, 2), 60);
  await app.editPlannedDeparture(upstream, "departureTime", "10:30");
  assert.equal(downstream.departureTime, "12:00");
  assert.equal(minutesAfter(app, 2), 30);
  assert.match(app.scheduleByLeg[2].arrival, /11:30 AM/);
  assert.match(app.suggestedReturnLabel, /1:00 PM/);
  await app.editPlannedDeparture(upstream, "departureTime", "11:30");
  assert.equal(downstream.departureTime, "12:00");
  assert.equal(downstream.error, "Planned departure cannot be earlier than the projected arrival.");
  assert.equal(app.validateStep(5), false);
  await app.editPlannedDeparture(upstream, "departureTime", "10:30");
  assert.equal(downstream.error, "");
  assert.equal(downstream.departureTime, "12:00");
  assert.equal(minutesAfter(app, 2), 30);
});

test("an untouched downstream departure moves with its saved delay after upstream edits", async () => {
  const app = await openStay({legs: 3, plan: {PLANNED_LEG_DELAYS: [savedStay(2, 45)]},
    suggest: async payload => threeLegReply(payload)});
  const [upstream, downstream] = app.plannedDelayRows;
  assert.equal(downstream.departureTime, "11:45");
  assert.equal(app.itineraryLegs[1].plannedDepartureUtcLabel, "Dec 7, 16:45 UTC");
  await app.editPlannedDeparture(upstream, "departureTime", "10:30");
  assert.equal(downstream.departureTime, "12:15");
  assert.equal(minutesAfter(app, 2), 45);
  assert.match(app.suggestedReturnLabel, /1:15 PM/);
  assert.equal(app.itineraryLegs[1].arrivalUtcLabel, "Dec 7, 16:30 UTC");
  assert.equal(app.itineraryLegs[1].plannedDepartureUtcLabel, "Dec 7, 17:15 UTC");
  assert.equal(app.suggestedReturnUtcLabel, "Dec 7, 18:15 UTC");
});

test("automatic overnight timing does not become additional stored stay", async () => {
  const arrivals = ["2026-12-07T19:30:36Z", "2026-12-08T14:30:36Z"];
  const app = await openStay({suggest: async () => routePreview(arrivals,
    ["2026-12-07T13:00:36Z", "2026-12-08T13:00:36Z"])});
  assert.equal(departureDisplay(app.plannedDelayRows[0]), "2026-12-07T14:30");
  assert.equal(app.plannedDelayRows[0].hasOvernightWait, true);
  assert.equal(app.itineraryLegs[0].plannedDepartureUtcLabel, "Dec 7, 19:30 UTC");
  assert.equal(app.itineraryLegs[0].overnightDepartureUtcLabel, "Dec 8, 13:00 UTC");
  assert.equal(app.itineraryLegs[1].originDepartureUtcLabel, "Dec 8, 13:00 UTC");
  assert.equal(minutesAfter(app), 0);
  assert.match(app.suggestedReturnLabel, /9:30 AM EST/);
});

test("a stale server reply cannot restore an older stay or suggested return", async () => {
  const pending = [];
  const firstArrival = "2026-12-07T15:00:36Z";
  const app = await openStay({suggest: payload => {
    if (!payload.PLANNED_LEG_DELAYS[0].minutes) return Promise.resolve(routePreview([firstArrival, "2026-12-07T17:00:36Z"]));
    return new Promise(resolve => pending.push(resolve));
  }});
  const row = app.plannedDelayRows[0];
  const first = app.editPlannedDeparture(row, "departureTime", "10:05");
  const second = app.editPlannedDeparture(row, "departureTime", "10:10");
  assert.equal(pending.length, 2);
  pending[1](routePreview([firstArrival, "2026-12-07T17:10:36Z"]));
  await second;
  pending[0](routePreview([firstArrival, "2026-12-07T17:05:36Z"]));
  await first;
  assert.equal(row.departureTime, "10:10");
  assert.equal(minutesAfter(app), 10);
  assert.match(app.suggestedReturnLabel, /12:10 PM/);
});

test("a saved one-hour stay spanning two displayed 01:30s retains the later occurrence on edit", async () => {
  const app = await openStay({arrival: "2027-11-07T05:30:36.012345Z", final: "2027-11-07T08:00:36.012345Z",
    plan: {PLANNED_LEG_DELAYS: [savedStay(1, 60)]}});
  const row = app.plannedDelayRows[0];
  assert.equal(row.departureTime, "01:30");
  await app.editPlannedDeparture(row, "departureTime", "01:30");
  assert.equal(minutesAfter(app), 60);
  assert.equal(row.error, "");
  assert.match(app.itineraryLegs[0].arrival, /1:30 AM EDT/);
  assert.match(app.itineraryLegs[0].plannedDeparture, /1:30 AM EST/);
  assert.equal(app.itineraryLegs[0].arrivalUtcLabel, "Nov 7, 05:30 UTC");
  assert.equal(app.itineraryLegs[0].plannedDepartureUtcLabel, "Nov 7, 06:30 UTC");
});

test("Review and Back keep a downstream departure explicitly chosen in this editing session", async () => {
  let saves = 0;
  const app = await openStay({legs: 3, suggest: async payload => threeLegReply(payload),
    save: payload => { saves++; return payload; }});
  app.memberProfile.hasName = true;
  app.loadPdfPreview = () => {};
  app.step = 5;
  await app.editPlannedDeparture(app.plannedDelayRows[1], "departureTime", "12:00");
  await app.nextStep();
  assert.equal(saves, 1);
  assert.equal(app.step, 6);
  app.prevStep();
  assert.equal(app.step, 5);
  await app.editPlannedDeparture(app.plannedDelayRows[0], "departureTime", "10:30");
  assert.equal(app.plannedDelayRows[1].departureTime, "12:00");
  assert.equal(minutesAfter(app, 2), 30);
});

test("collapsed itinerary shows server times and expands an invalid intermediate stop on Review", async () => {
  const app = await openStay();
  assert.equal(app.itineraryLegs.length, 2);
  assert.equal(app.itineraryLegs[1].stop, undefined);
  assert.match(app.itineraryLegs[1].arrival, /1:00 PM EST/);
  assert.equal(Object.keys(app.expandedItineraryLegs).length, 0);
  const stop = app.itineraryLegs[0].stop;
  await app.editPlannedDeparture(stop, "departureTime", "10:05");
  assert.match(app.itineraryLegs[0].plannedDeparture, /10:05 AM EST/);
  assert.equal(Object.keys(app.expandedItineraryLegs).length, 0);
  await app.editPlannedDeparture(stop, "departureTime", "09:59");
  assert.equal(app.validateStep(5), false);
  assert.equal(app.expandedItineraryLegs[1], true);
});

test("single-leg draft displays the next UTC date at midnight independently of the captain return", async () => {
  const manual = "2026-12-11 20:00:00";
  const app = wizard({legs: 1, plan: {RETURN_TIME: manual, RETURN_TIME_UTC: "2026-12-12 01:00:00"},
    suggest: async () => routePreview(["2026-12-08T00:00:36Z"])});
  await app.requestRouteReturnSuggestion();
  assert.equal(app.itineraryLegs.length, 1);
  assert.match(app.itineraryLegs[0].arrival, /Dec 7, 7:00 PM EST/);
  assert.equal(app.itineraryLegs[0].arrivalUtcLabel, "Dec 8, 00:00 UTC");
  assert.equal(app.suggestedReturnUtcLabel, "Dec 8, 00:00 UTC");
  assert.equal(app.itineraryLegs[0].stop, undefined);
  assert.equal(app.buildSavePayload().FLOATPLAN.RETURN_TIME, manual);
});

test("private leg notes survive timing refreshes and send only changed notes on an explicit save", async () => {
  const legs = [72, 31].map((id, index) => ({
    routeInstanceLegId: id, legOrder: index + 1, startName: "Harbor " + index, endName: "Harbor " + (index + 1)
  }));
  let previews = 0, saves = 0, rejectSave = true;
  const app = wizard({
    legs: 2, bootstrap: async () => ({
      ROUTE_DEFAULTS: {IS_FROM_ROUTE: true, LEGS: legs}, FLOATPLAN: basePlan,
      LEG_NOTES: [{ROUTEINSTANCELEGID: 31, NOTETEXT: "Original final leg note"}]
    }),
    suggest: async payload => {
      previews++;
      assert.equal(Object.hasOwn(payload, "LEG_NOTES"), false);
      assert.equal(JSON.stringify(payload).includes("Private"), false);
      return routePreview(["2026-12-07T15:00:36Z", "2026-12-07T18:00:36Z"]);
    },
    save: async () => {
      saves++;
      if (rejectSave) throw new Error("Save failed");
      return {FLOATPLAN: basePlan};
    }
  });
  app.loadBootstrap();
  await new Promise(resolve => setImmediate(resolve));
  const [intermediate, final] = app.itineraryLegs;
  assert.equal(final.note.text, "Original final leg note");
  assert.equal(intermediate.note.text, "");
  assert.equal(app.buildSavePayload().FLOATPLAN.LEG_NOTES, undefined);
  const beforeEditing = previews;
  app.editLegNote(intermediate.note, {value: "Private ⚓\nDock 2"});
  app.editLegNote(final.note, {value: ""});
  app.expandedItineraryLegs[2] = true;
  app.expandedItineraryLegs[2] = false;
  assert.equal(previews, beforeEditing);
  assert.equal(saves, 0);
  await app.requestRouteReturnSuggestion();
  assert.equal(app.itineraryLegs[0].note.text, "Private ⚓\nDock 2");
  const changes = () => JSON.parse(JSON.stringify(app.buildSavePayload().FLOATPLAN.LEG_NOTES));
  const expected = [{routeInstanceLegId: 72, noteText: "Private ⚓\nDock 2"}, {routeInstanceLegId: 31, noteText: ""}];
  assert.deepEqual(changes(), expected);
  await assert.rejects(app.saveCurrentPlan(), /Save failed/);
  assert.deepEqual(changes(), expected);
  rejectSave = false;
  app.applySaveResponse(await app.saveCurrentPlan());
  assert.equal(saves, 2);
  assert.equal(app.buildSavePayload().FLOATPLAN.LEG_NOTES, undefined);
  assert.equal(app.itineraryLegs[0].note.text, "Private ⚓\nDock 2");
  assert.equal(app.itineraryLegs[1].note.text, "");
});

test("leg note entry counts Unicode characters and preserves text after a paste at the limit", () => {
  const app = wizard({});
  const note = {text: ""};
  const prefix = "🛥".repeat(999);
  const input = {value: prefix + "XY!", selectionStart: prefix.length + 2,
    setSelectionRange(start, end) { assert.equal(start, end); this.selectionStart = start; }};
  app.editLegNote(note, input);
  assert.equal(note.text, prefix + "!");
  assert.equal(input.value, note.text);
  assert.equal(input.selectionStart, prefix.length);
  assert.equal(app.noteLength(note.text), 1000);
});

function navigationWizard(totalSteps, save) {
  const app = wizard({options: {totalSteps, contactStep: totalSteps - 2}, save});
  app.memberProfile.hasName = true;
  app.selectedRescueCenterId = 1;
  app.fp.CONTACTS = [{CONTACTID: 1}];
  return app;
}

for (const totalSteps of [6, 7]) {
  test(totalSteps + "-step wizard opens only completed steps and makes no extra save", async () => {
    let saves = 0;
    const app = navigationWizard(totalSteps, () => { saves++; });
    for (let current = 1; current <= totalSteps; current++) {
      assert.equal(app.step, current);
      for (let target = 1; target <= totalSteps; target++) {
        assert.equal(app.isStepComplete(target), target < current);
      }
      await app.goToCompletedStep(totalSteps);
      assert.equal(app.step, current);
      if (current < totalSteps) await app.nextStep();
    }
    await app.goToCompletedStep(2);
    assert.equal(app.step, 2);
    assert.equal(app.isStepComplete(2), false);
    await app.goToCompletedStep(totalSteps);
    assert.equal(app.step, 2);
    await app.goToCompletedStep(totalSteps - 1);
    assert.equal(app.step, totalSteps - 1);
    assert.equal(saves, 0);
  });
}

test("reopening at an existing step grants earlier steps only after the profile check", async () => {
  for (const firstName of ["Lee", ""]) {
    const app = wizard({
      options: {planId: 25, startStep: 4},
      bootstrap: async () => ({FLOATPLAN: basePlan, MEMBER_PROFILE: {FNAME: firstName}})
    });
    assert.equal(app.isStepComplete(3), false);
    app.loadBootstrap();
    await new Promise(resolve => setImmediate(resolve));
    assert.equal(app.step, firstName ? 4 : 1);
    assert.equal(app.isStepComplete(3), Boolean(firstName));
    assert.equal(app.isStepComplete(4), false);
  }
});

test("failed Next does not complete a step and a forward shortcut cannot bypass an invalid intermediate step", async () => {
  const app = navigationWizard(6);
  await app.nextStep();
  await app.nextStep();
  app.selectedRescueCenterId = 0;
  await app.nextStep();
  assert.equal(app.step, 3);
  await app.goToCompletedStep(1);
  assert.equal(app.step, 1);
  assert.equal(app.isStepComplete(3), false);
  await app.goToCompletedStep(3);
  assert.equal(app.step, 1);

  app.selectedRescueCenterId = 1;
  for (let step = 1; step < 5; step++) await app.nextStep();
  assert.equal(app.step, 5);
  await app.goToCompletedStep(3);
  app.selectedRescueCenterId = 0;
  await app.goToCompletedStep(1);
  assert.equal(app.step, 1);
  await app.goToCompletedStep(4);
  assert.notEqual(app.step, 4);
  assert.equal(app.getError("RESCUE_AUTHORITY_SELECTION"), "Select a rescue authority.");
  assert.equal(app.isStepComplete(5), false);
  app.selectedRescueCenterId = 1;
  await app.goToCompletedStep(4);
  assert.equal(app.step, 4);
});

test("direct navigation ignores a second click and further jumps during an existing transition", async () => {
  const app = navigationWizard(6);
  await app.nextStep();
  await app.nextStep();
  await app.goToCompletedStep(1, {detail: 2});
  assert.equal(app.step, 3);
  app.stepMotion = -1;
  await app.goToCompletedStep(1);
  assert.equal(app.step, 3);
  app.stepMotion = 0;
  await app.goToCompletedStep(1);
  assert.equal(app.step, 1);
});
