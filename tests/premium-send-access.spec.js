const { test: base, expect } = require("@playwright/test");

// The existing local fixture grants one credit to "regular" and none to "basic".
function localUrl(value) {
  const url = new URL(value);
  if (url.protocol !== "http:" || !["localhost", "127.0.0.1", "[::1]"].includes(url.hostname)) {
    throw new Error("Premium Send integration requires a loopback app and MailHog.");
  }
  return value.replace(/\/$/, "");
}
const app = localUrl(process.env.FPW_TEST_BASE_URL || "http://localhost:8500/fpw");
const inbox = localUrl(process.env.FPW_TEST_MAILHOG_URL || "http://localhost:8025");
const fixtureUrl = app + "/tests/member-profile-name-browser-fixture.cfm?confirm=RUN_MEMBER_NAME_BROWSER";
const field = (object, key) => object[key] ?? object[key.toUpperCase()];

async function messages(request, email) {
  const response = await request.get(inbox + "/api/v2/search", { params: { kind: "to", query: email } });
  expect(response.ok()).toBe(true);
  const { items } = await response.json();
  for (const item of items) {
    expect(item.To.map(person => person.Mailbox + "@" + person.Domain)).toEqual([email]);
  }
  return items;
}

const test = base.extend({
  captains: async ({ request }, use) => {
    const probe = await request.get(app + "/tests/auth-mail-safety-probe.cfm?confirm=READ_AUTH_MAIL_SAFETY");
    expect((await probe.json()).SAFE_LOCAL_MAIL, "ColdFusion must be configured to use local MailHog").toBe(true);
    const response = await request.post(fixtureUrl + "&action=prepare", { timeout: 60000 });
    const fixture = await response.json();
    expect(field(fixture, "ok")).toBe(true);
    const members = field(fixture, "members");
    try {
      await use(fixture);
    } finally {
      try {
        for (const member of Object.values(members)) {
          for (const mail of await messages(request, field(member, "email"))) {
            expect((await request.delete(inbox + "/api/v1/messages/" + encodeURIComponent(mail.ID))).ok()).toBe(true);
          }
        }
      } finally {
        const cleanup = await request.post(fixtureUrl + "&action=cleanup&runKey=" + field(fixture, "runKey"), {
          timeout: 60000,
          headers: { "X-FPW-Member-Name-Token": field(fixture, "token") }
        });
        const result = await cleanup.json();
        expect(field(result, "ok"), "fixture accounts, records and generated PDFs must be cleaned up").toBe(true);
      }
    }
  }
});

test.describe.configure({ timeout: 120000 });

async function inspectPlan(request, fixture, id) {
  const response = await request.post(fixtureUrl + "&action=inspect&runKey=" + field(fixture, "runKey"), {
    headers: { "X-FPW-Member-Name-Token": field(fixture, "token") }
  });
  const state = await response.json();
  expect(field(state, "ok")).toBe(true);
  const plan = field(state, "plans").find(row => Number(field(row, "floatPlanId")) === Number(id));
  expect(plan).toBeDefined();
  return { plan, pdfCount: field(state, "pdfCount") };
}

async function bootstrap(page, id) {
  const r = await page.request.get(app + "/api/v1/floatplan.cfc", { params: { method: "handle", action: "bootstrap", id } });
  const data = await r.json();
  expect(data.SUCCESS).toBe(true);
  return data;
}

