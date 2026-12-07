const { test, expect } = require("@playwright/test");
const fs = require("node:fs");
const path = require("node:path");
const crypto = require("node:crypto");

const BASE = "http://localhost:8500/fpw";
const PASSWORD = "RouteGeometryRegression!2026";
test.setTimeout(150000);

function lower(value) {
  if (Array.isArray(value)) return value.map(lower);
  if (!value || typeof value !== "object") return value;
  return Object.fromEntries(Object.entries(value).map(([key,item])=>[key.toLowerCase(),lower(item)]));
}
function success(body) {
  const result=lower(body);
  expect(result.success,JSON.stringify(result)).toBe(true);
  return result.data || result;
}
async function api(page, action, body={}) {
  const boot=lower(await (await page.request.get(BASE+"/api/v1/auth.cfc?method=bootstrap")).json());
  const response=await page.request.post(BASE+"/api/v1/routeBuilder.cfc?method=handle&action="+action,{
    data:body,headers:{"X-CSRF-Token":boot.csrf_token}
  });
  const result=await response.json();
  expect(response.status()).toBeLessThan(500);
  return lower(result);
}
async function dashboardApi(page,method,payload) {
  return lower(await page.evaluate(async({method,payload})=>window.Api[method](payload),{method,payload}));
}
async function closeWelcome(page) {
  const close=page.locator("#welcomeOnboardingCloseBtn");
  if(await close.isVisible()) await close.click();
}
async function openEditor(page,code) {
  await page.goto(BASE+"/app/dashboard.cfm",{waitUntil:"domcontentloaded"});
  await closeWelcome(page);
  await page.waitForFunction(()=>window.FPW?.DashboardModules?.routeBuilder?.openEditorForRoute);
  await page.evaluate(code=>window.FPW.DashboardModules.routeBuilder.openEditorForRoute(code),code);
  await expect(page.locator("#routeBuilderModal")).toBeVisible();
  const tourClose=page.getByRole("button",{name:"Close route generator tour",exact:true});
  if(await tourClose.isVisible()) await tourClose.click();
  await expect(page.locator('.fpw-routegen__leg[data-leg-order="1"] [data-leg-action="open-map"]').first()).toBeVisible();
}
async function saveGeometry(page) {
  const response=page.waitForResponse(r=>r.url().toLowerCase().includes("action=saveroutelegoverridegeometry"));
  await page.locator("#routeGenLegSaveBtn").click();
  const saved=success(await (await response).json());
  await expect(page.locator("#routeGenLegSaveBtn")).toBeEnabled();
  return saved;
}

