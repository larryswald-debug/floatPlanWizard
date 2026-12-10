const { test, expect } = require("@playwright/test");

const baseUrl = "http://localhost:8500/fpw";
const fixtureUrl = `${baseUrl}/tests/member-profile-name-browser-fixture.cfm?confirm=RUN_MEMBER_NAME_BROWSER`;
let fixture;

test.describe.configure({ mode: "serial" });

test.beforeEach(async ({ request }) => {
  const response = await request.post(fixtureUrl + "&action=prepare");
  expect(response.ok()).toBe(true);
  fixture = await response.json();
  expect(valueFrom(fixture, "ok", "OK")).toBe(true);
});

async function openDisposableDashboard(page, slot) {
  const members = valueFrom(fixture, "members", "MEMBERS");
  const member = valueFrom(members, slot, slot.toUpperCase());
  await page.goto(`${baseUrl}/app/login.cfm`, { waitUntil: "domcontentloaded" });
  await page.locator("#email").fill(valueFrom(member, "email", "EMAIL"));
  await page.locator("#password").fill(valueFrom(fixture, "password", "PASSWORD"));

  await Promise.all([
    page.waitForURL(/\/fpw\/app\/dashboard\.cfm/, { waitUntil: "domcontentloaded" }),
    page.locator("#loginButton").click()
  ]);
  await page.waitForFunction(() => window.Api && typeof window.Api.saveVessel === "function");
  await expect(page.locator("#vesselsSummary")).toHaveText("No vessels yet");
  await page.waitForFunction(() => document.getElementById("welcomeOnboardingModal").contains(document.activeElement));
  await page.locator("#welcomeOnboardingExploreBtn").click();
  await expect(page.locator("#welcomeOnboardingModal")).toBeHidden();
}

function valueFrom(source, ...keys) {
  for (const key of keys) {
    if (source && source[key] !== undefined && source[key] !== null) return source[key];
  }
  return "";
}

async function saveVessel(page, vessel) {
  return page.evaluate((payload) => window.Api.saveVessel({ vessel: payload }), vessel);
}

async function loadVessels(page) {
  const response = await page.evaluate(() => window.Api.getVessels({ limit: 100 }));
  expect(response && response.SUCCESS).toBe(true);
  return response.VESSELS || response.vessels || [];
}

async function loadVessel(page, vesselId) {
  const vessels = await loadVessels(page);
  const vessel = vessels.find((candidate) => Number(valueFrom(candidate, "VESSELID", "vesselId")) === Number(vesselId));
  expect(vessel).toBeTruthy();
  return vessel;
}

function requiredCore(vesselId, name = "Expanded Contract Vessel") {
  return {
    VESSELID: vesselId,
    VESSELNAME: name,
    REGISTRATION: "CF-2026-TEST",
    TYPE: "Power",
    LENGTH: "31",
    MAX_SPEED: "24",
    MOST_EFFICIENT_SPEED: "14",
    GALLONS_PER_HOUR: "8.5",
    GPH_AT_MAX_SPEED: "13",
    FUEL_CAPACITY: "210",
    ISDEFAULTVESSEL: 1,
    MAKE: "Codex",
    MODEL: "Contract",
    COLOR: "White",
    HOMEPORT: "Legacy Vessel Port"
  };
}

function expectTextField(vessel, key, expected) {
  expect(String(valueFrom(vessel, key))).toBe(expected);
}

async function expectRejectedCapacity(page, vesselId, key, value) {
  const outcome = await page.evaluate(async ({ payload, capacityKey, capacityValue }) => {
    payload[capacityKey] = capacityValue;
    try {
      const result = await window.Api.saveVessel({ vessel: payload });
      return { rejected: false, result };
    } catch (error) {
      return {
        rejected: true,
        message: String((error && (error.DETAIL || error.MESSAGE || error.message)) || "")
      };
    }
  }, {
    payload: requiredCore(vesselId),
    capacityKey: key,
    capacityValue: value
  });
  expect(outcome.rejected).toBe(true);
  expect(outcome.message.toLowerCase()).toContain("fuel capacity");
}

test.afterEach(async ({ request }) => {
  if (!fixture) return;
  const response = await request.post(fixtureUrl + "&action=cleanup&runKey=" + valueFrom(fixture, "runKey", "RUNKEY"), {
    headers: { "X-FPW-Member-Name-Token": valueFrom(fixture, "token", "TOKEN") }
  });
  expect(response.ok()).toBe(true);
  expect(valueFrom(await response.json(), "ok", "OK")).toBe(true);
  fixture = null;
});