async function prepareDraft(page, captains, slot, stayMinutes = 0) {
  const member = field(field(captains, "members"), slot);
  const email = field(member, "email"), name = field(member, "planName");
  await page.goto(app + "/app/login.cfm", { waitUntil: "domcontentloaded" });
  await page.waitForFunction(() => typeof window.Api?.login === "function");
  const login = await page.evaluate(({ email, password }) => window.Api.login(email, password), {
    email, password: field(captains, "password")
  });
  expect(login.SUCCESS).toBe(true);
  const named = await page.evaluate(() => window.Api.updateProfileName({ fName: "Test", lName: "Captain" }));
  expect(named.SUCCESS).toBe(true);

  async function post(family, action, body) {
    const r = await page.request.post(app + "/api/v1/" + family + ".cfc", {
      params: ["floatplan", "routeBuilder"].includes(family) ? { method: "handle", action } : { method: "handle" },
      data: { ...body, action }
    });
    const data = await r.json();
    expect(data.SUCCESS, family + "/" + action + ": " + (data.MESSAGE || data.ERROR || "")).toBe(true);
    return data;
  }
  const vessel = (await post("vessel", "save", {
    vessel: { VESSELNAME: "Test vessel", TYPE: "Power", LENGTH: "24", COLOR: "White", MAX_SPEED: "10", FUEL_CAPACITY: "80" }
  })).VESSELID;
  const contact = (await post("contact", "save", { contact: { CONTACTNAME: "Local shore contact", PHONE: "727-555-0123", EMAIL: email } })).CONTACTID;
  const operator = (await post("operator", "save", { operator: { OPERATORNAME: "Test captain" } })).OPERATORID;
  const start = (await post("waypoint", "save", { waypoint: { WAYPOINTNAME: "Test harbor", LATITUDE: "27.95", LONGITUDE: "-82.46" } })).WAYPOINTID;
  const end = (await post("waypoint", "save", { waypoint: { WAYPOINTNAME: "Test marina", LATITUDE: "27.96", LONGITUDE: "-82.45" } })).WAYPOINTID;
  const route = field((await post("routeBuilder", "createUserRoute", { route_name: name })).DATA, "route_id");
  await post("routeBuilder", "setUserRouteStartWaypoint", { route_id: route, start_waypoint_id: start });
  const legs = field((await post("routeBuilder", "addWaypointLegToUserRoute", { route_id: route, end_waypoint_id: end })).DATA, "legs");
  await post("routeBuilder", "saveRouteLegOverrideGeometry", {
    route_id: route, route_leg_id: field(legs[0], "route_leg_id"),
    points: [{ lat: 27.95, lon: -82.46 }, { lat: 27.955, lon: -82.454 }, { lat: 27.96, lon: -82.45 }]
  });
  if (stayMinutes) {
    const returnLegs = field((await post("routeBuilder", "addWaypointLegToUserRoute", { route_id: route, end_waypoint_id: start })).DATA, "legs");
    await post("routeBuilder", "saveRouteLegOverrideGeometry", {
      route_id: route, route_leg_id: field(returnLegs[1], "route_leg_id"),
      points: [{ lat: 27.96, lon: -82.45 }, { lat: 27.955, lon: -82.454 }, { lat: 27.95, lon: -82.46 }]
    });
  }
  const departure = new Date(Date.now() + 36 * 3600000).toISOString();
  const arrival = new Date(Date.now() + 48 * 3600000).toISOString();
  const generated = await post("routeBuilder", "routegen_generate", {
    route_type: "my_route", route_id: route, route_name: name, selected_vessel_id: vessel,
    speed_kn: 10, cruising_speed: 10, underway_hours_per_day: 6.5, start_date: departure.slice(0, 10)
  });
  const draft = await post("routeBuilder", "buildFloatPlansFromRoute", { routeInstanceId: generated.ROUTE_INSTANCE_ID, vesselId: vessel });
  const id = draft.FLOATPLAN_IDS[0];
  const initial = await bootstrap(page, id);
  const plannedStops = stayMinutes ? [{ ...initial.ROUTE_DEFAULTS.LEGS[0], minutes: stayMinutes }] : [];
  await post("floatplan", "save", {
    FLOATPLAN: {
      ...initial.FLOATPLAN, FLOATPLANID: id, NAME: name, VESSELID: vessel, OPERATORID: operator, OPERATOR_HAS_PFD: true,
      EMAIL: email, RESCUE_CENTERID: -1, RESCUE_AUTHORITY: "N/A - Call 911", RESCUE_AUTHORITY_PHONE: "911",
      DEPARTING_FROM: "Test harbor", RETURNING_TO: "Test marina", DO_NOT_SEND: false,
      DEPARTURE_TIME: departure.slice(0, 19), DEPARTURE_TIMEZONE: "UTC", DEPARTURE_TIME_UTC: departure,
      ...(stayMinutes ? { PLANNED_LEG_DELAYS: plannedStops } : {}),
      RETURN_TIME: arrival.slice(0, 19), RETURN_TIMEZONE: "UTC", RETURN_TIME_UTC: arrival
    },
    CONTACTS: [{ CONTACTID: contact, SORT_ORDER: 1 }], PASSENGERS: [],
    WAYPOINTS: initial.PLAN_WAYPOINTS.length ? initial.PLAN_WAYPOINTS : initial.ROUTE_DEFAULTS.WAYPOINT_SELECTIONS
  });
  const state = await bootstrap(page, id);
  expect(state.FLOATPLAN.STATUS.toUpperCase()).toBe("DRAFT");
  expect(field(state.PREMIUM_SEND_RECEIPT, "found")).toBe(false);
  return { id, email, name, access: state.MEMBER_ACCESS };
}