test("ordinary My Route geometry, vessel, save/reopen, fuel and timeline remain independent",async({page}, info)=>{
  const OUTPUT = info.outputDir;
  fs.mkdirSync(OUTPUT,{recursive:true});
  const member="codex-welcome-onboarding-vessel-crud-route-geometry-"+Date.now()+"-"+crypto.randomUUID().slice(0,8)+"@example.test";
  const evidence={member,stages:[],cleanup:[],pageErrors:[],consoleErrors:[],serverErrors:[]};
  const ids={route:0,code:"",waypoints:[],vessels:[],contacts:[],operators:[]};
  page.on("pageerror",error=>evidence.pageErrors.push(error.message));
  page.on("console",message=>{if(message.type()==="error")evidence.consoleErrors.push(message.text());});
  page.on("response",response=>{if(response.status()>=500)evidence.serverErrors.push(response.status()+" "+response.url());});
  await page.setViewportSize({width:1440,height:1000});
  try {
    await page.goto(BASE+"/app/join.cfm",{waitUntil:"domcontentloaded"});
    await page.locator("#firstName").fill("Geometry");
    await page.locator("#lastName").fill("Regression");
    await page.locator("#email").fill(member);
    await page.locator("#password").fill(PASSWORD);
    await page.locator("#confirmPassword").fill(PASSWORD);
    await page.locator("#termsAccepted").check();
    const joined=page.waitForResponse(r=>r.url().includes("/auth.cfc")&&r.request().method()==="POST");
    await page.locator("#joinButton").click();
    const joinResult=lower(await (await joined).json());
    evidence.join={success:joinResult.success,message:joinResult.message,error:joinResult.error};
    expect(joinResult.success,JSON.stringify(joinResult)).toBe(true);
    await page.waitForURL(/\/app\/dashboard\.cfm/,{timeout:20000});
    await closeWelcome(page);
    await page.waitForFunction(()=>window.Api?.saveVessel);
    evidence.stages.push("Fresh member joined through public UI");

    success(await dashboardApi(page,"saveVessel",{vessel:{
      VESSELID:0,VESSELNAME:"Geometry regression vessel",TYPE:"Power",LENGTH:"24",MAX_SPEED:"20",
      MOST_EFFICIENT_SPEED:"12",GALLONS_PER_HOUR:"4",GPH_AT_MAX_SPEED:"7",FUEL_CAPACITY:"60",
      ISDEFAULTVESSEL:1,MAKE:"Test",MODEL:"Canonical",COLOR:"White",HOMEPORT:"",REGISTRATION:""
    }}));
    const vessels=success(await dashboardApi(page,"getVessels",{limit:100})).vessels;
    ids.vessels=vessels.map(v=>v.vesselid);
    evidence.vesselBefore=vessels;
    for(const waypoint of [
      {WAYPOINTNAME:"Geometry start",LATITUDE:"27.9506",LONGITUDE:"-82.4572"},
      {WAYPOINTNAME:"Geometry destination",LATITUDE:"27.9770",LONGITUDE:"-82.8270"}
    ]) success(await dashboardApi(page,"saveWaypoint",{waypoint:{WAYPOINTID:0,NOTES:"",...waypoint}}));
    const waypoints=success(await dashboardApi(page,"getWaypoints",{limit:100})).waypoints;
    ids.waypoints=waypoints.map(w=>w.waypointid);
    const start=waypoints.find(w=>w.waypointname==="Geometry start").waypointid;
    const end=waypoints.find(w=>w.waypointname==="Geometry destination").waypointid;
    ids.route=success(await api(page,"createuserroute",{route_name:"Geometry regression route"})).route_id;
    success(await api(page,"setuserroutestartwaypoint",{route_id:ids.route,start_waypoint_id:start}));
    const added=success(await api(page,"addwaypointlegtouserroute",{route_id:ids.route,end_waypoint_id:end}));
    const leg=added.legs[0].route_leg_id;
    const initial=success(await api(page,"saveroutelegoverridegeometry",{
      route_id:ids.route,route_leg_id:leg,
      points:[{lat:27.9506,lon:-82.4572},{lat:27.88,lon:-82.65},{lat:27.977,lon:-82.827}]
    }));
    expect(initial.computed_nm).toBeGreaterThan(0);
    evidence.initialNm=initial.computed_nm;
    const unsupported=await api(page,"guide_import",{});
    expect(unsupported.success).toBe(false);
    expect(unsupported.message).toBe("Unknown action");
    const numericOnly=await api(page,"saveroutelegoverridegeometry",{
      route_id:ids.route,route_leg_id:leg,manual_distance_nm:999
    });
    expect(numericOnly.success).toBe(false);
    expect(numericOnly.error.message).toContain("points");
    expect(success(await api(page,"getroutelegoverridegeometry",{route_id:ids.route,route_leg_id:leg})).computed_nm).toBe(initial.computed_nm);
    evidence.stages.push("Ordinary waypoint/start/leg/geometry APIs; removed importer and numeric-only save rejected");

    const inputs={
      route_type:"my_route",route_id:ids.route,route_name:"Geometry regression route",
      start_date:"2026-12-01",pace:"RELAXED",underway_hours_per_day:6.5,reserve_mode:"percentage",
      reserve_pct:20,idle_burn_gph:0,idle_hours_total:0,weather_factor_pct:0,
      selected_vessel_id:ids.vessels[0],vessel_max_speed_kn:20,cruising_speed:20,
      vessel_most_efficient_speed_kn:12,vessel_gph_at_most_efficient_speed:4,
      fuel_burn_gph:7,fuel_burn_gph_input:"7",fuel_burn_basis:"MAX_SPEED"
    };
    const generated=success(await api(page,"routegen_generate",inputs));
    ids.code=generated.route_code;
    expect(ids.code).toBeTruthy();
    evidence.generated=generated;
    await openEditor(page,ids.code);
    await expect(page.locator("#routeGenFuelBurnEfficientGph")).toHaveValue("4");
    await expect(page.locator("#routeGenFuelBurnGph")).toHaveValue("7");
    await page.locator('.fpw-routegen__leg[data-leg-order="1"] [data-leg-action="open-map"]').first().click();
    await expect(page.locator("#routeGenLegMap")).toBeVisible();
    await expect(page.locator("#routeGenLegMapHint")).toContainText("Draw or edit polyline");
    await expect(page.locator("#routeGenLegManualDistance")).toHaveCount(0);
    await expect(page.getByRole("button",{name:"Use calculated",exact:true})).toHaveCount(0);
    await expect(page.locator("#routeGenLegMapNm")).toHaveText(initial.computed_nm.toFixed(2));

    const map=page.locator("#routeGenLegMap");
    await map.locator(".leaflet-draw-draw-polyline").click();
    const bounds=await map.boundingBox();
    evidence.mapBounds=bounds;
    await map.click({position:{x:bounds.width*0.25,y:bounds.height*0.4}});
    await map.click({position:{x:bounds.width*0.48,y:bounds.height*0.65}});
    await map.click({position:{x:bounds.width*0.74,y:bounds.height*0.35}});
    await map.locator(".leaflet-draw-actions a").filter({hasText:"Finish"}).click();
    await expect(page.locator("#routeGenLegMapStatus")).toContainText("Draft geometry updated");
    evidence.drawnDisplay=await page.locator("#routeGenLegMapNm").textContent();
    const drawn=await saveGeometry(page);
    expect(drawn.computed_nm).toBeGreaterThan(0);
    expect(drawn.computed_nm).not.toBe(initial.computed_nm);
    evidence.drawnNm=drawn.computed_nm;
    await map.locator(".leaflet-draw-edit-edit").click();
    const vertex=map.locator(".leaflet-editing-icon").first();
    const vertexBox=await vertex.boundingBox();
    await page.mouse.move(vertexBox.x+vertexBox.width/2,vertexBox.y+vertexBox.height/2);
    await page.mouse.down();
    await page.mouse.move(vertexBox.x+vertexBox.width/2+35,vertexBox.y+vertexBox.height/2+20,{steps:6});
    await page.mouse.up();
    await map.locator(".leaflet-draw-actions a").filter({hasText:/^Save$/}).click();
    const edited=await saveGeometry(page);
    expect(edited.computed_nm).toBeGreaterThan(0);
    expect(edited.computed_nm).not.toBe(drawn.computed_nm);
    evidence.editedNm=edited.computed_nm;
    await page.screenshot({path:path.join(OUTPUT,"normal-geometry-edited.png")});
    await page.locator("#routeGenLegOverlayCloseBtn").click();
    const saved=page.waitForResponse(r=>r.url().toLowerCase().includes("action=routegen_update"));
    await page.locator("#routeGenSaveBtn").click();
    success(await (await saved).json());
    evidence.stages.push("Actual UI drew and edited polyline; computed NM changed; Save Route succeeded");

    await openEditor(page,ids.code);
    await page.locator('.fpw-routegen__leg[data-leg-order="1"] [data-leg-action="open-map"]').first().click();
    await expect(page.locator("#routeGenLegMapNm")).toHaveText(edited.computed_nm.toFixed(2));
    const loaded=success(await api(page,"getroutelegoverridegeometry",{route_id:ids.route,route_leg_id:leg}));
    expect(loaded.points.length).toBeGreaterThanOrEqual(2);
    expect(loaded.points).toEqual(JSON.parse(edited.geometry_json));
    expect(loaded.computed_nm).toBe(edited.computed_nm);
    expect(loaded.manual_distance_nm).toBeUndefined();
    const context=success(await api(page,"routegen_geteditcontext",{route_code:ids.code}));
    expect(Number(context.inputs.reserve_pct)).toBe(20);
    expect(Number(context.inputs.vessel_gph_at_most_efficient_speed)).toBe(4);
    expect(Number(context.inputs.selected_vessel_id)).toBe(Number(ids.vessels[0]));
    const timeline=await api(page,"gettimeline",{routeCode:ids.code});
    success(timeline);
    evidence.timeline=timeline;
    expect(Number(timeline.totals.total_nm)).toBe(edited.computed_nm);
    expect(Number(timeline.totals.fuel_estimate_gallons)).toBeGreaterThan(0);
    const cruise=await api(page,"generatecruisetimeline",{
      routeId:generated.route_id,routeType:"generated",startDate:"2026-12-01",maxHoursPerDay:6.5
    });
    success(cruise);
    evidence.cruiseTimeline=cruise;
    expect(Number(cruise.route_summary.total_nm)).toBe(edited.computed_nm);
    expect(Number(cruise.route_summary.total_required_fuel)).toBe(Number(timeline.totals.fuel_estimate_gallons));
    const after=success(await dashboardApi(page,"getVessels",{limit:100})).vessels;
    expect(after).toEqual(evidence.vesselBefore);
    await page.goto(BASE+"/app/dashboard.cfm");
    await closeWelcome(page);
    await expect(page.getByText("Planning drafts",{exact:true})).toHaveCount(0);
    expect(evidence.pageErrors).toEqual([]);
    expect(evidence.consoleErrors).toEqual([]);
    expect(evidence.serverErrors).toEqual([]);
    evidence.stages.push("Reopened saved geometry; normal fuel/reserve and cruise timeline passed; vessel unchanged; no dashboard drafts");
  } finally {
    if(ids.code) evidence.cleanup.push({kind:"generated route",result:await api(page,"deleteroute",{routeCode:ids.code})});
    if(ids.route) evidence.cleanup.push({kind:"source route",result:await api(page,"deleteuserroute",{route_id:ids.route})});
    for(const [kind,method,list] of [
      ["waypoint","deleteWaypoint",ids.waypoints],["vessel","deleteVessel",ids.vessels],
      ["contact","deleteContact",ids.contacts],["operator","deleteOperator",ids.operators]
    ]) for(const id of list) evidence.cleanup.push({kind,id,result:await dashboardApi(page,method,id)});
    fs.writeFileSync(path.join(OUTPUT,"normal-route-regression-evidence.json"),JSON.stringify(evidence,null,2));
    for(const entry of evidence.cleanup) expect(entry.result.success,JSON.stringify(entry)).toBe(true);
    const cleanup = await page.request.get(BASE + "/tests/onboarding-runner.cfm?confirm=RUN_DISPOSABLE_WELCOME_ONBOARDING_TESTS&cleanupOnly=1");
    expect(lower(await cleanup.json()).cleanup.success).toBe(true);
  }
});