test("existing-style vessel remains editable with every new field blank", async ({ page }) => {
  await openDisposableDashboard(page, "basic");

  await page.setViewportSize({ width: 390, height: 844 });
  await page.locator("#addVesselBtn").click();
  await expect(page.locator("#vesselModal")).toBeVisible();
  await expect(page.locator("#vesselModalLabel")).toHaveText("Vessel Wizard");
  await expect(page.locator("#vesselWizardBack")).toBeDisabled();
  await expect(page.locator("#saveVesselBtn")).toBeVisible();
  await expect(page.locator("#vesselForm legend")).toHaveText([
    "Vessel Basics",
    "Identification",
    "Communications",
    "Propulsion & Fuel",
    "Navigation",
    "Safety & Distress Equipment",
    "Anchor & Additional Gear",
    "Other Equipment"
  ]);
  const next = page.locator("#vesselWizardNext");
  await next.click();
  await expect(page.locator("#vesselNameError")).toHaveText("Vessel name is required.");
  await expect(page.locator("#vesselWizardCount")).toHaveText("Step 1 of 8");
  await page.locator("#vesselName").fill("Unsaved vessel");
  await page.locator("#vesselType").fill("Power");
  await page.locator("#vesselLength").fill("31");
  await page.locator("#vesselColor").fill("White");
  for (let step = 2; step <= 4; step++) {
    await next.click();
    await expect(page.locator("#vesselWizardCount")).toHaveText(`Step ${step} of 8`);
    await expect(page.locator("#vesselForm .wiz-fade-enter-active")).toHaveCount(0);
  }
  await expect(page.locator("#vesselPrimaryFuelCapacity")).toHaveAccessibleName("Primary Fuel Capacity (gal)");
  await expect(page.locator("#vesselAuxFuelCapacity")).toHaveAccessibleName("Auxiliary Fuel Capacity (gal)");
  const modalOverflow = await page.locator("#vesselModal .modal-content").evaluate((element) => ({
    scrollWidth: element.scrollWidth,
    clientWidth: element.clientWidth
  }));
  expect(modalOverflow.scrollWidth).toBeLessThanOrEqual(modalOverflow.clientWidth);
  await page.locator("#vesselModal .btn-close").click();
  await expect(page.locator("#vesselModal")).toBeHidden();
  expect(await loadVessels(page)).toHaveLength(0);

  const created = await saveVessel(page, requiredCore(0, "Basic Compatibility Vessel"));
  expect(created && created.SUCCESS).toBe(true);
  const vesselId = Number(created.VESSELID);
  expect(vesselId).toBeGreaterThan(0);

  const vessel = await loadVessel(page, vesselId);
  for (const key of [
    "HIN", "YEARBUILT", "DRAFT", "HULLMATERIAL", "PROMINENTFEATURES",
    "CALLSIGNNUMBER", "DSCMMSI", "RADIO_1_TYPE", "RADIO_1_CHANNEL",
    "RADIO_2_TYPE", "RADIO_2_CHANNEL", "MOBILEPHONE", "SATTELITE",
    "PRIMARYPROPULSION", "PRIMARYPROPULSIONTYPE", "NUMBERPRIMARY",
    "PRIMARYFUELCAPACITY", "AUXPROPULSION", "AUXPROPULSIONTYPE", "NUMBERAUX",
    "AUXFUELCAPACITY", "NAVIGATION", "OTHERNAVIGATION", "VISUALDISTRESSSIGNALS",
    "AUDIBLEDISTRESSSIGNALS", "AEPIRB", "ANCHOR", "ANCHORLINELENGTH",
    "ADDITIONALGEAR", "OTHEREQUIPMENT", "OTHEREQUIPMENT_B", "OTHEREQUIPMENT_C",
    "OTHEREQUIPMENT_D"
  ]) {
    expect(String(valueFrom(vessel, key))).toBe("");
  }

  const fixturePhoto = await page.request.get(`${baseUrl}/assets/images/about/solo-boater-sunset.jpg`);
  expect(fixturePhoto.ok()).toBe(true);
  const uploaded = await page.request.post(`${baseUrl}/api/v1/vesselImageUpload.cfm?vessel_id=${vesselId}`, {
    multipart: { image_file: { name: "existing-vessel.jpg", mimeType: "image/jpeg", buffer: await fixturePhoto.body() } }
  });
  expect((await uploaded.json()).SUCCESS).toBe(true);

  await page.reload();
  const edit = page.locator(`#vessel-edit-${vesselId}`);
  const modal = page.locator("#vesselModal");
  await edit.click();
  await expect(modal.locator("#vesselModalLabel")).toHaveText("Edit Vessel");
  await expect(modal.locator("#vesselWizardCount")).toHaveText("Step 1 of 8");
  await expect(modal.locator("#vesselId")).toHaveValue(String(vesselId));
  await expect(modal.locator("#vesselName")).toHaveValue("Basic Compatibility Vessel");
  const preview = modal.locator("#vesselImagePreviewImg");
  await expect(preview).toBeVisible();
  await expect.poll(() => preview.evaluate(img => img.naturalWidth)).toBeGreaterThan(0);
  const savedPhoto = await preview.getAttribute("src");

  await modal.locator("#vesselName").fill("Discarded name");
  await modal.locator("#removeVesselImageBtn").click();
  await modal.getByRole("button", { name: "Cancel", exact: true }).click();
  await expect(modal).toBeHidden();
  await edit.click();
  await expect(modal.locator("#vesselName")).toHaveValue("Basic Compatibility Vessel");
  await expect(preview).toHaveAttribute("src", savedPhoto);
  await modal.locator("#vesselName").fill("Basic Compatibility Vessel Edited");
  for (let step = 2; step <= 8; step++) {
    await next.click();
    await expect(modal.locator("#vesselWizardCount")).toHaveText(`Step ${step} of 8`);
    await expect(modal.locator(".wiz-fade-enter-active")).toHaveCount(0);
  }
  await modal.locator("#saveVesselBtn").click();
  await expect(modal).toBeHidden();
  const saved = await loadVessels(page);
  expect(saved).toHaveLength(1);
  expect(Number(saved[0].VESSELID)).toBe(vesselId);
  expectTextField(saved[0], "VESSELNAME", "Basic Compatibility Vessel Edited");
  await expect(page.locator("#vesselsList .list-title")).toHaveText("Basic Compatibility Vessel Edited");
  await edit.click();
  await expect(preview).toHaveAttribute("src", savedPhoto);
  await modal.getByRole("button", { name: "Cancel", exact: true }).click();
  await expect(modal).toBeHidden();

  const deleted = await page.evaluate((id) => window.Api.deleteVessel(id), vesselId);
  expect(deleted && deleted.SUCCESS).toBe(true);
});