test("activation preserves the wizard's planned waypoint departure as a fixed UTC timestamp", async ({ page, captains }) => {
  const { id } = await prepareDraft(page, captains, "regular", 480);
  const draft = (await bootstrap(page, id)).FLOATPLAN;
  const suggestion = await page.request.post(app + "/api/v1/floatplan.cfc?method=handle", {
    data: { action: "suggestreturntime", floatPlanId: id, FLOATPLAN: draft }
  });
  const itinerary = await suggestion.json();
  expect(itinerary.SUCCESS).toBe(true);
  const [inbound, outbound] = itinerary.SCHEDULED_LEGS;
  const departure = field(outbound, "departureUtc");
  expect(Date.parse(departure) - Date.parse(field(inbound, "arrivalUtc"))).toBe(480 * 60000);
  const send = await page.request.post(app + "/api/v1/floatplan.cfc?method=handle", { data: { action: "send", floatPlanId: id } });
  expect((await send.json()).SUCCESS).toBe(true);
  const filed = (await bootstrap(page, id)).FLOATPLAN;
  expect(filed.STATUS).toMatch(/^active$/i);
  expect(field(filed.PLANNED_LEG_DELAYS[0], "plannedDepartureUtc")).toBe(departure);
  expect(field(filed.PLANNED_LEG_DELAYS[0], "minutes")).toBe(480);
  expect(filed.RETURN_TIME_UTC).toBe(draft.RETURN_TIME_UTC);
});

test("Premium Send returns the original access denial to an authenticated captain without a credit", async ({ page, captains }) => {
  const { id, email, access } = await prepareDraft(page, captains, "basic");
  expect(field(access, "canSendPremiumFloatPlan")).toBe(false);
  expect(field(access, "premiumSendCreditCount")).toBe(0);
  const response = await page.request.post(app + "/api/v1/floatplan.cfc?method=handle", { data: { action: "send", floatPlanId: id } });
  expect(response.status()).toBe(200);
  const denial = await response.json();
  const code = "PREMIUM_SEND_ACCESS_REQUIRED";
  const message = "Buy one Premium Trip or join a monthly or annual membership to use Premium Save and Send.";
  expect(denial).toMatchObject({ AUTH: true, SUCCESS: false, STATUS_CODE: 403, ERROR: { CODE: code, MESSAGE: message } });
  expect(field(denial, "errorCode")).toBe(code);
  expect(field(denial, "message")).toBe(message);
  const options = field(denial, "upgradeOptions");
  expect(Object.keys(options)).toHaveLength(3);
  for (const key of ["oneTrip", "monthly", "annual"]) expect(field(options, key)).toBe(true);
  const state = await bootstrap(page, id);
  expect(state.FLOATPLAN.STATUS.toUpperCase()).toBe("DRAFT");
  expect(field(state.PREMIUM_SEND_RECEIPT, "found")).toBe(false);
  const { plan, pdfCount } = await inspectPlan(page.request, captains, id);
  expect(Number(field(plan, "premium_send_denials"))).toBe(1);
  expect(Number(field(plan, "activated"))).toBe(0);
  expect(Number(field(plan, "initially_sent"))).toBe(0);
  expect(Number(field(plan, "monitoring_rows"))).toBe(0);
  expect(pdfCount).toBe(0);
  expect(await messages(page.request, email)).toHaveLength(0);
});

function wizardResponse(page, action) {
  return page.waitForResponse(r => r.url().includes("/api/v1/floatplan.cfc") &&
    r.request().method() === "POST" && r.request().postDataJSON()?.action === action);
}