const memberFixture = BASE + "/tests/member-profile-name-browser-fixture.cfm?confirm=RUN_MEMBER_NAME_BROWSER";
const actionOf = request => (new URL(request.url()).searchParams.get("action") || "").toLowerCase();
const isRouteWrite = action => ["routegen_generate", "routegen_update"].includes(action);
const saveRaceTest = test.extend({
  saveRun: [async ({request}, use, info) => {
    const fixture = lower(await (await request.post(memberFixture + "&action=prepare")).json());
    expect(fixture.ok).toBe(true);
    const evidence = {memberIds:Object.values(fixture.members).map(m => m.userid), cases:[], browserExceptions:[]};
    try {
      await use({fixture, evidence});
    } finally {
      const res = await request.post(memberFixture + "&action=cleanup&runKey=" + fixture.runkey,
        {headers: {"X-FPW-Member-Name-Token": fixture.token}});
      evidence.cleanup = lower(await res.json());
      const output = info.outputPath("route-save-evidence.json");
      fs.writeFileSync(output, JSON.stringify(evidence, null, 2));
      await info.attach("route-save-evidence", {contentType:"application/json", path:output});
      expect(evidence.cleanup).toMatchObject({ok:true, remainingusers:0, remainingownedrecords:0});
    }
  }, {timeout: 30000}]
});