test("intermediate saves create once, update the same vessel and keep the current step", async ({ page }) => {
  await openDisposableDashboard(page, "regular");
  const modal = page.locator("#vesselModal");
  const save = modal.getByRole("button", { name: "Save Vessel", exact: true });
  const next = modal.locator("#vesselWizardNext");
  const count = modal.locator("#vesselWizardCount");
  const saveIds = [];
  page.on("request", request => {
    if (request.method() === "POST" && request.url().includes("/vessel.cfc")) {
      const body = request.postDataJSON();
      if (body.action === "save") saveIds.push(Number(body.vessel.VESSELID));
    }
  });

  await page.locator("#addVesselBtn").click();
  await save.click();
  await expect(modal.locator("#vesselNameError")).toHaveText("Vessel name is required.");
  await expect(modal.locator("#vesselId")).toHaveValue("0");
  expect(saveIds).toEqual([]);
  for (const [id, value] of Object.entries({ vesselName: "Harbor Trial", vesselType: "Power", vesselLength: "30", vesselColor: "Blue" })) {
    await modal.locator("#" + id).fill(value);
  }
  await next.click();
  await modal.locator("#vesselHin").fill("TEST01234567");
  await expect(modal.locator(".wiz-fade-enter-active")).toHaveCount(0);
  await save.click();
  await expect(modal.locator("#vesselSaveNotice")).toHaveText("Vessel saved.");
  await expect(count).toHaveText("Step 2 of 8");
  const id = Number(await modal.locator("#vesselId").inputValue());
  expect(id).toBeGreaterThan(0);
  expect(saveIds).toEqual([0]);

  await modal.locator("#vesselHin").fill("TEST01234568");
  await next.click();
  await modal.locator("#vesselCallSignNumber").fill("QA1234");
  await expect(modal.locator(".wiz-fade-enter-active")).toHaveCount(0);
  await save.click();
  await expect.poll(async () => (await loadVessel(page, id)).CALLSIGNNUMBER).toBe("QA1234");
  await expect(count).toHaveText("Step 3 of 8");
  await modal.locator("#vesselCallSignNumber").fill("Unsaved");
  await modal.getByRole("button", { name: "Cancel", exact: true }).click();
  await expect(modal).toBeHidden();

  await page.locator(`#vessel-edit-${id}`).click();
  await modal.locator("#vesselName").fill("Harbor Trial Edited");
  await save.click();
  await expect(modal.locator("#vesselSaveNotice")).toHaveText("Vessel saved.");
  await expect(count).toHaveText("Step 1 of 8");
  expect(saveIds).toEqual([0, id, id]);
  const vessels = await loadVessels(page);
  expect(vessels).toHaveLength(1);
  expect(vessels[0]).toMatchObject({ VESSELID: id, VESSELNAME: "Harbor Trial Edited", HIN: "TEST01234568", CALLSIGNNUMBER: "QA1234" });
  await modal.getByRole("button", { name: "Cancel", exact: true }).click();
});