test("Premium Save & Send in the wizard consumes one credit and delivers one PDF to MailHog", async ({ page, captains }) => {
  const { id, email, name, access } = await prepareDraft(page, captains, "regular");
  expect(field(access, "canSendPremiumFloatPlan")).toBe(true);
  expect(field(access, "premiumSendCreditCount")).toBe(1);
  expect(await messages(page.request, email)).toHaveLength(0);
  await page.goto(app + "/app/floatplan-wizard.cfm?id=" + id, { waitUntil: "domcontentloaded" });
  const wizard = page.locator("#wizardApp");
  await expect(wizard.locator("input[name=NAME]")).toHaveValue(name);
  for (let step = 1; step < 7; step++) {
    await expect(wizard.getByRole("heading", { name: new RegExp("^Step " + step + " ") })).toBeVisible();
    await wizard.locator(".wizard-nav").getByRole("button", { name: step === 6 ? "Review Float Plan" : "Next" }).click();
  }
  const sendButton = wizard.getByRole("button", { name: "Premium Save & Send", exact: true });
  await expect(sendButton).toBeEnabled();
  const [save, send] = await Promise.all([wizardResponse(page, "save"), wizardResponse(page, "send"), sendButton.click()]);
  expect((await save.json()).SUCCESS).toBe(true);
  const result = await send.json();
  expect(result).toMatchObject({ SUCCESS: true, FLOATPLANID: id, SENT_COUNT: 1, CREDIT_CONSUMED: true, ACCESS_SOURCE: "premium_send_credit" });
  await expect(wizard.locator(".alert-success")).toContainText("Float plan sent to 1 contact.");
  const active = await bootstrap(page, id);
  expect(active.FLOATPLAN.STATUS.toUpperCase()).toBe("ACTIVE");
  expect(field(active.MEMBER_ACCESS, "premiumSendCreditCount")).toBe(0);
  expect(result.RECEIPT_ID).toBeGreaterThan(0);
  expect(field(active.PREMIUM_SEND_RECEIPT, "receiptId")).toBe(result.RECEIPT_ID);
  expect(field(active.PREMIUM_SEND_RECEIPT, "recipientCount")).toBe(1);
  await expect.poll(async () => (await messages(page.request, email)).length, { timeout: 30000 }).toBe(1);
  const { plan } = await inspectPlan(page.request, captains, id);
  expect(Number(field(plan, "premium_send_denials"))).toBe(0);
  expect(Number(field(plan, "activated"))).toBe(1);
  expect(Number(field(plan, "initially_sent"))).toBe(1);
  expect(result.MONITORING_RESULT).toMatchObject({ SUCCESS: true, DEFERRED: true, SCHEDULED_MONITORING_STARTED: false });
  expect(Number(field(plan, "monitoring_rows"))).toBe(0);
  const [mail] = await messages(page.request, email);
  const attachments = mail.MIME.Parts.filter(part => part.Headers["Content-Type"]?.some(type => /^application\/pdf\b/i.test(type)));
  expect(attachments).toHaveLength(1);
  const pdf = attachments[0];
  const disposition = pdf.Headers["Content-Disposition"].join(" ");
  expect(disposition).toContain("attachment");
  // JavaMail can split a long attachment name into numbered MIME parameters.
  const filename = Array.from(disposition.matchAll(/;\s*filename(?:\*\d+)?=(?:"([^"]+)"|([^;\s]+))/gi),
    part => part[1] || part[2]).join("");
  expect(filename.startsWith(name + "_")).toBe(true);
  expect(filename).toMatch(/_readonly\.pdf$/i);
  expect(pdf.Headers["Content-Transfer-Encoding"][0].toLowerCase()).toBe("base64");
  const bytes = Buffer.from(pdf.Body, "base64");
  expect(bytes.subarray(0, 5).toString()).toBe("%PDF-");
  expect(bytes.subarray(-64).toString("latin1")).toContain("%%EOF");
  await test.info().attach("delivered-float-plan.pdf", { body: bytes, contentType: "application/pdf" });

  const [replay, preview] = await Promise.all([
    wizardResponse(page, "send"),
    page.waitForResponse(r => new URL(r.url()).searchParams.get("action") === "previewpdf"),
    wizard.getByRole("button", { name: "Show Original Premium Send Result" }).click()
  ]);
  expect(await replay.json()).toMatchObject({ SUCCESS: true, IDEMPOTENT_REPLAY: true, RECEIPT_ID: result.RECEIPT_ID });
  expect(await preview.finished()).toBeNull();
  expect((await messages(page.request, email)).map(item => item.ID)).toEqual([mail.ID]);
});