// Hold a real response at an exact point in the workflow. Other requests still reach ColdFusion.
async function observeRouteRequests(page) {
  const requests = [], gates = new Map(), releases = [];
  await page.route("**/routeBuilder.cfc?**", async route => {
    const action = actionOf(route.request());
    const body = route.request().postDataJSON();
    requests.push({ action, body });
    const gate = gates.get(action);
    if (!gate) return route.continue();
    gates.delete(action);
    let options = {};
    if (gate.changeRequest) options.postData = JSON.stringify(gate.changeRequest(body));
    const response = await route.fetch(options);
    gate.arrived(lower(await response.json()));
    await gate.released;
    await route.fulfill({ response });
  });
  return {
    requests,
    hold(action, changeRequest) {
      let result, release;
      const released = new Promise(resolve => { release = resolve; });
      gates.set(action.toLowerCase(), { arrived: body => { result = body; }, released, changeRequest });
      releases.push(release);
      return {
        get response() {
          return expect.poll(() => result, {message: "Expected " + action + " response", timeout: 8500})
            .toBeDefined().then(() => result);
        },
        release
      };
    },
    releaseAll() { releases.forEach(release => release()); }
  };
}

async function prepareSaveRoute(page, member) {
  await page.goto(BASE + "/app/login.cfm");
  await page.waitForFunction(() => window.Api?.login);
  const signedIn = await page.evaluate(({email, password}) => window.Api.login(email, password), {
    email: member.members.regular.email, password: member.password
  });
  expect(signedIn.SUCCESS).toBe(true);
  await page.goto(BASE + "/app/dashboard.cfm");
  await page.waitForFunction(() => window.FPW?.DashboardModules?.routeBuilder);
  await expect(page.locator("#welcomeOnboardingExploreBtn")).toBeVisible();
  await page.locator("#welcomeOnboardingExploreBtn").click();
  await expect(page.locator("#welcomeOnboardingModal")).toBeHidden();
  const points = [{ lat: 27.9506, lon: -82.4572 }, { lat: 27.977, lon: -82.827 }];
  for (const [i, point] of points.entries()) {
    success(await dashboardApi(page, "saveWaypoint", {waypoint: {
      WAYPOINTID: 0, WAYPOINTNAME: "Race port " + i, LATITUDE: String(point.lat), LONGITUDE: String(point.lon), NOTES: ""
    }}));
  }
  const waypoints = success(await dashboardApi(page, "getWaypoints", {limit: 10})).waypoints;
  const port = i => waypoints.find(w => w.waypointname === "Race port " + i).waypointid;
  const source = success(await api(page, "createUserRoute", {route_name: "Save timing"})).route_id;
  const other = success(await api(page, "createUserRoute", {route_name: "Different route"})).route_id;
  success(await api(page, "setUserRouteStartWaypoint", {route_id: source, start_waypoint_id: port(0)}));
  const legs = success(await api(page, "addWaypointLegToUserRoute", {route_id: source, end_waypoint_id: port(1)})).legs;
  return { source, other, points, leg: legs[0].route_leg_id, defaultNm: Number(legs[0].dist_nm) };
}