test("full optional vessel data round-trips, omitted fields survive updates, blanks clear, and invalid capacities reject", async ({ page }) => {
  await openDisposableDashboard(page, "regular");

  const fullPayload = {
    ...requiredCore(0),
    HIN: "HIN-CODEX-2026",
    YEARBUILT: "2024",
    DRAFT: "3.5 ft",
    HULLMATERIAL: "Fiberglass",
    PROMINENTFEATURES: "Blue hardtop",
    CALLSIGNNUMBER: "WDCX26",
    DSCMMSI: "367123456",
    RADIO_1_TYPE: "VHF-FM",
    RADIO_1_CHANNEL: "16",
    RADIO_2_TYPE: "HF",
    RADIO_2_CHANNEL: "2182 kHz",
    MOBILEPHONE: "727-555-0101",
    SATTELITE: "+1-480-555-0102",
    PRIMARYPROPULSION: "Yamaha F300",
    PRIMARYPROPULSIONTYPE: "Gas OB",
    NUMBERPRIMARY: "2",
    PRIMARYFUELCAPACITY: "125",
    AUXPROPULSION: "Electric trolling motor",
    AUXPROPULSIONTYPE: "Electric OB",
    NUMBERAUX: "1",
    AUXFUELCAPACITY: "35.5",
    NAVIGATION: "compass,gps_dgps,depthSounder,other",
    OTHERNAVIGATION: "AIS transceiver",
    VISUALDISTRESSSIGNALS: "ElectricDistressLight,FlareAerial,SignalMirror",
    AUDIBLEDISTRESSSIGNALS: "Bell,Horn,Whistle",
    AEPIRB: "2DCC123456FFBFF",
    ANCHOR: 1,
    ANCHORLINELENGTH: "150",
    ADDITIONALGEAR: "DewateringDevice,FireExtinguisher,RaftDinghy",
    OTHEREQUIPMENT: "First aid kit",
    OTHEREQUIPMENT_B: "Tool kit",
    OTHEREQUIPMENT_C: "Spare propeller",
    OTHEREQUIPMENT_D: "Emergency blanket"
  };
  const created = await saveVessel(page, fullPayload);
  expect(created && created.SUCCESS).toBe(true);
  const vesselId = Number(created.VESSELID);
  expect(vesselId).toBeGreaterThan(0);

  let vessel = await loadVessel(page, vesselId);
  const expectedText = {
    HIN: fullPayload.HIN,
    YEARBUILT: fullPayload.YEARBUILT,
    DRAFT: fullPayload.DRAFT,
    HULLMATERIAL: fullPayload.HULLMATERIAL,
    PROMINENTFEATURES: fullPayload.PROMINENTFEATURES,
    CALLSIGNNUMBER: fullPayload.CALLSIGNNUMBER,
    DSCMMSI: fullPayload.DSCMMSI,
    RADIO_1_TYPE: fullPayload.RADIO_1_TYPE,
    RADIO_1_CHANNEL: fullPayload.RADIO_1_CHANNEL,
    RADIO_2_TYPE: fullPayload.RADIO_2_TYPE,
    RADIO_2_CHANNEL: fullPayload.RADIO_2_CHANNEL,
    MOBILEPHONE: fullPayload.MOBILEPHONE,
    SATTELITE: fullPayload.SATTELITE,
    PRIMARYPROPULSION: fullPayload.PRIMARYPROPULSION,
    PRIMARYPROPULSIONTYPE: fullPayload.PRIMARYPROPULSIONTYPE,
    NUMBERPRIMARY: fullPayload.NUMBERPRIMARY,
    AUXPROPULSION: fullPayload.AUXPROPULSION,
    AUXPROPULSIONTYPE: fullPayload.AUXPROPULSIONTYPE,
    NUMBERAUX: fullPayload.NUMBERAUX,
    NAVIGATION: fullPayload.NAVIGATION,
    OTHERNAVIGATION: fullPayload.OTHERNAVIGATION,
    VISUALDISTRESSSIGNALS: fullPayload.VISUALDISTRESSSIGNALS,
    AUDIBLEDISTRESSSIGNALS: fullPayload.AUDIBLEDISTRESSSIGNALS,
    AEPIRB: fullPayload.AEPIRB,
    ANCHOR: "1",
    ANCHORLINELENGTH: fullPayload.ANCHORLINELENGTH,
    ADDITIONALGEAR: fullPayload.ADDITIONALGEAR,
    OTHEREQUIPMENT: fullPayload.OTHEREQUIPMENT,
    OTHEREQUIPMENT_B: fullPayload.OTHEREQUIPMENT_B,
    OTHEREQUIPMENT_C: fullPayload.OTHEREQUIPMENT_C,
    OTHEREQUIPMENT_D: fullPayload.OTHEREQUIPMENT_D
  };
  for (const [key, expected] of Object.entries(expectedText)) {
    expectTextField(vessel, key, expected);
  }
  expect(Number(valueFrom(vessel, "PRIMARYFUELCAPACITY"))).toBe(125);
  expect(Number(valueFrom(vessel, "AUXFUELCAPACITY"))).toBe(35.5);
  expect(Number(valueFrom(vessel, "FUEL_CAPACITY"))).toBe(210);

  const partialUpdate = {
    ...requiredCore(vesselId, "Expanded Contract Vessel Updated"),
    PRIMARYPROPULSION: "Updated primary details"
  };
  const updated = await saveVessel(page, partialUpdate);
  expect(updated && updated.SUCCESS).toBe(true);
  vessel = await loadVessel(page, vesselId);
  expectTextField(vessel, "PRIMARYPROPULSION", "Updated primary details");
  expectTextField(vessel, "AUXPROPULSION", fullPayload.AUXPROPULSION);
  expectTextField(vessel, "NAVIGATION", fullPayload.NAVIGATION);
  expectTextField(vessel, "ADDITIONALGEAR", fullPayload.ADDITIONALGEAR);
  expect(Number(valueFrom(vessel, "AUXFUELCAPACITY"))).toBe(35.5);

  const cleared = await saveVessel(page, {
    ...requiredCore(vesselId, "Expanded Contract Vessel Updated"),
    PRIMARYPROPULSION: "",
    PRIMARYFUELCAPACITY: "",
    AUXFUELCAPACITY: "",
    OTHERNAVIGATION: ""
  });
  expect(cleared && cleared.SUCCESS).toBe(true);
  vessel = await loadVessel(page, vesselId);
  expectTextField(vessel, "PRIMARYPROPULSION", "");
  expectTextField(vessel, "PRIMARYFUELCAPACITY", "");
  expectTextField(vessel, "AUXFUELCAPACITY", "");
  expectTextField(vessel, "OTHERNAVIGATION", "");
  expectTextField(vessel, "AUXPROPULSION", fullPayload.AUXPROPULSION);

  await expectRejectedCapacity(page, vesselId, "PRIMARYFUELCAPACITY", "abc");
  await expectRejectedCapacity(page, vesselId, "PRIMARYFUELCAPACITY", "100 gallons");
  await expectRejectedCapacity(page, vesselId, "AUXFUELCAPACITY", "-1");
  await expectRejectedCapacity(page, vesselId, "AUXFUELCAPACITY", "35.555");
  vessel = await loadVessel(page, vesselId);
  expectTextField(vessel, "PRIMARYFUELCAPACITY", "");
  expectTextField(vessel, "AUXFUELCAPACITY", "");
  expect(Number(valueFrom(vessel, "FUEL_CAPACITY"))).toBe(210);

  const deleted = await page.evaluate((id) => window.Api.deleteVessel(id), vesselId);
  expect(deleted && deleted.SUCCESS).toBe(true);
});