for (const mode of ["new", "reopened"]) {
  saveRaceTest(mode + " Route Generator Save owns its preview through geometry, edits and cancellation", async ({page, saveRun}, info) => {
    page.setDefaultTimeout(8000);
    await page.setViewportSize({width: 1440, height: 1000});
    await page.addInitScript(() => { window.__FPW_ENABLE_TEST_HOOKS = true; });
    const fixture = saveRun.fixture, evidence = saveRun.evidence.cases, errors = saveRun.evidence.browserExceptions;
    saveRun.evidence.mode = mode;
    page.on("pageerror", error => errors.push(error.message));
    let traffic;
    try {
      const route = await prepareSaveRoute(page, fixture);
      const initial = {route_type: "my_route", route_id: route.source, route_name: "Save timing", start_date: "2026-12-06",
        cruising_speed: "20", underway_hours_per_day: "6.5", weather_factor_pct: "0"};
      const code = mode === "reopened" ? success(await api(page, "routegen_generate", initial)).route_code : "";
      const button = page.locator(mode === "new" ? "#routeGenGenerateBtn" : "#routeGenSaveBtn");
      const modal = page.locator("#routeBuilderModal"), weather = page.locator("#routeGenWeatherFactorPct");
      const write = mode === "new" ? "routegen_generate" : "routegen_update";
      const preview = "previewuserroute";
      traffic = await observeRouteRequests(page);
      async function open() {
        if (await modal.isVisible()) {
          await page.locator("#routeGenCloseBtn").click();
          await expect(modal).toBeHidden();
        }
        await page.evaluate(({source, code}) => {
          const builder = window.FPW.DashboardModules.routeBuilder;
          return code ? builder.openEditorForRoute(code) : builder.openSavedRoute(source);
        }, {source: route.source, code});
        await expect(modal).toBeVisible();
        const tour = page.getByRole("button", {name:"Close route generator tour",exact:true});
        if (await tour.isVisible()) await tour.click();
        await expect(button).toBeEnabled();
        await expect(page.locator('[data-my-route-action="edit-geometry"]').first()).toBeVisible();
      }
      async function checkSave(label, perform, expectedWeather) {
        info.annotations.push({type:"scenario", description:label});
        const from = traffic.requests.length;
        const [written] = await Promise.all([page.waitForResponse(r => actionOf(r) === write, {timeout: 15000}), perform()]);
        expect(written.ok()).toBe(true);
        const result = success(await written.json());
        await expect(page.locator("#routeGenSaveBtn")).toBeVisible();
        await expect(page.locator("#routeGenSaveBtn")).toBeEnabled();
        const events = traffic.requests.slice(from);
        const writes = events.filter(x => isRouteWrite(x.action));
        expect(writes.map(x => x.action), label).toEqual([write]);
        const writeIndex = events.indexOf(writes[0]);
        const validated = events.slice(0, writeIndex).filter(x => x.action === preview).at(-1);
        expect(validated?.body, label).toEqual(writes[0].body);
        const saved = success(await api(page, "routegen_geteditcontext", {route_code: result.route_code}));
        expect(Number(saved.inputs.route_id)).toBe(route.source);
        expect(Number(saved.inputs.weather_factor_pct)).toBe(expectedWeather);
        if (writes[0].body.underway_hours_per_day) {
          expect(Number(saved.inputs.underway_hours_per_day)).toBe(Number(writes[0].body.underway_hours_per_day));
        }
        if (code) expect(result.route_code).toBe(code);
        evidence.push({label, write, httpStatus: written.status(), writes: writes.length, route: result.route_id, weather: expectedWeather,
          samePreviewAndWrite: true, actions: events.map(x => x.action)});
        return result.route_code;
      }
      async function checkNoWrite(label, perform) {
        info.annotations.push({type:"scenario", description:label});
        const from = traffic.requests.length;
        await perform();
        await expect(button).toBeEnabled();
        await page.waitForLoadState("networkidle");
        const events = traffic.requests.slice(from);
        expect(events.filter(x => isRouteWrite(x.action)), label).toHaveLength(0);
        evidence.push({label, writes: 0, actions: events.map(x => x.action)});
      }
      async function editGeometry() {
        await page.locator('[data-my-route-action="edit-geometry"]').first().click();
        await expect(page.locator("#routeGenLegMap")).toBeVisible();
        await expect(page.locator("#routeGenLegMapStatus")).toContainText(/geometry|override/i);
        const drawn = await page.evaluate(points => window.FPW.DashboardModules.routeBuilder.test.setDraftGeometry(points),
          [route.points[0], {lat: 27.86, lon: -82.64}, route.points[1]]);
        expect(drawn).toBe(true);
      }
      async function clickLeavingWeatherField(value) {
        await button.scrollIntoViewIfNeeded();
        await weather.fill(value);
        const point = await button.evaluate(el => {
          const box = el.getBoundingClientRect(), x = box.x + box.width / 2, y = box.y + box.height / 2;
          return { x, y, hitsSave: document.elementFromPoint(x, y) === el };
        });
        expect(point.hitsSave).toBe(true);
        await page.mouse.click(point.x, point.y);
      }

      await open();
      await checkSave("ordinary Save while leaving an edited field", async () => {
        await page.locator("#routeGenUnderwayHoursPerDay").fill("6.50");
        await clickLeavingWeatherField("7");
      }, 7);

      await open();
      await checkSave("pending timer and equivalent Load during slow Save preview", async () => {
        const hold = traffic.hold(preview);
        const from = traffic.requests.length;
        await clickLeavingWeatherField("11");
        expect((await hold.response).success).toBe(true);
        const count = traffic.requests.filter(x => x.action === preview).length;
        await page.locator("#routeGenMyRouteLoadBtn").click();
        await page.evaluate(() => new Promise(resolve => setTimeout(resolve, 300))); // past the 250 ms debounce
        expect(traffic.requests.filter(x => x.action === preview)).toHaveLength(count);
        const pending = traffic.requests.slice(from);
        expect(pending.filter(x => x.action === preview)).toHaveLength(1);
        expect(pending.filter(x => isRouteWrite(x.action))).toHaveLength(0);
        hold.release();
      }, 11);

      await open();
      await checkSave("older automatic preview already in flight", async () => {
        const older = traffic.hold(preview);
        await weather.fill("13");
        await weather.press("Tab");
        expect((await older.response).success).toBe(true);
        const own = traffic.hold(preview);
        await button.click();
        expect((await own.response).success).toBe(true);
        older.release();
        own.release();
      }, 13);

      for (const revert of [false, true]) {
        await open();
        await editGeometry();
        const action = revert ? "clearroutelegoverridegeometry" : "saveroutelegoverridegeometry";
        let geometry;
        const savedCode = await checkSave((revert ? "revert" : "override") + " in flight with reload and form timer", async () => {
          const mutation = traffic.hold(action), reload = traffic.hold("getuserroute");
          await page.locator(revert ? "#routeGenLegRevertBtn" : "#routeGenLegSaveBtn").click();
          geometry = success(await mutation.response);
          await page.locator("#routeGenLegOverlayCloseBtn").click();
          await weather.fill(revert ? "17" : "15");
          const from = traffic.requests.length;
          await button.click();
          expect(traffic.requests.slice(from).some(x => x.action === preview || isRouteWrite(x.action))).toBe(false);
          mutation.release();
          expect((await reload.response).success).toBe(true);
          expect(traffic.requests.slice(from).some(x => x.action === preview || isRouteWrite(x.action))).toBe(false);
          reload.release();
        }, revert ? 17 : 15);
        const output = success(await api(page, "getTimeline", {routeCode: savedCode}));
        const expectedNm = revert ? route.defaultNm : Number(geometry.computed_nm);
        expect(Number(output.totals.total_nm)).toBeCloseTo(expectedNm, 2);
        await expect(page.locator("#routeGenLegOverlayCloseBtn")).toBeHidden();
      }

      await open();
      await editGeometry();
      await checkNoWrite("server rejects a pending geometry operation", async () => {
        const rejected = traffic.hold("saveroutelegoverridegeometry", body => ({...body, route_leg_id: 0}));
        await page.locator("#routeGenLegSaveBtn").click();
        expect((await rejected.response).success).toBe(false);
        await page.locator("#routeGenLegOverlayCloseBtn").click();
        await button.click();
        rejected.release();
        await expect(page.locator("#routeGenError")).toContainText("valid preview");
      });
      await checkNoWrite("failed geometry still blocks stale inputs", async () => { await button.click(); });

      // Retry the same leg. Its write has succeeded when Save is clicked, but the route reload
      // and an older automatic preview are both still in flight.
      await editGeometry();
      await checkSave("successful geometry retry with reload and older preview pending", async () => {
        const reload = traffic.hold("getuserroute");
        await page.locator("#routeGenLegSaveBtn").click();
        expect((await reload.response).success).toBe(true);
        await page.locator("#routeGenLegOverlayCloseBtn").click();
        const older = traffic.hold(preview);
        await weather.fill("19");
        await weather.press("Tab");
        expect((await older.response).success).toBe(true);
        const from = traffic.requests.length;
        await button.click();
        older.release();
        expect(traffic.requests.slice(from).some(x => x.action === preview || isRouteWrite(x.action))).toBe(false);
        reload.release();
      }, 19);

      await open();
      await editGeometry();
      await checkNoWrite("server rejects the geometry route reload", async () => {
        const reload = traffic.hold("getuserroute", body => ({...body, route_id:0}));
        await page.locator("#routeGenLegRevertBtn").click();
        expect((await reload.response).success).toBe(false);
        await page.locator("#routeGenLegOverlayCloseBtn").click();
        await button.click();
        reload.release();
        await expect(page.locator("#routeGenError")).toContainText("valid preview");
      });

      await open();
      await editGeometry();
      await checkNoWrite("a late geometry reload cannot replace another open route", async () => {
        const reload = traffic.hold("getuserroute");
        await page.locator("#routeGenLegSaveBtn").click();
        expect((await reload.response).success).toBe(true);
        await page.locator("#routeGenLegOverlayCloseBtn").click();
        await button.click();
        await page.locator("#routeGenCloseBtn").click();
        await expect(modal).toBeHidden();
        await page.evaluate(id => window.FPW.DashboardModules.routeBuilder.openSavedRoute(id), route.other);
        const selected = page.locator("#routeGenMyRouteSelect");
        await expect(selected).toHaveValue(String(route.other));
        const released = page.waitForResponse(r => actionOf(r) === "getuserroute"
          && Number(r.request().postDataJSON().route_id) === route.source);
        reload.release();
        await (await released).finished();
        await page.evaluate(() => new Promise(resolve => requestAnimationFrame(resolve)));
        await expect(selected).toHaveValue(String(route.other));
      });

      await open();
      await checkSave("edits after the write was sent preserve the saved route identity", async () => {
        const held = traffic.hold(write);
        await weather.fill("21");
        await button.click();
        expect((await held.response).success).toBe(true);
        await weather.fill("22");
        held.release();
      }, 21);

      await open();
      await checkNoWrite("server rejects the Save preview", async () => {
        const rejected = traffic.hold(preview, body => ({...body, route_id: 0}));
        await button.click();
        expect((await rejected.response).success).toBe(false);
        rejected.release();
        await expect(page.locator("#routeGenError")).toContainText("valid preview");
      });
      await checkNoWrite("required route name", async () => {
        await page.locator("#routeGenRouteName").fill("");
        await button.click();
        await expect(page.locator("#routeGenError")).toContainText("route name");
      });

      await open();
      await checkNoWrite("close while the preview is in flight", async () => {
        const hold = traffic.hold(preview);
        await button.click();
        expect((await hold.response).success).toBe(true);
        await page.locator("#routeGenCloseBtn").click();
        await expect(modal).toBeHidden();
        hold.release();
      });

      await open();
      await checkNoWrite("change source route before preview returns", async () => {
        const hold = traffic.hold(preview);
        await button.click();
        expect((await hold.response).success).toBe(true);
        await page.locator("#routeGenMyRouteSelect").selectOption(String(route.other));
        hold.release();
      });
      await open();
      await checkNoWrite("change inputs during the preview timeline calculation", async () => {
        const hold = traffic.hold("generatecruisetimeline");
        await button.click();
        expect((await hold.response).success).toBe(true);
        await weather.fill("23");
        hold.release();
      });
      expect(errors).toEqual([]);
    } finally {
      if (traffic) traffic.releaseAll();
    }
  });
}
