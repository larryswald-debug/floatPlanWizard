// Updated to support modal-driven init/destroy for the float plan wizard.
// /fpw/assets/js/app/floatplanWizard.js
(function (window, document, Vue) {
  "use strict";

  function normalizeBasePath(value) {
    if (!value) return "";
    var normalized = String(value).replace(/\/+$/, "");
    if (normalized === "/") return "";
    if (/^https?:\/\//i.test(normalized)) return normalized;
    return normalized.charAt(0) === "/" ? normalized : "/" + normalized;
  }

  function getScriptBasePath(fileName) {
    var script = document.currentScript;
    if (!script || !script.getAttribute) return "";

    var src = script.getAttribute("src") || "";
    if (!src) return "";

    var anchor = document.createElement("a");
    anchor.href = src;

    var scriptPath = anchor.pathname || src;
    var marker = "/assets/js/app/" + fileName;
    var markerIndex = scriptPath.toLowerCase().indexOf(marker.toLowerCase());

    if (markerIndex === -1) return "";
    return normalizeBasePath(scriptPath.slice(0, markerIndex));
  }

  function getLocationBasePath() {
    var basePath = window.location.pathname || "";
    basePath = basePath.replace(/[?#].*$/, "");
    basePath = basePath.replace(/\/api\/v1(\/.*)?$/i, "");
    basePath = basePath.replace(/\/(app|admin|assets|tests)(\/.*)?$/i, "");
    basePath = basePath.replace(/\/[^/]*\.(cfm|cfc)$/i, "");
    basePath = basePath.replace(/\/$/, "");
    return normalizeBasePath(basePath);
  }

  var BASE_PATH = (function () {
    if (Object.prototype.hasOwnProperty.call(window, "FPW_BASE")) {
      return normalizeBasePath(window.FPW_BASE);
    }

    return getScriptBasePath("floatplanWizard.js") || getLocationBasePath();
  })();

  if (!Vue) {
    console.error("Vue is required for the float plan wizard.");
  }

  var wizardApp = null;
  var wizardAppInstance = null;
  var wizardMountEl = null;
  var wizardTemplateHtml = "";

  var DEFAULT_TIMEZONES = [
    "US/Eastern",
    "US/Central",
    "US/Mountain",
    "US/Pacific",
    "US/Alaska",
    "US/Hawaii",
    "America/Puerto_Rico",
    "America/Chicago",
    "America/Denver",
    "America/Los_Angeles",
    "America/New_York",
    "America/Phoenix",
    "America/Anchorage",
    "Pacific/Honolulu"
  ];

  var STATE_TO_TIMEZONE = {
    AL: "US/Central",
    AK: "US/Alaska",
    AZ: "US/Mountain",
    AR: "US/Central",
    CA: "US/Pacific",
    CO: "US/Mountain",
    CT: "US/Eastern",
    DE: "US/Eastern",
    FL: "US/Eastern",
    GA: "US/Eastern",
    HI: "US/Hawaii",
    ID: "US/Mountain",
    IL: "US/Central",
    IN: "US/Eastern",
    IA: "US/Central",
    KS: "US/Central",
    KY: "US/Eastern",
    LA: "US/Central",
    ME: "US/Eastern",
    MD: "US/Eastern",
    MA: "US/Eastern",
    MI: "US/Eastern",
    MN: "US/Central",
    MS: "US/Central",
    MO: "US/Central",
    MT: "US/Mountain",
    NE: "US/Central",
    NV: "US/Pacific",
    NH: "US/Eastern",
    NJ: "US/Eastern",
    NM: "US/Mountain",
    NY: "US/Eastern",
    NC: "US/Eastern",
    ND: "US/Central",
    OH: "US/Eastern",
    OK: "US/Central",
    OR: "US/Pacific",
    PA: "US/Eastern",
    RI: "US/Eastern",
    SC: "US/Eastern",
    SD: "US/Central",
    TN: "US/Central",
    TX: "US/Central",
    UT: "US/Mountain",
    VT: "US/Eastern",
    VA: "US/Eastern",
    WA: "US/Pacific",
    WV: "US/Eastern",
    WI: "US/Central",
    WY: "US/Mountain",
    DC: "US/Eastern",
    PR: "America/Puerto_Rico"
  };

  var STATE_NAME_TO_CODE = {
    ALABAMA: "AL",
    ALASKA: "AK",
    ARIZONA: "AZ",
    ARKANSAS: "AR",
    CALIFORNIA: "CA",
    COLORADO: "CO",
    CONNECTICUT: "CT",
    DELAWARE: "DE",
    FLORIDA: "FL",
    GEORGIA: "GA",
    HAWAII: "HI",
    IDAHO: "ID",
    ILLINOIS: "IL",
    INDIANA: "IN",
    IOWA: "IA",
    KANSAS: "KS",
    KENTUCKY: "KY",
    LOUISIANA: "LA",
    MAINE: "ME",
    MARYLAND: "MD",
    MASSACHUSETTS: "MA",
    MICHIGAN: "MI",
    MINNESOTA: "MN",
    MISSISSIPPI: "MS",
    MISSOURI: "MO",
    MONTANA: "MT",
    NEBRASKA: "NE",
    NEVADA: "NV",
    "NEW HAMPSHIRE": "NH",
    "NEW JERSEY": "NJ",
    "NEW MEXICO": "NM",
    "NEW YORK": "NY",
    "NORTH CAROLINA": "NC",
    "NORTH DAKOTA": "ND",
    OHIO: "OH",
    OKLAHOMA: "OK",
    OREGON: "OR",
    PENNSYLVANIA: "PA",
    "RHODE ISLAND": "RI",
    "SOUTH CAROLINA": "SC",
    "SOUTH DAKOTA": "SD",
    TENNESSEE: "TN",
    TEXAS: "TX",
    UTAH: "UT",
    VERMONT: "VT",
    VIRGINIA: "VA",
    WASHINGTON: "WA",
    "WEST VIRGINIA": "WV",
    WISCONSIN: "WI",
    WYOMING: "WY",
    "DISTRICT OF COLUMBIA": "DC",
    "PUERTO RICO": "PR"
  };

  function normalizeStateCode(stateValue) {
    if (!stateValue) {
      return "";
    }
    var normalized = stateValue.toString().trim().toUpperCase();
    if (!normalized) {
      return "";
    }
    if (STATE_TO_TIMEZONE[normalized]) {
      return normalized;
    }
    if (STATE_NAME_TO_CODE[normalized]) {
      return STATE_NAME_TO_CODE[normalized];
    }
    return "";
  }

  function getTimezoneForState(stateValue) {
    var code = normalizeStateCode(stateValue);
    if (!code) {
      return "";
    }
    return STATE_TO_TIMEZONE[code] || "";
  }

  function toArray(value) {
    return Array.isArray(value) ? value.slice() : [];
  }

  function numeric(value) {
    var num = parseInt(value, 10);
    return isNaN(num) ? 0 : num;
  }

  function memberAccessValue(access, key, fallbackValue) {
    var source = access && typeof access === "object" ? access : {};
    var upperKey = String(key || "").toUpperCase();
    if (Object.prototype.hasOwnProperty.call(source, key)) {
      return source[key];
    }
    if (upperKey && Object.prototype.hasOwnProperty.call(source, upperKey)) {
      return source[upperKey];
    }
    return fallbackValue;
  }

  function truthyAccessValue(value) {
    if (value === true || value === 1) {
      return true;
    }
    var normalized = String(value == null ? "" : value).trim().toLowerCase();
    return normalized === "true" || normalized === "1";
  }

  function getAppPrefix() {
    return BASE_PATH;
  }

  function buildPdfPreviewUrl(floatPlanId) {
    var planId = numeric(floatPlanId);
    if (!planId) {
      return "";
    }
    return getAppPrefix() + "/api/v1/floatplan.cfc?method=handle&action=previewpdf&id=" + encodeURIComponent(planId);
  }

  function createEmptyFloatPlan() {
    return {
      FLOATPLANID: 0,
      NAME: "",
      VESSELID: 0,
      OPERATORID: 0,
      OPERATOR_HAS_PFD: true,
      EMAIL: "",
      RESCUE_AUTHORITY: "",
      RESCUE_AUTHORITY_PHONE: "",
      RESCUE_CENTERID: 0,
      DEPARTING_FROM: "",
      DEPARTURE_TIME: "",
      DEPARTURE_TIMEZONE: "",
      DEPARTURE_TIME_UTC: "",
      ACTUAL_DEPARTURE_AT_UTC: "",
      HAS_ACTUAL_DEPARTURE: false,
      RETURNING_TO: "",
      RETURN_TIME: "",
      RETURN_TIMEZONE: "",
      RETURN_TIME_UTC: "",
      FOOD_DAYS_PER_PERSON: "",
      WATER_DAYS_PER_PERSON: "",
      NOTES: "",
      DO_NOT_SEND: false,
      STATUS: "Draft"
    };
  }

  function pad2(value) {
    return value < 10 ? "0" + value : "" + value;
  }

  function toDateTimeLocal(value) {
    if (value === undefined || value === null) {
      return "";
    }
    if (value instanceof Date) {
      return [
        value.getFullYear(),
        "-",
        pad2(value.getMonth() + 1),
        "-",
        pad2(value.getDate()),
        "T",
        pad2(value.getHours()),
        ":",
        pad2(value.getMinutes())
      ].join("");
    }
    var raw = ("" + value).trim();
    if (!raw) return "";
    if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(raw)) {
      return raw.slice(0, 16);
    }
    if (/^\d{4}-\d{2}-\d{2} \d{2}:\d{2}/.test(raw)) {
      return raw.replace(" ", "T").slice(0, 16);
    }
    var parsed = new Date(raw);
    if (!isNaN(parsed.getTime())) {
      return toDateTimeLocal(parsed);
    }
    return "";
  }

  function normalizeFloatPlan(source, preciseClocks) {
    var plan = createEmptyFloatPlan();
    if (source && typeof source === "object") {
      Object.keys(source).forEach(function (key) {
        plan[key] = source[key];
      });
    }
    plan.FLOATPLANID = numeric(plan.FLOATPLANID);
    plan.VESSELID = numeric(plan.VESSELID);
    plan.OPERATORID = numeric(plan.OPERATORID);
    plan.OPERATOR_HAS_PFD = !!plan.OPERATOR_HAS_PFD;
    plan.RESCUE_CENTERID = numeric(plan.RESCUE_CENTERID);
    ["DEPARTURE", "RETURN"].forEach(function (field) {
      preciseClocks[field] = {
        local: plan[field + "_TIME"],
        zone: plan[field + "_TIMEZONE"],
        utc: plan[field + "_TIME_UTC"]
      };
    });
    plan.DEPARTURE_TIME = toDateTimeLocal(plan.DEPARTURE_TIME);
    plan.ACTUAL_DEPARTURE_AT_UTC = String(plan.ACTUAL_DEPARTURE_AT_UTC == null ? "" : plan.ACTUAL_DEPARTURE_AT_UTC).trim();
    plan.HAS_ACTUAL_DEPARTURE = truthyAccessValue(plan.HAS_ACTUAL_DEPARTURE) || !!plan.ACTUAL_DEPARTURE_AT_UTC;
    plan.RETURN_TIME = toDateTimeLocal(plan.RETURN_TIME);
    plan.REVISE_ARRIVAL_DEADLINE = false;
    plan.EXPECTED_ARRIVAL_REVISION = numeric(plan.ARRIVAL_REVISION);
    return plan;
  }

  function getRescueCenterField(center, key) {
    if (!center || typeof center !== "object") {
      return "";
    }
    if (center[key] !== undefined && center[key] !== null) {
      return center[key];
    }
    var upperKey = key.toUpperCase();
    if (center[upperKey] !== undefined && center[upperKey] !== null) {
      return center[upperKey];
    }
    return "";
  }

  function normalizeRescueCenter(center) {
    if (!center || typeof center !== "object") {
      center = {};
    }
    var normalized = {
      recId: numeric(getRescueCenterField(center, "recId")),
      rcName: (getRescueCenterField(center, "rcName") || "").toString().trim(),
      rcPhone: (getRescueCenterField(center, "rcPhone") || "").toString().trim(),
      rcDistrict: (getRescueCenterField(center, "rcDistrict") || "").toString().trim(),
      rcArea: (getRescueCenterField(center, "rcArea") || "").toString().trim(),
      rcLocation: (getRescueCenterField(center, "rcLocation") || "").toString().trim()
    };
    return normalized;
  }

  function normalizePassengerSelection(entry) {
    if (!entry) return null;
    var id = numeric(entry.PASSENGERID || entry.passengerId || entry.PASSID || entry.passId);
    if (id <= 0) return null;
    return {
      PASSENGERID: id,
      HAS_PFD: entry.HAS_PFD !== undefined ? !!entry.HAS_PFD : true,
      SORT_ORDER: numeric(entry.SORT_ORDER || entry.sortOrder)
    };
  }

  function normalizeContactSelection(entry) {
    if (!entry) return null;
    var id = numeric(entry.CONTACTID || entry.contactId);
    if (id <= 0) return null;
    return {
      CONTACTID: id,
      SORT_ORDER: numeric(entry.SORT_ORDER || entry.sortOrder)
    };
  }

  function normalizeBasicReviewContact(entry) {
    entry = entry || {};
    return {
      CONTACTID: numeric(entry.CONTACTID || entry.contactId),
      NAME: String(entry.NAME || entry.name || "").trim(),
      EMAIL: String(entry.EMAIL || entry.email || "").trim(),
      VALID_EMAIL: entry.VALID_EMAIL === true || entry.validEmail === true
    };
  }

  function createBasicSendIdempotencyKey() {
    if (window.crypto && typeof window.crypto.randomUUID === "function") {
      return "basic_review_" + window.crypto.randomUUID();
    }
    return "basic_review_" + Date.now().toString(36) + "_" + Math.random().toString(36).slice(2) + Math.random().toString(36).slice(2);
  }

  function normalizeWaypointSelection(entry) {
    if (!entry) return null;
    var id = numeric(entry.WAYPOINTID || entry.waypointId || entry.wpId);
    if (!id) return null;
    return {
      WAYPOINTID: id,
      SORT_ORDER: numeric(entry.SORT_ORDER || entry.sortOrder),
      REASON_FOR_STOP: entry.REASON_FOR_STOP || entry.reasonForStop || "",
      DEPART_MODE: entry.DEPART_MODE || entry.departMode || "",
      ARRIVAL_TIME: entry.ARRIVAL_TIME || entry.arrivalTime || "",
      DEPARTURE_TIME: entry.DEPARTURE_TIME || entry.departureTime || ""
    };
  }

  function parseHomePortFlag(value) {
    if (value === undefined || value === null) {
      return 0;
    }
    if (typeof value === "boolean") {
      return value ? 1 : 0;
    }
    var normalized = (typeof value === "string") ? value.trim().toLowerCase() : "";
    if (normalized === "true" || normalized === "1") {
      return 1;
    }
    if (normalized === "false" || normalized === "0") {
      return 0;
    }
    return numeric(value);
  }

  function normalizeHomePort(source) {
    if (!source || typeof source !== "object") {
      return null;
    }
    var isHomePortValue = parseHomePortFlag(
      source.ISHOMEPORT ||
      source.isHomePort ||
      source.is_home_port ||
      source.isHomeport ||
      source.is_homeport ||
      source.home_port ||
      source.homePort ||
      0
    );
    if (isHomePortValue <= 0) {
      return null;
    }
    var rawState = (source.STATE || source.state || "").toString().trim();
    var stateCode = normalizeStateCode(rawState);
    return {
      recId: numeric(source.RECID || source.recId || 0),
      address: (source.ADDRESS || source.address || "").toString().trim(),
      city: (source.CITY || source.city || "").toString().trim(),
      state: stateCode || rawState.toUpperCase(),
      zip: (source.ZIP || source.zip || "").toString().trim(),
      phone: (source.PHONE || source.phone || "").toString().trim(),
      lat: (source.LAT || source.lat || "").toString().trim(),
      lng: (source.LNG || source.lng || "").toString().trim(),
      isHomePort: true
    };
  }

  function getPlanIdFromQuery() {
    var search = window.location.search || "";
    if (typeof URLSearchParams === "undefined") {
      var match = search.match(/[?&](?:id|planId|floatPlanId)=([0-9]+)/i);
      return match ? numeric(match[1]) : 0;
    }
    var params = new URLSearchParams(search);
    return numeric(params.get("id") || params.get("planId") || params.get("floatPlanId"));
  }

  function getOneTripCheckoutReturn() {
    var search = window.location.search || "";
    var state = "";
    var product = "";
    if (!search) return "";
    if (typeof URLSearchParams === "undefined") {
      var stateMatch = search.match(/[?&]stripe_checkout=(success|cancel)(?:&|$)/i);
      var productMatch = search.match(/[?&]fpw_checkout=one_trip(?:&|$)/i);
      return stateMatch && productMatch ? String(stateMatch[1]).toLowerCase() : "";
    }
    var params = new URLSearchParams(search);
    state = String(params.get("stripe_checkout") || "").trim().toLowerCase();
    product = String(params.get("fpw_checkout") || "").trim().toLowerCase();
    return product === "one_trip" && (state === "success" || state === "cancel") ? state : "";
  }

  function clearOneTripCheckoutReturnFromLocation() {
    if (!window.history || typeof window.history.replaceState !== "function" || typeof URLSearchParams === "undefined") return;
    var params = new URLSearchParams(window.location.search || "");
    params.delete("stripe_checkout");
    params.delete("fpw_checkout");
    var query = params.toString();
    window.history.replaceState({}, document.title, window.location.pathname + (query ? "?" + query : "") + (window.location.hash || ""));
  }

  function sortByOrder(list, field) {
    return list.sort(function (a, b) {
      return numeric(a[field]) - numeric(b[field]);
    });
  }

  function findName(list, idField, labelField, id) {
    var targetId = numeric(id);
    for (var i = 0; i < list.length; i++) {
      if (numeric(list[i][idField]) === targetId) {
        return list[i][labelField] || "";
      }
    }
    return "";
  }

  function summarizeSelections(selections, sourceList, idField, labelField) {
    if (!selections.length) return "";
    var names = [];
    for (var i = 0; i < selections.length; i++) {
      var selectionId = numeric(selections[i][idField]);
      var found = null;
      for (var j = 0; j < sourceList.length; j++) {
        if (numeric(sourceList[j][idField]) === selectionId) {
          found = sourceList[j];
          break;
        }
      }
      if (found && found[labelField]) {
        names.push(found[labelField]);
      } else if (selectionId) {
        names.push("#" + selectionId);
      }
    }
    return names.join(", ");
  }

  function normalizeSearchQuery(value) {
    return String(value || "").toLowerCase().trim();
  }

  function toSearchableText(entry, fields) {
    var parts = [];
    for (var i = 0; i < fields.length; i++) {
      var key = fields[i];
      if (entry && entry[key] !== undefined && entry[key] !== null) {
        parts.push(String(entry[key]));
      }
    }
    return parts.join(" ").toLowerCase();
  }

  var RESCUE_AUTHORITY_SELECTION_FIELD = "RESCUE_AUTHORITY_SELECTION";
  var RESCUE_AUTHORITY_SELECTION_MESSAGE = "Select a rescue authority.";
  var RESCHEDULE_ETA_ERROR = "A final arrival after this departure could not be calculated. Check the route and try again, or choose a departure before the saved return.";
  var RESCHEDULE_PREVIEW_ERROR = "The revised final arrival could not be calculated. Check the route and try again.";
  var NA_RESCUE_CENTER_ID = -1;
  var NA_RESCUE_AUTHORITY_LABEL = "N/A - Call 911";
  var NA_RESCUE_AUTHORITY_PHONE = "911";

  function normalizeRouteDefaults(source) {
    var defaults = {
      IS_FROM_ROUTE: false,
      OPERATOR_ID: 0,
      OPERATOR_SOURCE: "",
      DATES_SOURCE: "",
      DEPARTING_FROM_DEFAULT: "",
      RETURNING_TO_DEFAULT: "",
      DEPARTURE_TIME_DEFAULT: "",
      RETURN_TIME_DEFAULT: "",
      LEG_COUNT: 0,
      LEGS: [],
      WAYPOINT_SELECTIONS: []
    };
    if (source && typeof source === "object") {
      Object.keys(source).forEach(function (key) {
        defaults[key] = source[key];
      });
    }
    defaults.IS_FROM_ROUTE = !!defaults.IS_FROM_ROUTE;
    defaults.OPERATOR_ID = numeric(defaults.OPERATOR_ID);
    defaults.LEG_COUNT = numeric(defaults.LEG_COUNT);
    defaults.LEGS = toArray(defaults.LEGS).map(function (leg) {
      return {
        routeInstanceLegId: numeric(leg.routeInstanceLegId || leg.ROUTEINSTANCELEGID),
        legOrder: numeric(leg.legOrder || leg.LEGORDER),
        startName: String(leg.startName || leg.STARTNAME || ""),
        endName: String(leg.endName || leg.ENDNAME || "")
      };
    }).sort(function (left, right) { return left.legOrder - right.legOrder; });
    defaults.WAYPOINT_SELECTIONS = toArray(defaults.WAYPOINT_SELECTIONS);
    return defaults;
  }

  function loadLegNotes(legs, savedNotes) {
    var notes = {};
    legs.forEach(function (leg) {
      if (leg.routeInstanceLegId > 0) notes[leg.routeInstanceLegId] = { text: "", savedText: "" };
    });
    toArray(savedNotes).forEach(function (item) {
      var note = notes[numeric(item.routeInstanceLegId || item.ROUTEINSTANCELEGID)];
      if (!note) return;
      note.text = String(item.noteText ?? item.NOTETEXT ?? "");
      note.savedText = note.text;
    });
    return notes;
  }

  function buildPlannedDelayRows(legs, storedDelays) {
    var savedByOrder = new Map();
    toArray(storedDelays).forEach(function (saved) {
      savedByOrder.set(numeric(saved.legOrder || saved.LEGORDER), saved);
    });
    return legs.slice(0, -1).map(function (leg, index) {
      var saved = savedByOrder.get(leg.legOrder);
      var minutes = 0;
      if (saved && leg.startName === (saved.startName || saved.STARTNAME || "")
          && leg.endName === (saved.endName || saved.ENDNAME || "")) {
        minutes = numeric(saved.minutes || saved.MINUTES);
      }
      return Object.assign({}, leg, {
        nextLegOrder: legs[index + 1].legOrder,
        delayMinutes: minutes, departureDate: "", departureTime: "",
        departureMinuteUtc: null, edited: false, error: "", hasOvernightWait: false
      });
    });
  }

  function formatStayLength(minutes, compact) {
    if (!minutes) return compact ? "0m" : "0 days, 0 hours, 0 minutes";
    var parts = [];
    [[Math.floor(minutes / 1440), "day"], [Math.floor(minutes % 1440 / 60), "hour"], [minutes % 60, "minute"]]
      .forEach(function (part) {
        if (part[0]) parts.push(compact ? part[0] + part[1][0] : part[0] + " " + part[1] + (part[0] === 1 ? "" : "s"));
      });
    return parts.join(compact ? " " : ", ");
  }

  function localStayMinute(utcMinute, timezone) {
    var date = new Date(utcMinute * 60000);
    return new Date(date.getTime() + getTimeZoneOffset(timezone, date, true)).toISOString().slice(0, 16);
  }

  function updatePlannedStay(stop, arrivalUtc, timezone) {
    var arrival = utcInstant(arrivalUtc);
    if (!arrival) {
      stop.error = "The projected arrival for this leg is unavailable.";
      return;
    }
    // A selected minute inherits the arrival's entire subminute component.
    // Those components cancel in the elapsed difference, even for submillisecond timestamps.
    var arrivalMinute = Math.floor(arrival.getTime() / 60000);
    var departureMinute = arrivalMinute + stop.delayMinutes;
    stop.error = "";
    if (!stop.edited) {
      var local = localStayMinute(departureMinute, timezone);
      stop.departureDate = local.slice(0, 10);
      stop.departureTime = local.slice(11);
    } else {
      var selected = stop.departureDate + "T" + stop.departureTime;
      if (!stop.departureDate || !stop.departureTime) {
        stop.error = "Enter both a planned departure date and time.";
        return;
      }
      // Preserve the occurrence already displayed or chosen during a repeated hour.
      if (stop.departureMinuteUtc !== null && localStayMinute(stop.departureMinuteUtc, timezone) === selected) {
        departureMinute = stop.departureMinuteUtc;
      } else if (localStayMinute(arrivalMinute, timezone) === selected) {
        departureMinute = arrivalMinute;
      } else {
        var resolved = plannedDelayDepartureUtc({ DEPARTURE_TIME: selected, DEPARTURE_TIMEZONE: timezone });
        departureMinute = Date.parse(resolved) / 60000;
        if (!Number.isSafeInteger(departureMinute) || localStayMinute(departureMinute, timezone) !== selected) {
          stop.error = "Enter a valid local departure time in " + timezone + ".";
          return;
        }
      }
      stop.departureMinuteUtc = departureMinute;
      if (departureMinute < arrivalMinute) {
        stop.error = "Planned departure cannot be earlier than the projected arrival.";
        return;
      }
      stop.delayMinutes = departureMinute - arrivalMinute;
    }
    stop.departureMinuteUtc = departureMinute;
  }

  function utcInstant(utc) {
    if (!utc) return null;
    var instant = String(utc).trim().replace(" ", "T");
    if (!/(Z|[+-]\d{2}:?\d{2})$/i.test(instant)) instant += "Z";
    var date = new Date(instant);
    return Number.isFinite(date.getTime()) ? date : null;
  }

  function formatPlannedTime(utc, timezone) {
    var date = utcInstant(utc);
    if (!date) return "";
    return date.toLocaleString("en-US", {
      timeZone: timezone, month: "short", day: "numeric", year: "numeric",
      hour: "numeric", minute: "2-digit", timeZoneName: "short"
    });
  }

  var itineraryUtcFormatter = new Intl.DateTimeFormat("en-US", {
    timeZone: "UTC", month: "short", day: "numeric",
    hour: "2-digit", minute: "2-digit", hourCycle: "h23", timeZoneName: "short"
  });

  function formatItineraryUtc(instant) {
    return instant ? itineraryUtcFormatter.format(instant) : "";
  }

  var FLOATPLAN_VALIDATION_RULES = {
    NAME: {
      presence: {
        allowEmpty: false,
        message: "Float plan name is required."
      }
    },
    VESSELID: {
      presence: {
        allowEmpty: false,
        message: "Select a vessel."
      },
      numericality: {
        onlyInteger: true,
        greaterThan: 0,
        message: "Select a vessel."
      }
    },
    OPERATORID: {
      presence: {
        allowEmpty: false,
        message: "Select an operator."
      },
      numericality: {
        onlyInteger: true,
        greaterThan: 0,
        message: "Select an operator."
      }
    },
    DEPARTING_FROM: {
      presence: {
        allowEmpty: false,
        message: "Departure location is required."
      }
    },
    DEPARTURE_TIME: {
      presence: {
        allowEmpty: false,
        message: "Departure date and time are required."
      }
    },
    DEPARTURE_TIMEZONE: {
      presence: {
        allowEmpty: false,
        message: "Departure time zone is required."
      }
    },
    RETURNING_TO: {
      presence: {
        allowEmpty: false,
        message: "Return location is required."
      }
    },
    RETURN_TIME: {
      presence: {
        allowEmpty: false,
        message: "Return date and time are required."
      }
    },
    RETURN_TIMEZONE: {
      presence: {
        allowEmpty: false,
        message: "Return time zone is required."
      }
    },
    EMAIL: {
      presence: {
        allowEmpty: false,
        message: "Email is required."
      },
      email: {
        message: "Enter a valid email address."
      }
    },
    RESCUE_AUTHORITY: {
      presence: {
        allowEmpty: false,
        message: "Rescue authority is required."
      }
    },
    RESCUE_AUTHORITY_PHONE: {
      presence: {
        allowEmpty: false,
        message: "Rescue authority phone is required."
      }
    }
  };

  var REQUIRED_FLOATPLAN_KEYS = [
    "NAME",
    "VESSELID",
    "OPERATORID",
    "DEPARTING_FROM",
    "DEPARTURE_TIME",
    "DEPARTURE_TIMEZONE",
    "RETURNING_TO",
    "RETURN_TIME",
    "RETURN_TIMEZONE",
    "RESCUE_AUTHORITY",
    "RESCUE_AUTHORITY_PHONE"
  ];

  function buildFloatplanConstraints(keys) {
    var result = {};
    keys.forEach(function (key) {
      var rule = FLOATPLAN_VALIDATION_RULES[key];
      if (rule) {
        result[key] = rule;
      }
    });
    return result;
  }

  function isEmptyValue(value) {
    if (value === undefined || value === null) {
      return true;
    }
    if (typeof value === "string") {
      return value.trim().length === 0;
    }
    return false;
  }


  function getPresenceMessageFor(key) {
    var rule = FLOATPLAN_VALIDATION_RULES[key];
    if (rule && rule.presence && rule.presence.message) {
      return rule.presence.message;
    }
    return "This field is required.";
  }

  function getTimeZoneOffset(timeZone, date, useZeroMidnight) {
    if (!timeZone || !date) return 0;
    try {
      var formatter = new Intl.DateTimeFormat("en-US", {
        timeZone: timeZone,
        year: "numeric",
        month: "2-digit",
        day: "2-digit",
        hour: "2-digit",
        minute: "2-digit",
        second: "2-digit",
        hour12: false
      });
      var parts = formatter.formatToParts(date);
      var values = {};
      for (var i = 0; i < parts.length; i++) {
        var part = parts[i];
        if (part.type !== "literal") {
          values[part.type] = part.value;
        }
      }
      var tzMillis = Date.UTC(
        parseInt(values.year, 10),
        parseInt(values.month, 10) - 1,
        parseInt(values.day, 10),
        useZeroMidnight ? parseInt(values.hour, 10) % 24 : parseInt(values.hour, 10),
        parseInt(values.minute, 10),
        parseInt(values.second, 10)
      );
      return tzMillis - date.getTime();
    } catch (err) {
      return 0;
    }
  }

  function parseDateTimeInTimeZone(value, timeZone) {
    if (!value && value !== 0) return null;
    var raw = String(value).trim();
    if (!raw) return null;
    if (/^\d{4}-\d{2}-\d{2} \d{2}:\d{2}/.test(raw)) {
      raw = raw.replace(" ", "T");
    }
    var match = raw.match(/^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2})(?::(\d{2}))?)?/);
    if (!match) {
      var parsed = new Date(raw);
      return isNaN(parsed.getTime()) ? null : parsed;
    }
    var year = parseInt(match[1], 10);
    var month = parseInt(match[2], 10) - 1;
    var day = parseInt(match[3], 10);
    var hour = parseInt(match[4] || "0", 10);
    var minute = parseInt(match[5] || "0", 10);
    var second = parseInt(match[6] || "0", 10);
    var utcDate = new Date(Date.UTC(year, month, day, hour, minute, second));
    if (!timeZone) {
      return utcDate;
    }
    var offset = getTimeZoneOffset(timeZone, utcDate);
    return new Date(utcDate.getTime() - offset);
  }

  function toClientUtcIso(value, timeZone) {
    var parsed = parseDateTimeInTimeZone(value, timeZone);
    return parsed && !isNaN(parsed.getTime()) ? parsed.toISOString() : "";
  }

  // A datetime-local field needs one valid instant, including on DST change days.
  function arrivalRevisionUtcIso(localValue, timeZone) {
    var wall = Date.parse(toDateTimeLocal(localValue) + ":00Z");
    if (!Number.isFinite(wall) || !timeZone) return "";
    var oneDay = 24 * 60 * 60 * 1000;
    var matches = [];
    [wall - oneDay, wall + oneDay].forEach(function (sample) {
      var offset = getTimeZoneOffset(timeZone, new Date(sample), true);
      var candidate = new Date(wall - offset);
      if (candidate.getTime() + getTimeZoneOffset(timeZone, candidate, true) === wall
          && matches.indexOf(candidate.getTime()) < 0) {
        matches.push(candidate.getTime());
      }
    });
    return matches.length === 1 ? new Date(matches[0]).toISOString() : "";
  }

  function hasActualDeparture(plan) {
    if (!plan) return false;
    return truthyAccessValue(plan.HAS_ACTUAL_DEPARTURE)
      || !!String(plan.ACTUAL_DEPARTURE_AT_UTC == null ? "" : plan.ACTUAL_DEPARTURE_AT_UTC).trim();
  }

  function plannedDelayDepartureUtc(plan) {
    if (hasActualDeparture(plan)) return plan.DEPARTURE_TIME_UTC;
    return arrivalRevisionUtcIso(plan.DEPARTURE_TIME, plan.DEPARTURE_TIMEZONE)
      || toClientUtcIso(plan.DEPARTURE_TIME, plan.DEPARTURE_TIMEZONE);
  }

  // The picker displays minutes. Retain the saved or suggested pair while those
  // fields are untouched, including seconds and the occurrence of a repeated hour.
  function applyPreciseClock(plan, field, clock) {
    if (!clock || !clock.local || plan[field + "_TIMEZONE"] !== clock.zone
        || toDateTimeLocal(clock.local) !== plan[field + "_TIME"]) return false;
    var instant = utcInstant(clock.utc);
    if (!instant) return false;
    plan[field + "_TIME"] = clock.local;
    plan[field + "_TIME_UTC"] = instant.toISOString();
    return true;
  }

  function retainRouteReturn(plan, suggestion) {
    var value = toDateTimeLocal(plan.RETURN_TIME);
    return !!value && (value !== suggestion.lastReturnTime || suggestion.manualReturnEdited || suggestion.reschedulingDraft);
  }

  function applyClientUtcFields(plan) {
    if (!plan) return;
    if (!hasActualDeparture(plan)) {
      plan.DEPARTURE_TIME_UTC = toClientUtcIso(plan.DEPARTURE_TIME, plan.DEPARTURE_TIMEZONE);
    }
    if (String(plan.STATUS).toUpperCase() === "ACTIVE") {
      if (plan.REVISE_ARRIVAL_DEADLINE) {
        plan.RETURN_TIME_UTC = arrivalRevisionUtcIso(plan.RETURN_TIME, plan.RETURN_TIMEZONE);
      }
    } else {
      plan.RETURN_TIME_UTC = toClientUtcIso(plan.RETURN_TIME, plan.RETURN_TIMEZONE);
    }
  }

  var STEP_VALIDATION_CONSTRAINTS = {
    1: buildFloatplanConstraints(["NAME", "VESSELID", "OPERATORID"]),
    2: buildFloatplanConstraints([
      "DEPARTING_FROM",
      "DEPARTURE_TIME",
      "DEPARTURE_TIMEZONE",
      "RETURNING_TO",
      "RETURN_TIME",
      "RETURN_TIMEZONE"
    ]),
    3: buildFloatplanConstraints([]),
    6: buildFloatplanConstraints(REQUIRED_FLOATPLAN_KEYS)
  };

  function createWizardApp(options) {
    options = options || {};
    var disposed = false;
    var saveNoticeTimer = null;
    var onSaved = options.onSaved;
    var onDeleted = options.onDeleted;
    var initialMemberAccess = options.memberAccess && typeof options.memberAccess === "object"
      ? options.memberAccess
      : {};
    var initialPlanId = numeric(options.planId || 0);
    var contactStep = numeric(options.contactStep || 0);
    var returnSurface = String(options.returnSurface || "standalone_wizard").trim().toLowerCase();
    if (["dashboard_modal", "standalone_wizard"].indexOf(returnSurface) === -1) {
      returnSurface = "standalone_wizard";
    }
    if (!initialPlanId) {
      initialPlanId = getPlanIdFromQuery();
    }
    var totalSteps = numeric(options.totalSteps || 0) || 6;
    var oneTripCheckoutReturn = getOneTripCheckoutReturn();
    if (oneTripCheckoutReturn) {
      clearOneTripCheckoutReturnFromLocation();
    }
    var initialStep = oneTripCheckoutReturn ? totalSteps : numeric(options.startStep || 1);
    if (initialStep < 1) {
      initialStep = 1;
    }
    if (initialStep > totalSteps) {
      initialStep = totalSteps;
    }

    var app = Vue.createApp({
      data: function () {
      return {


        fieldErrors: {

        },


        step: initialStep,
        stepMotion: 0,
        completedThrough: 0,
        totalSteps: totalSteps,
        isLoading: true,
        isSaving: false,
        checkoutBusy: false,
        basicReviewConfirmationOpen: false,
        basicReviewLoading: false,
        basicReviewSending: false,
        basicReviewContacts: [],
        basicReviewSelectedContactId: 0,
        basicReviewIdempotencyKey: "",
        statusMessage: null,
        savedStatusText: "Float plan saved successfully.",
        memberAccess: initialMemberAccess,
        memberProfile: { fName: "", lName: "", displayName: "", hasName: false },
        memberFirstName: "",
        memberLastName: "",
        memberNameError: "",
        premiumSendReceipt: { found: false },
        timezones: DEFAULT_TIMEZONES.slice(),
        fp: {
          FLOATPLAN: createEmptyFloatPlan(),
          PASSENGERS: [],
          CONTACTS: [],
          WAYPOINTS: []
        },
        vessels: [],
        operators: [],
        passengers: [],
        contacts: [],
        waypoints: [],
        rescueCenters: [],
        homePort: null,
        homePortTimezone: "",
        selectedRescueCenterId: 0,
        NA_RESCUE_CENTER_ID: NA_RESCUE_CENTER_ID,
        rescueCenterSyncing: false,
        pdfPreviewUrl: "",
        pdfPreviewBlob: null,
        pdfPreviewObjectUrl: "",
        pdfPreviewLoading: false,
        pdfPreviewError: "",
        pdfPreviewRequestId: 0,
        contactStep: contactStep,
        returnSurface: returnSurface,
        initialPlanId: initialPlanId,
        manifestActiveTab: "passengers",
        passengerSearchQuery: "",
        contactSearchQuery: "",
        manifestSummaryOpen: true,
        waypointSearchQuery: "",
        mobileWaypointsSummaryOpen: true,
        routeDefaults: normalizeRouteDefaults({}),
        legNotes: {},
        plannedDelayRows: [],
        expandedItineraryLegs: {},
        plannedDelayEdited: false,
        scheduleByLeg: {},
        suggestedReturnLabel: "",
        suggestedReturnUtcLabel: "",
        scheduleError: "",
        preciseRouteClocks: {},
        routeReturnSuggestion: {
          isLoading: false,
          pending: null,
          requestId: 0,
          applying: false,
          lastReturnTime: "",
          lastReturnTimezone: "",
          manualReturnEdited: false,
          reschedulingDraft: false,
          updatedReturnNotice: ""
        }
      };
    },

    computed: {
      needsRescheduledReturn: function () {
        if (!this.routeReturnSuggestion.reschedulingDraft) return false;
        var plan = this.buildSavePayload().FLOATPLAN;
        var departure = utcInstant(plan.DEPARTURE_TIME_UTC);
        var declared = utcInstant(plan.RETURN_TIME_UTC);
        return !!(departure && declared && declared <= departure);
      },

      showRouteItinerary: function () {
        return this.isFromRoutePlan() && this.routeDefaults.LEGS.length > 0 && String(this.fp.FLOATPLAN.STATUS).toUpperCase() === "DRAFT";
      },

      itineraryLegs: function () {
        var zone = this.fp.FLOATPLAN.DEPARTURE_TIMEZONE;
        var formatter = zone && Object.keys(this.scheduleByLeg).length ? new Intl.DateTimeFormat("en-US", {
          timeZone: zone, month: "short", day: "numeric", hour: "numeric", minute: "2-digit", timeZoneName: "short"
        }) : null;
        function display(instant) { return instant && formatter ? formatter.format(instant) : "—"; }
        return this.routeDefaults.LEGS.map(function (leg, index) {
          var stop = this.plannedDelayRows[index];
          var schedule = this.scheduleByLeg[leg.legOrder] || {};
          var departure = utcInstant(schedule.departureUtc);
          var arrival = utcInstant(schedule.arrivalUtc);
          var planned = stop && !stop.error && stop.departureMinuteUtc != null && schedule.arrivalUtc
            ? new Date(stop.departureMinuteUtc * 60000) : null;
          var nextLeg = stop && stop.hasOvernightWait && this.scheduleByLeg[stop.nextLegOrder];
          return {
            leg: leg, stop: stop, note: this.legNotes[leg.routeInstanceLegId],
            originDeparture: display(departure), originDepartureUtcLabel: formatItineraryUtc(departure),
            arrival: display(arrival), arrivalUtcLabel: formatItineraryUtc(arrival),
            plannedDeparture: display(planned), plannedDepartureUtcLabel: formatItineraryUtc(planned),
            overnightDepartureUtcLabel: nextLeg ? formatItineraryUtc(utcInstant(nextLeg.departureUtc)) : ""
          };
        }, this);
      },

      showPlannedDelays: function () {
        return this.plannedDelayRows.length > 0 && String(this.fp.FLOATPLAN.STATUS).toUpperCase() === "DRAFT";
      },

      hasDelayScheduleToSave: function () {
        return this.showPlannedDelays && (this.plannedDelayEdited ||
          this.plannedDelayRows.some(function (row) { return row.delayMinutes > 0; }));
      },

      plannedDelayError: function () {
        var invalid = this.plannedDelayRows.find(function (row) { return row.error; });
        return invalid ? "Leg " + invalid.legOrder + ": " + invalid.error : "";
      },

      memberNameRequired: function () {
        return !this.memberProfile.hasName;
      },

      memberDisplayName: function () {
        return this.memberProfile.displayName || "";
      },

      isScheduledDepartureReadOnly: function () {
        return hasActualDeparture(this.fp.FLOATPLAN);
      },

      premiumSendCreditCount: function () {
        return numeric(memberAccessValue(this.memberAccess, "premiumSendCreditCount", 0));
      },

      hasGeneralPremiumAccess: function () {
        return truthyAccessValue(memberAccessValue(this.memberAccess, "hasGeneralPremium", false))
          || truthyAccessValue(memberAccessValue(this.memberAccess, "hasPremium", false));
      },

      hasCommittedPremiumSend: function () {
        return truthyAccessValue(memberAccessValue(this.premiumSendReceipt, "found", false));
      },

      canSendPremiumFloatPlan: function () {
        return this.hasCommittedPremiumSend
          || truthyAccessValue(memberAccessValue(this.memberAccess, "canSendPremiumFloatPlan", false));
      },

      oneTripCheckoutAvailable: function () {
        return truthyAccessValue(memberAccessValue(this.memberAccess, "oneTripCheckoutAvailable", false));
      },

      premiumSendAvailabilityMessage: function () {
        if (this.hasCommittedPremiumSend) {
          return "Premium Save & Send is already committed for this float plan. Retrying returns the original result without another email or credit.";
        }
        if (this.hasGeneralPremiumAccess) {
          return "Your active Premium membership includes Premium Save & Send. No credit will be consumed.";
        }
        if (this.premiumSendCreditCount > 0) {
          return this.premiumSendCreditCount + " Premium Send Credit" + (this.premiumSendCreditCount === 1 ? "" : "s") + " available.";
        }
        return "Your Draft and planning work are preserved. Premium Save & Send requires one credit or an active membership.";
      },

      currentVesselName: function () {
        return findName(this.vessels, "VESSELID", "VESSELNAME", this.fp.FLOATPLAN.VESSELID) || "(none selected)";
      },

      currentOperatorName: function () {
        return findName(this.operators, "OPERATORID", "OPERATORNAME", this.fp.FLOATPLAN.OPERATORID) || "(none selected)";
      },

      passengerSummary: function () {
        return summarizeSelections(this.fp.PASSENGERS, this.passengers, "PASSENGERID", "PASSENGERNAME");
      },

      contactSummary: function () {
        return summarizeSelections(this.fp.CONTACTS, this.contacts, "CONTACTID", "CONTACTNAME");
      },

      selectedPassengerDetails: function () {
        var details = [];
        var selected = Array.isArray(this.fp.PASSENGERS) ? this.fp.PASSENGERS : [];
        var source = Array.isArray(this.passengers) ? this.passengers : [];
        for (var i = 0; i < selected.length; i++) {
          var selectedId = numeric(selected[i].PASSENGERID);
          if (!selectedId) continue;
          var label = "";
          for (var j = 0; j < source.length; j++) {
            if (numeric(source[j].PASSENGERID) === selectedId) {
              label = (source[j].PASSENGERNAME || "").toString().trim();
              break;
            }
          }
          details.push({
            id: selectedId,
            label: label || ("Passenger #" + selectedId)
          });
        }
        return details;
      },

      selectedContactDetails: function () {
        var details = [];
        var selected = Array.isArray(this.fp.CONTACTS) ? this.fp.CONTACTS : [];
        var source = Array.isArray(this.contacts) ? this.contacts : [];
        for (var i = 0; i < selected.length; i++) {
          var selectedId = numeric(selected[i].CONTACTID);
          if (!selectedId) continue;
          var label = "";
          for (var j = 0; j < source.length; j++) {
            if (numeric(source[j].CONTACTID) === selectedId) {
              label = (source[j].CONTACTNAME || "").toString().trim();
              break;
            }
          }
          details.push({
            id: selectedId,
            label: label || ("Contact #" + selectedId)
          });
        }
        return details;
      },

      basicReviewSelectedContact: function () {
        var targetId = numeric(this.basicReviewSelectedContactId);
        for (var i = 0; i < this.basicReviewContacts.length; i++) {
          if (numeric(this.basicReviewContacts[i].CONTACTID) === targetId) {
            return this.basicReviewContacts[i];
          }
        }
        return null;
      },

      canContinueBasicReviewSend: function () {
        return !!(
          this.basicReviewSelectedContact
          && this.basicReviewSelectedContact.VALID_EMAIL
          && !this.basicReviewSending
          && !this.isSaving
        );
      },

      filteredPassengers: function () {
        var list = Array.isArray(this.passengers) ? this.passengers : [];
        var query = normalizeSearchQuery(this.passengerSearchQuery);
        if (!query) {
          return list;
        }
        return list.filter(function (entry) {
          var searchable = toSearchableText(entry, [ "PASSENGERNAME", "PHONE", "NOTES", "passengerName", "phone", "notes" ]);
          return searchable.indexOf(query) !== -1;
        });
      },

      filteredContacts: function () {
        var list = Array.isArray(this.contacts) ? this.contacts : [];
        var query = normalizeSearchQuery(this.contactSearchQuery);
        if (!query) {
          return list;
        }
        return list.filter(function (entry) {
          var searchable = toSearchableText(entry, [ "CONTACTNAME", "PHONE", "EMAIL", "contactName", "phone", "email" ]);
          return searchable.indexOf(query) !== -1;
        });
      },

      selectedWaypointDetails: function () {
        var details = [];
        var selected = Array.isArray(this.fp.WAYPOINTS) ? this.fp.WAYPOINTS : [];
        var source = Array.isArray(this.waypoints) ? this.waypoints : [];
        for (var i = 0; i < selected.length; i++) {
          var selectedId = numeric(selected[i].WAYPOINTID);
          if (!selectedId) continue;
          var label = "";
          for (var j = 0; j < source.length; j++) {
            if (numeric(source[j].WAYPOINTID) === selectedId) {
              label = (source[j].WAYPOINTNAME || "").toString().trim();
              break;
            }
          }
          details.push({
            id: selectedId,
            label: label || ("Waypoint #" + selectedId),
            position: details.length + 1
          });
        }
        return details;
      },

      filteredWaypoints: function () {
        var list = Array.isArray(this.waypoints) ? this.waypoints : [];
        var query = normalizeSearchQuery(this.waypointSearchQuery);
        if (!query) {
          return list;
        }
        return list.filter(function (entry) {
          var searchable = toSearchableText(entry, [ "WAYPOINTNAME", "NOTES", "CITY", "STATE", "waypointName", "notes", "city", "state" ]);
          return searchable.indexOf(query) !== -1;
        });
      },

      waypointSummary: function () {
        return summarizeSelections(this.fp.WAYPOINTS, this.waypoints, "WAYPOINTID", "WAYPOINTNAME");
      },
      nextButtonLabel: function () {
        return this.step === this.totalSteps - 1 ? "Review Float Plan" : "Next";
      },
      navigationBusy: function () {
        return !!(this.stepMotion || this.isSaving || this.checkoutBusy || this.basicReviewSending || this.basicReviewLoading);
      }
    },

    watch: {
      step: function (nextStep, prevStep) {
        if (nextStep !== prevStep) {
          this.clearStatus();
          if (nextStep === this.totalSteps) {
            this.loadPdfPreview();
          }
        }
      },
      "fp.FLOATPLAN.RESCUE_AUTHORITY": function () {
        this.syncRescueCenterSelection();
      },
      "fp.FLOATPLAN.RESCUE_AUTHORITY_PHONE": function () {
        this.syncRescueCenterSelection();
      },
      "fp.FLOATPLAN.DEPARTURE_TIME": function () {
        this.requestRouteReturnSuggestion();
      },
      "fp.FLOATPLAN.DEPARTURE_TIMEZONE": function () {
        this.requestRouteReturnSuggestion();
      },
      "fp.FLOATPLAN.RETURN_TIME": function (nextValue) {
        this.handleReturnTimeChanged(nextValue);
      }
    },

    created: function () {
      this.loadBootstrap();
    },

    methods: {


      
      validateStep: function (stepNumber) {
        this.clearFieldErrors();
        if (this.showPlannedDelays && stepNumber === this.totalSteps - 1 && this.plannedDelayError) {
          this.expandInvalidItineraryLegs();
          this.setStatus(this.plannedDelayError, false);
          return false;
        }

        var payload = this.fp ? this.fp.FLOATPLAN || {} : {};
        var constraints = STEP_VALIDATION_CONSTRAINTS[stepNumber];
        var validator = window.validate;
        var needsContactValidation = stepNumber === this.contactStep;

        // If no validator, allow step
        if ((!constraints || typeof validator !== "function") && !needsContactValidation) {
          return true;
        }

        // Validate.js returns object map when format is "grouped"
        var errors = null;
        if (constraints && typeof validator === "function") {
          errors = validator(payload, constraints, { format: "grouped", fullMessages: false });
        }


        // Custom cross-field rules for step 2 (or final step 6)
        if ((stepNumber === 2 || stepNumber === 6) && payload.DEPARTURE_TIME && payload.RETURN_TIME) {
          var routeDraft = this.isFromRoutePlan() && String(payload.STATUS).toUpperCase() === "DRAFT";
          var exact = routeDraft ? this.buildSavePayload().FLOATPLAN : null;
          var depart = exact ? utcInstant(exact.DEPARTURE_TIME_UTC) : parseDateTimeInTimeZone(payload.DEPARTURE_TIME, payload.DEPARTURE_TIMEZONE);
          var ret = exact ? utcInstant(exact.RETURN_TIME_UTC) : parseDateTimeInTimeZone(payload.RETURN_TIME, payload.RETURN_TIMEZONE);
          var now = new Date();
          if (depart && ret && ret <= depart) {
            if (!errors) errors = {};
            errors.RETURN_TIME = ["Return must be after departure."];
          }
          if (ret && ret < now) {
            if (!errors) errors = {};
            errors.RETURN_TIME = ["Return must be in the future."];
          }
          if (errors && errors.RETURN_TIME && this.routeReturnSuggestion.reschedulingDraft) {
            errors.DEPARTURE_TIME = [this.needsRescheduledReturn ? RESCHEDULE_ETA_ERROR :
              "The saved return is in the past. Choose a future departure to recalculate the trip."];
            delete errors.RETURN_TIME;
          }
        }

        if (stepNumber === 3 || stepNumber === 6) {
          var rescueSelectedId = numeric(this.selectedRescueCenterId);
          var rescueIsNotApplicable = rescueSelectedId === NA_RESCUE_CENTER_ID;
          var rescueIsValid = rescueSelectedId > 0 || rescueIsNotApplicable;
          if (rescueIsNotApplicable && errors && errors.RESCUE_AUTHORITY_PHONE) {
            delete errors.RESCUE_AUTHORITY_PHONE;
            if (!Object.keys(errors).length) {
              errors = null;
            }
          }
          if (!rescueIsValid) {
            if (!errors) errors = {};
            errors[RESCUE_AUTHORITY_SELECTION_FIELD] = [RESCUE_AUTHORITY_SELECTION_MESSAGE];
          }
        }

        if (needsContactValidation) {
          var contactCount = 0;
          var selectedContacts = (this.fp && Array.isArray(this.fp.CONTACTS)) ? this.fp.CONTACTS : [];
          for (var contactIndex = 0; contactIndex < selectedContacts.length; contactIndex++) {
            if (numeric(selectedContacts[contactIndex].CONTACTID) > 0) {
              contactCount++;
            }
          }
          if (contactCount <= 0) {
            if (!errors) errors = {};
            errors.CONTACTS = ["Select at least one contact."];
          }
        }

        if (!errors) {
          this.clearStatus(); // keep your existing status alert behavior optional
          return true;
        }

        // Push each field’s first message into fieldErrors
        var keys = Object.keys(errors);
        for (var i = 0; i < keys.length; i++) {
          var field = keys[i];
          var msgArr = errors[field];
          var msg = (Array.isArray(msgArr) && msgArr.length) ? msgArr[0] : "Invalid value.";
          this.setFieldError(field, msg);
        }

        this.clearStatus();
        this.$nextTick(this.focusFirstError);
        return false;
      },

      validateStepsThrough: function (targetStep, firstStep = 1) {
        var lastStep = Math.min(numeric(targetStep), this.totalSteps);
        for (var stepNumber = firstStep; stepNumber <= lastStep; stepNumber++) {
          if (!this.validateStep(stepNumber)) {
            if (this.step !== stepNumber) {
              this.step = stepNumber;
            }
            this.$nextTick(this.focusFirstError);
            return false;
          }
        }
        return true;
      },

      clearFieldError: function (field) {
        if (this.fieldErrors && this.fieldErrors[field]) {
          delete this.fieldErrors[field];
        }
      },

      applyHomePortDefaults: function () {
        if (!this.homePort || !this.homePort.isHomePort) {
          return;
        }
        var plan = this.fp && this.fp.FLOATPLAN ? this.fp.FLOATPLAN : {};
        if (isEmptyValue(plan.DEPARTING_FROM)) {
          plan.DEPARTING_FROM = "Home Port";
        }
        if (isEmptyValue(plan.RETURNING_TO)) {
          plan.RETURNING_TO = "Home Port";
        }
        var timezone = this.homePortTimezone || getTimezoneForState(this.homePort.state);
        if (timezone && isEmptyValue(plan.DEPARTURE_TIMEZONE)) {
          plan.DEPARTURE_TIMEZONE = timezone;
        }
        if (timezone && isEmptyValue(plan.RETURN_TIMEZONE)) {
          plan.RETURN_TIMEZONE = timezone;
        }
      },

      isFromRoutePlan: function () {
        if (this.routeDefaults && this.routeDefaults.IS_FROM_ROUTE) {
          return true;
        }
        return numeric(this.fp && this.fp.FLOATPLAN ? this.fp.FLOATPLAN.ROUTE_INSTANCE_ID : 0) > 0;
      },

      applyRouteDefaults: function () {
        if (!this.isFromRoutePlan()) {
          return;
        }
        var plan = this.fp && this.fp.FLOATPLAN ? this.fp.FLOATPLAN : {};
        var defaults = this.routeDefaults || {};
        var chosenOperatorId = numeric(defaults.OPERATOR_ID);
        if (numeric(plan.OPERATORID) <= 0) {
          if (chosenOperatorId <= 0 && Array.isArray(this.operators) && this.operators.length) {
            chosenOperatorId = numeric(this.operators[0].OPERATORID);
            if (chosenOperatorId > 0) {
              defaults.OPERATOR_SOURCE = "first_available";
            }
          }
          if (chosenOperatorId > 0) {
            plan.OPERATORID = chosenOperatorId;
          }
        }

        if (isEmptyValue(plan.DEPARTING_FROM) && defaults.DEPARTING_FROM_DEFAULT) {
          plan.DEPARTING_FROM = defaults.DEPARTING_FROM_DEFAULT;
        }
        if (isEmptyValue(plan.RETURNING_TO) && defaults.RETURNING_TO_DEFAULT) {
          plan.RETURNING_TO = defaults.RETURNING_TO_DEFAULT;
        }
        if (isEmptyValue(plan.DEPARTURE_TIMEZONE)) {
          plan.DEPARTURE_TIMEZONE = this.homePortTimezone || "";
        }
        if (isEmptyValue(plan.RETURN_TIMEZONE)) {
          plan.RETURN_TIMEZONE = this.homePortTimezone || "";
        }

        if ((!Array.isArray(this.fp.WAYPOINTS) || !this.fp.WAYPOINTS.length) && Array.isArray(defaults.WAYPOINT_SELECTIONS) && defaults.WAYPOINT_SELECTIONS.length) {
          this.fp.WAYPOINTS = sortByOrder(
            defaults.WAYPOINT_SELECTIONS
              .map(normalizeWaypointSelection)
              .filter(function (item) { return !!item; }),
            "SORT_ORDER"
          );
        }
      },

      handleReturnTimeChanged: function (nextValue) {
        var state = this.routeReturnSuggestion;
        if (!state || state.applying) {
          return;
        }
        var normalizedValue = toDateTimeLocal(nextValue);
        if (!normalizedValue) {
          state.manualReturnEdited = false;
          state.lastReturnTime = "";
          state.lastReturnTimezone = "";
          this.requestRouteReturnSuggestion();
          return;
        }
        if (state.lastReturnTime && normalizedValue === state.lastReturnTime) {
          return;
        }
        state.manualReturnEdited = true;
      },

      handleDepartureTimingChanged: function (field) {
        var plan = this.fp.FLOATPLAN;
        var state = this.routeReturnSuggestion;
        if (plan.FLOATPLANID > 0 && String(plan.STATUS).toUpperCase() === "DRAFT" && !hasActualDeparture(plan) &&
            plan.RETURN_TIME && (plan.RETURN_TIME_UTC || retainRouteReturn(plan, state))) {
          state.reschedulingDraft = true;
        }
        if (this.statusMessage && [state.updatedReturnNotice, RESCHEDULE_ETA_ERROR, RESCHEDULE_PREVIEW_ERROR].includes(this.statusMessage.message)) {
          this.clearStatus();
        }
        if (this.getError("DEPARTURE_TIME") === RESCHEDULE_ETA_ERROR) this.clearFieldError("DEPARTURE_TIME");
        state.updatedReturnNotice = "";
        if (field === "DEPARTURE_TIMEZONE") {
          this.fp.FLOATPLAN.RETURN_TIMEZONE = this.fp.FLOATPLAN.DEPARTURE_TIMEZONE;
        }
        this.preciseRouteClocks.DEPARTURE = null;
        this.clearFieldError(field);
        this.$nextTick(this.requestRouteReturnSuggestion);
      },

      resolveRescheduledReturn: async function () {
        // The departure input queues its preview on the next Vue tick.
        await this.$nextTick();
        var state = this.routeReturnSuggestion;
        if (this.needsRescheduledReturn && !state.pending) this.requestRouteReturnSuggestion();
        while (this.needsRescheduledReturn && state.pending) await state.pending;
        if (!this.needsRescheduledReturn) return true;
        this.setFieldError("DEPARTURE_TIME", RESCHEDULE_ETA_ERROR);
        if (this.step === 2) this.$nextTick(this.focusFirstError);
        else this.setStatus(RESCHEDULE_ETA_ERROR, false);
        return false;
      },

      handleReturnTimeInput: function () {
        var self = this;
        this.preciseRouteClocks.RETURN = null;
        this.clearFieldError("RETURN_TIME");
        this.routeReturnSuggestion.manualReturnEdited = true;
        this.$nextTick(function () {
          self.handleReturnTimeChanged(self.fp.FLOATPLAN.RETURN_TIME);
        });
      },

      handleReturnTimezoneInput: function () {
        this.clearFieldError("RETURN_TIMEZONE");
        this.preciseRouteClocks.RETURN = null;
        if (this.isFromRoutePlan() && this.fp.FLOATPLAN.RETURN_TIME) {
          this.routeReturnSuggestion.manualReturnEdited = true;
        }
      },

      plannedDelayPayload: function () {
        return this.plannedDelayRows.map(function (row) {
          return {
            legOrder: row.legOrder, startName: row.startName, endName: row.endName,
            minutes: row.delayMinutes
          };
        });
      },

      noteLength: function (value) {
        return Array.from(value).length;
      },

      editLegNote: function (note, input) {
        var text = input.value;
        var overflow = this.noteLength(text) - 1000;
        if (overflow > 0) {
          // Limit the insertion without dropping existing text after the caret.
          var caret = input.selectionStart;
          var prefix = Array.from(text.slice(0, caret));
          var kept = prefix.slice(0, Math.max(0, prefix.length - overflow)).join("");
          text = kept + text.slice(caret);
          input.value = text;
          input.setSelectionRange(kept.length, kept.length);
        }
        note.text = text;
      },

      buildSavePayload: function () {
        var plan = Object.assign({}, this.fp.FLOATPLAN);
        if (this.showRouteItinerary) {
          var changes = [];
          this.routeDefaults.LEGS.forEach(function (leg) {
            var note = this.legNotes[leg.routeInstanceLegId];
            if (note && note.text !== note.savedText) {
              changes.push({ routeInstanceLegId: leg.routeInstanceLegId, noteText: note.text });
            }
          }, this);
          if (changes.length) plan.LEG_NOTES = changes;
        }
        applyClientUtcFields(plan);
        if (this.showPlannedDelays) {
          plan.PLANNED_LEG_DELAYS = this.plannedDelayPayload();
        } else {
          delete plan.PLANNED_LEG_DELAYS;
        }
        if (this.isFromRoutePlan() && String(plan.STATUS).toUpperCase() === "DRAFT") {
          if (!applyPreciseClock(plan, "DEPARTURE", this.preciseRouteClocks.DEPARTURE) && plan.DEPARTURE_TIME) {
            plan.DEPARTURE_TIME_UTC = plannedDelayDepartureUtc(plan);
          }
          if (!applyPreciseClock(plan, "RETURN", this.preciseRouteClocks.RETURN) && plan.RETURN_TIME) {
            plan.RETURN_TIME_UTC = arrivalRevisionUtcIso(plan.RETURN_TIME, plan.RETURN_TIMEZONE) || plan.RETURN_TIME_UTC;
          }
        }
        return { FLOATPLAN: plan, PASSENGERS: this.fp.PASSENGERS, CONTACTS: this.fp.CONTACTS, WAYPOINTS: this.fp.WAYPOINTS };
      },

      saveCurrentPlan: async function () {
        var plan = this.fp.FLOATPLAN;
        var state = this.routeReturnSuggestion;
        if (this.needsRescheduledReturn && !(await this.resolveRescheduledReturn())) throw { MESSAGE: RESCHEDULE_ETA_ERROR };
        var scheduleFailure = "The route schedule could not be recalculated. Check the departure and try again.";
        function needsLatestSchedule() {
          return state.reschedulingDraft || !retainRouteReturn(plan, state);
        }
        if (this.showPlannedDelays && this.plannedDelayError) {
          this.expandInvalidItineraryLegs();
          throw { MESSAGE: this.plannedDelayError };
        }
        if (this.hasDelayScheduleToSave) {
          if (plan.DEPARTURE_TIME && plan.DEPARTURE_TIMEZONE && !(await this.requestRouteReturnSuggestion())) {
            this.expandInvalidItineraryLegs();
            throw { MESSAGE: this.plannedDelayError || scheduleFailure };
          }
          if (this.plannedDelayRows.some(function (row) { return row.edited; }) && (!plan.DEPARTURE_TIME || !plan.DEPARTURE_TIMEZONE)) {
            throw { MESSAGE: scheduleFailure };
          }
        } else if (this.isFromRoutePlan() && String(plan.STATUS).toUpperCase() === "DRAFT" && needsLatestSchedule()) {
          // The departure input queues its preview on the next Vue tick.
          await this.$nextTick();
          while (state.pending && needsLatestSchedule()) {
            var requested = state.requestId;
            var calculated = await state.pending;
            if (!calculated && requested === state.requestId && needsLatestSchedule()) {
              throw { MESSAGE: scheduleFailure };
            }
          }
        }
        var payload = this.buildSavePayload();
        var notes = this.legNotes;
        var response = await window.Api.saveFloatPlan(payload);
        (payload.FLOATPLAN.LEG_NOTES || []).forEach(function (change) {
          notes[change.routeInstanceLegId].savedText = change.noteText;
        });
        return response;
      },

      formatStayLength: formatStayLength,

      expandInvalidItineraryLegs: function () {
        this.plannedDelayRows.forEach(function (stop) {
          if (stop.error) this.expandedItineraryLegs[stop.legOrder] = true;
        }, this);
      },

      editPlannedDeparture: function (row, field, value) {
        row[field] = value;
        row.edited = true;
        this.plannedDelayEdited = true;
        var leg = this.scheduleByLeg[row.legOrder];
        updatePlannedStay(row, leg && leg.arrivalUtc, this.fp.FLOATPLAN.DEPARTURE_TIMEZONE);
        this.suggestedReturnLabel = "";
        this.suggestedReturnUtcLabel = "";
        if (!row.error) return this.requestRouteReturnSuggestion();
      },

      syncPlannedStays: function (schedule, timezone) {
        for (var i = 0; i < this.plannedDelayRows.length; i++) {
          var stop = this.plannedDelayRows[i];
          var leg = schedule[stop.legOrder];
          var previousMinutes = stop.delayMinutes;
          updatePlannedStay(stop, leg && leg.arrivalUtc, timezone);
          var nextLeg = schedule[stop.nextLegOrder];
          var departure = utcInstant(nextLeg && nextLeg.departureUtc);
          stop.hasOvernightWait = !stop.error && !!departure &&
            Math.floor(departure.getTime() / 60000) > stop.departureMinuteUtc;
          if (stop.error) break;
          // Only the server can project the legs after this revised stay.
          if (stop.delayMinutes !== previousMinutes) return true;
        }
        return false;
      },

      requestRouteReturnSuggestion: function () {
        var state = this.routeReturnSuggestion;
        var plan = this.fp && this.fp.FLOATPLAN ? this.fp.FLOATPLAN : {};
        var self = this;
        var requestId = ++state.requestId;
        state.pending = null;
        state.isLoading = false;
        this.suggestedReturnLabel = "";
        this.suggestedReturnUtcLabel = "";
        this.scheduleError = "";
        if (this.isLoading || !this.isFromRoutePlan() || String(plan.STATUS).toUpperCase() === "ACTIVE") {
          this.scheduleByLeg = {};
          return;
        }
        if (!window.Api || typeof window.Api.suggestFloatPlanReturnTime !== "function") {
          return;
        }

        var planId = numeric(plan.FLOATPLANID || this.initialPlanId);
        var departureTime = toDateTimeLocal(plan.DEPARTURE_TIME);
        var departureTimezone = (plan.DEPARTURE_TIMEZONE || "").toString().trim();
        if (!(planId > 0) || !departureTime || !departureTimezone) {
          this.scheduleByLeg = {};
          return;
        }

        var keepReturn = retainRouteReturn(plan, state);
        if (keepReturn && !this.showRouteItinerary && !this.showPlannedDelays && !this.needsRescheduledReturn) {
          return;
        }

        state.isLoading = true;
        var payload = {
          floatPlanId: planId,
          DEPARTURE_TIME: departureTime,
          DEPARTURE_TIMEZONE: departureTimezone
        };
        if (!applyPreciseClock(payload, "DEPARTURE", this.preciseRouteClocks.DEPARTURE)) {
          payload.DEPARTURE_TIME_UTC = plannedDelayDepartureUtc(plan);
        }
        if (this.showPlannedDelays) {
          payload.PLANNED_LEG_DELAYS = this.plannedDelayPayload();
        }
        state.pending = window.Api.suggestFloatPlanReturnTime(payload)
          .then(function (data) {
            if (requestId !== state.requestId || plan !== self.fp.FLOATPLAN) {
              return false;
            }
            var suggestedReturnTime = toDateTimeLocal(data && data.SUGGESTED_RETURN_TIME);
            if (!suggestedReturnTime || data.SUCCESS === false) {
              return false;
            }
            var suggestedTimezone = (data.SUGGESTED_RETURN_TIMEZONE || departureTimezone || "").toString().trim();
            var schedule = {};
            toArray(data.SCHEDULED_LEGS).forEach(function (leg) {
              var arrivalUtc = leg.arrivalUtc || leg.ARRIVALUTC;
              var departureUtc = leg.departureUtc || leg.DEPARTUREUTC;
              schedule[leg.legOrder || leg.LEGORDER] = {
                departureUtc: departureUtc, arrivalUtc: arrivalUtc,
                departure: formatPlannedTime(departureUtc, suggestedTimezone),
                arrival: formatPlannedTime(arrivalUtc, suggestedTimezone)
              };
            });
            self.scheduleByLeg = schedule;
            if (self.showPlannedDelays) {
              if (self.syncPlannedStays(schedule, suggestedTimezone)) return self.requestRouteReturnSuggestion();
              if (self.plannedDelayError) return false;
            }
            var replaceDeadline = self.needsRescheduledReturn;
            var instant = utcInstant(data.SUGGESTED_RETURN_TIME_UTC);
            if (state.reschedulingDraft && (!instant || instant <= utcInstant(payload.DEPARTURE_TIME_UTC) || instant < new Date())) {
              return false;
            }
            self.suggestedReturnLabel = formatPlannedTime(data.SUGGESTED_RETURN_TIME_UTC, suggestedTimezone)
              || suggestedReturnTime.replace("T", " ") + " " + suggestedTimezone;
            self.suggestedReturnUtcLabel = formatItineraryUtc(instant);
            if (!replaceDeadline && (keepReturn || retainRouteReturn(plan, state))) {
              return true;
            }
            state.applying = true;
            try {
              if (suggestedTimezone && (isEmptyValue(plan.RETURN_TIMEZONE) || plan.RETURN_TIMEZONE === state.lastReturnTimezone)) {
                plan.RETURN_TIMEZONE = suggestedTimezone;
              }
              var local = data.SUGGESTED_RETURN_TIME;
              if (instant && plan.RETURN_TIMEZONE !== suggestedTimezone) {
                local = new Date(instant.getTime() + getTimeZoneOffset(plan.RETURN_TIMEZONE, instant, true)).toISOString().slice(0, 19);
              }
              plan.RETURN_TIME = toDateTimeLocal(local);
              state.lastReturnTime = plan.RETURN_TIME;
              state.lastReturnTimezone = suggestedTimezone;
              self.preciseRouteClocks.RETURN = {local: local, zone: plan.RETURN_TIMEZONE, utc: data.SUGGESTED_RETURN_TIME_UTC};
              state.manualReturnEdited = false;
              if (replaceDeadline) {
                state.updatedReturnNotice = "Declared return updated to " + formatPlannedTime(data.SUGGESTED_RETURN_TIME_UTC, plan.RETURN_TIMEZONE) + " for the revised departure.";
                self.clearFieldError("DEPARTURE_TIME");
                self.setStatus(state.updatedReturnNotice, true);
              }
            } finally {
              state.applying = false;
            }
            return true;
          })
          .catch(function () {
            if (requestId === state.requestId && self.showPlannedDelays) {
              self.scheduleError = "The route schedule is unavailable.";
            }
            return false;
          })
          .finally(function () {
            if (requestId === state.requestId) {
              state.isLoading = false;
              state.pending = null;
              if (self.needsRescheduledReturn) {
                self.setFieldError("DEPARTURE_TIME", RESCHEDULE_ETA_ERROR);
              } else if (state.reschedulingDraft && !self.suggestedReturnLabel && !self.plannedDelayError) {
                self.setStatus(RESCHEDULE_PREVIEW_ERROR, false);
              }
            }
          });
        return state.pending;
      },

      isStepComplete: function (stepNumber) {
        return Number.isInteger(stepNumber) && stepNumber > 0 && stepNumber <= this.completedThrough && stepNumber !== this.step;
      },

      canNavigateToStep: function (stepNumber) {
        return this.isStepComplete(stepNumber) && !this.navigationBusy;
      },

      goToCompletedStep: function (stepNumber, event) {
        if (!this.canNavigateToStep(stepNumber)) return;
        if (stepNumber < this.step) return this.prevStep(event, stepNumber);
        return this.nextStep(event, stepNumber);
      },

      moveToStep: function (targetStep) {
        if (window.matchMedia && window.matchMedia("(prefers-reduced-motion: no-preference)").matches) {
          this.stepMotion = targetStep > this.step ? 1 : -1;
        }
        this.step = targetStep;
      },

      nextStep: async function (event, targetStep = this.step + 1) {
        if (event && event.detail > 1) return;
        if (this.navigationBusy) return;
        if (this.step >= this.totalSteps) {
          return;
        }
        if (this.memberNameRequired && !(await this.ensureMemberName())) return;
        if (this.needsRescheduledReturn) {
          var previousStep = this.step;
          if (!(await this.resolveRescheduledReturn()) || this.step !== previousStep || this.navigationBusy) return;
        }
        if (!this.validateStep(this.step)) {
          return;
        }
        if (targetStep > this.step + 1 && !this.validateStepsThrough(targetStep - 1, this.step + 1)) return;
        var saveScheduleForPreview = targetStep === this.totalSteps &&
          (this.routeReturnSuggestion.reschedulingDraft || (this.step === this.totalSteps - 1 && this.hasDelayScheduleToSave));
        if (saveScheduleForPreview) {
          this.isSaving = true;
          try {
            this.applySaveResponse(await this.saveCurrentPlan());
          } catch (err) {
            this.handleError(err, "Unable to save the itinerary before preview.");
            return;
          } finally {
            this.isSaving = false;
          }
        }
        this.completedThrough = Math.max(this.completedThrough, targetStep - 1);
        this.moveToStep(targetStep);
        this.setStatus(this.routeReturnSuggestion.updatedReturnNotice, true);
        this.routeReturnSuggestion.updatedReturnNotice = "";
        if (saveScheduleForPreview || (this.returnSurface === "dashboard_modal" && targetStep === this.totalSteps &&
            !this.pdfPreviewBlob && !this.pdfPreviewLoading)) this.loadPdfPreview();
      },

      prevStep: function (event, targetStep = this.step - 1) {
        if (event && event.detail > 1) return;
        if (this.step > 1 && !this.stepMotion && !this.isSaving) {
          this.moveToStep(targetStep);
          this.clearStatus();
        }
      },

      setStatus: function (message, ok, savePhase) {
        this.clearStatus();
        if (!message || disposed) return;
        this.statusMessage = {
          ok: ok !== false,
          message: message,
          saveNotice: !!savePhase && returnSurface === "dashboard_modal"
        };
        if (savePhase === "saved" && this.statusMessage.saveNotice) {
          saveNoticeTimer = window.setTimeout(() => {
            if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
              this.clearStatus();
              return;
            }
            this.statusMessage.fading = true;
            saveNoticeTimer = window.setTimeout(() => this.clearStatus(), 500);
          }, 3000);
        }
      },

      clearStatus: function () {
        if (saveNoticeTimer !== null) {
          window.clearTimeout(saveNoticeTimer);
          saveNoticeTimer = null;
        }
        this.statusMessage = null;
      },

      applyMemberProfile: function (profile) {
        profile = profile || {};
        var firstName = String(profile.fName || profile.FNAME || "").trim();
        var lastName = String(profile.lName || profile.LNAME || "").trim();
        this.memberProfile = {
          fName: firstName,
          lName: lastName,
          displayName: (firstName + " " + lastName).trim(),
          hasName: !!(firstName || lastName)
        };
        this.memberFirstName = firstName;
        this.memberLastName = lastName;
        this.memberNameError = "";
      },

      focusMemberName: function () {
        var self = this;
        this.$nextTick(function () {
          if (self.$refs.memberFirstName) self.$refs.memberFirstName.focus();
        });
      },

      ensureMemberName: async function () {
        if (!this.memberNameRequired) return true;
        var firstName = String(this.memberFirstName || "").trim();
        var lastName = String(this.memberLastName || "").trim();
        if ((!firstName && !lastName) || firstName.length > 45 || lastName.length > 45) {
          this.step = 1;
          this.memberNameError = "Enter your first or last name, using no more than 45 characters in each field.";
          this.setStatus(this.memberNameError, false);
          this.focusMemberName();
          return false;
        }
        if (!window.Api || typeof window.Api.updateProfileName !== "function") {
          this.handleError("Name saving is unavailable. Please try again.", "Unable to save your name.");
          return false;
        }
        this.isSaving = true;
        try {
          var response = await window.Api.updateProfileName({ fName: firstName, lName: lastName });
          if (!response || response.SUCCESS !== true) throw response || { MESSAGE: "Unable to save your name." };
          this.applyMemberProfile(response.PROFILE || response.profile);
          if (this.memberNameRequired) throw { MESSAGE: "Your name could not be confirmed. Please try again." };
          return true;
        } catch (err) {
          this.step = 1;
          this.handleError(err, "Unable to save your name.");
          this.focusMemberName();
          return false;
        } finally {
          this.isSaving = false;
        }
      },

      handleError: function (err, fallback) {
        if (err && (err.ERROR === "PROFILE_NAME_REQUIRED" || err.CODE === "PROFILE_NAME_REQUIRED")) {
          this.memberProfile = { fName: "", lName: "", displayName: "", hasName: false };
          this.step = 1;
          this.basicReviewConfirmationOpen = false;
          this.memberNameError = err.MESSAGE || "Enter your name before saving or sending this float plan.";
          this.focusMemberName();
        }
        var message = fallback || "Unexpected error.";
        if (err) {
          if (typeof err === "string") {
            message = err;
          } else if (err.MESSAGE) {
            message = err.MESSAGE;
          } else if (err.message) {
            message = err.message;
          }
        }
        console.error("Float plan wizard error", err);
        this.setStatus(message, false);
      },

      handleRescueCenterSelection: function (event) {
        if (this.rescueCenterSyncing) {
          return;
        }
        this.rescueCenterSyncing = true;
        var selectedRaw = (
          event && event.target && event.target.value !== undefined
            ? event.target.value
            : this.selectedRescueCenterId
        );
        var selectedId = numeric(
          selectedRaw
        );
        this.selectedRescueCenterId = selectedId;
        this.fp.FLOATPLAN.RESCUE_CENTERID = selectedId;
        var match = null;
        for (var i = 0; i < this.rescueCenters.length; i++) {
          if (numeric(this.rescueCenters[i].recId) === selectedId) {
            match = this.rescueCenters[i];
            break;
          }
        }

        if (selectedId === NA_RESCUE_CENTER_ID) {
          this.fp.FLOATPLAN.RESCUE_AUTHORITY = NA_RESCUE_AUTHORITY_LABEL;
          this.fp.FLOATPLAN.RESCUE_AUTHORITY_PHONE = NA_RESCUE_AUTHORITY_PHONE;
        } else if (match) {
          this.fp.FLOATPLAN.RESCUE_AUTHORITY = match.rcName || "";
          this.fp.FLOATPLAN.RESCUE_AUTHORITY_PHONE = match.rcPhone || "";
        } else {
          this.fp.FLOATPLAN.RESCUE_AUTHORITY = "";
          this.fp.FLOATPLAN.RESCUE_AUTHORITY_PHONE = "";
        }

        this.rescueCenterSyncing = false;
        this.syncRescueCenterSelection();
        this.clearFieldError(RESCUE_AUTHORITY_SELECTION_FIELD);
      },

      formatRescueCenterLabel: function (center) {
        if (!center) {
          return "";
        }
        var name = (center.rcName || "").trim();
        if (!name) {
          name = center.rcDistrict || center.rcArea || "";
        }
        if (!name) {
          name = "Rescue Center #" + numeric(center.recId);
        }
        var location = (center.rcLocation || "").trim();
        return location ? name + " — " + location : name;
      },

      syncRescueCenterSelection: function () {
        if (this.rescueCenterSyncing) {
          return;
        }
        this.rescueCenterSyncing = true;
        var authority = (this.fp.FLOATPLAN.RESCUE_AUTHORITY || "").trim();
        var phone = (this.fp.FLOATPLAN.RESCUE_AUTHORITY_PHONE || "").trim();
        var storedCenterId = numeric(this.fp.FLOATPLAN.RESCUE_CENTERID);
        var matchId = 0;

        if (
          storedCenterId === NA_RESCUE_CENTER_ID ||
          (authority === NA_RESCUE_AUTHORITY_LABEL && phone === NA_RESCUE_AUTHORITY_PHONE)
        ) {
          matchId = NA_RESCUE_CENTER_ID;
        } else if (storedCenterId !== 0) {
          for (var j = 0; j < this.rescueCenters.length; j++) {
            if (numeric(this.rescueCenters[j].recId) === storedCenterId) {
              matchId = storedCenterId;
              break;
            }
          }
        }

        if (!matchId && authority && phone) {
          var normalizedName = authority.toLowerCase();
          var normalizedPhone = phone;
          for (var k = 0; k < this.rescueCenters.length; k++) {
            var center = this.rescueCenters[k];
            if (
              center &&
              center.rcName &&
              center.rcPhone &&
              String(center.rcName).toLowerCase().trim() === normalizedName &&
              String(center.rcPhone).trim() === normalizedPhone
            ) {
              matchId = numeric(center.recId);
              break;
            }
          }
        }

        this.selectedRescueCenterId = matchId;
        this.fp.FLOATPLAN.RESCUE_CENTERID = matchId;
        if (matchId > 0 || matchId === NA_RESCUE_CENTER_ID) {
          this.clearFieldError(RESCUE_AUTHORITY_SELECTION_FIELD);
        }
        this.rescueCenterSyncing = false;
      },

      getPlanId: function () {
        return numeric(this.fp.FLOATPLAN.FLOATPLANID || this.initialPlanId);
      },

      loadPdfPreview: function () {
        if (disposed) return;
        var self = this;
        var requestId = ++this.pdfPreviewRequestId;
        var planId = this.getPlanId();
        var previewRequestUrl = buildPdfPreviewUrl(planId);
        this.pdfPreviewError = "";

        if (!planId || !previewRequestUrl) {
          this.releasePdfPreviewObjectUrl();
          this.pdfPreviewUrl = "";
          this.pdfPreviewLoading = false;
          this.pdfPreviewError = "Save this float plan to generate a PDF preview.";
          return;
        }

        this.releasePdfPreviewObjectUrl();
        this.pdfPreviewUrl = "";
        this.pdfPreviewLoading = true;

        fetch(previewRequestUrl, {
          method: "GET",
          credentials: "include",
          headers: {
            Accept: "application/pdf"
          }
        })
          .then(function (response) {
            var contentType = String(response.headers.get("content-type") || "").toLowerCase();
            if (!response.ok || contentType.indexOf("application/pdf") === -1) {
              return response.text().then(function (bodyText) {
                var message = "Unable to generate PDF preview.";
                try {
                  var errorBody = JSON.parse(bodyText || "{}");
                  if (errorBody && errorBody.MESSAGE) {
                    message = errorBody.MESSAGE;
                  }
                } catch (parseError) {
                  // Preserve the generic message for non-JSON failures.
                }
                throw { MESSAGE: message, status: response.status || 500 };
              });
            }
            return response.blob();
          })
          .then(function (pdfBlob) {
            if (requestId !== self.pdfPreviewRequestId) return;
            if (self.returnSurface === "dashboard_modal") {
              self.pdfPreviewBlob = pdfBlob;
            } else {
              self.pdfPreviewObjectUrl = window.URL.createObjectURL(pdfBlob);
              self.pdfPreviewUrl = self.pdfPreviewObjectUrl;
            }
            self.pdfPreviewLoading = false;
          })
          .catch(function (err) {
            if (requestId !== self.pdfPreviewRequestId) return;
            self.pdfPreviewLoading = false;
            self.releasePdfPreviewObjectUrl();
            self.pdfPreviewUrl = "";
            self.pdfPreviewError = (err && err.MESSAGE) ? err.MESSAGE : "Unable to generate PDF preview.";
          });
      },

      releasePdfPreviewObjectUrl: function () {
        this.pdfPreviewBlob = null;
        if (this.pdfPreviewObjectUrl && window.URL && typeof window.URL.revokeObjectURL === "function") {
          window.URL.revokeObjectURL(this.pdfPreviewObjectUrl);
        }
        this.pdfPreviewObjectUrl = "";
      },

      isPassengerSelected: function (id) {
        var target = numeric(id);
        return this.fp.PASSENGERS.some(function (item) {
          return numeric(item.PASSENGERID) === target;
        });
      },

      togglePassenger: function (passenger) {
        var id = passenger ? numeric(passenger.PASSENGERID) : 0;
        if (!id) return;
        for (var i = 0; i < this.fp.PASSENGERS.length; i++) {
          if (numeric(this.fp.PASSENGERS[i].PASSENGERID) === id) {
            this.fp.PASSENGERS.splice(i, 1);
            return;
          }
        }
        this.fp.PASSENGERS.push({
          PASSENGERID: id,
          HAS_PFD: passenger.HAS_PFD !== undefined ? !!passenger.HAS_PFD : true,
          SORT_ORDER: this.fp.PASSENGERS.length + 1
        });
      },

      isContactSelected: function (id) {
        var target = numeric(id);
        if (target <= 0) return false;
        return this.fp.CONTACTS.some(function (item) {
          return numeric(item.CONTACTID) === target;
        });
      },

      toggleContact: function (contact) {
        var id = contact ? numeric(contact.CONTACTID) : 0;
        if (id <= 0) return;
        for (var i = 0; i < this.fp.CONTACTS.length; i++) {
          if (numeric(this.fp.CONTACTS[i].CONTACTID) === id) {
            this.fp.CONTACTS.splice(i, 1);
            this.clearFieldError("CONTACTS");
            return;
          }
        }
        this.fp.CONTACTS.push({
          CONTACTID: id,
          SORT_ORDER: this.fp.CONTACTS.length + 1
        });
        this.clearFieldError("CONTACTS");
      },

      isWaypointSelected: function (id) {
        var target = numeric(id);
        return this.fp.WAYPOINTS.some(function (item) {
          return numeric(item.WAYPOINTID) === target;
        });
      },

      toggleWaypoint: function (waypoint) {
        var id = waypoint ? numeric(waypoint.WAYPOINTID) : 0;
        if (!id) return;
        for (var i = 0; i < this.fp.WAYPOINTS.length; i++) {
          if (numeric(this.fp.WAYPOINTS[i].WAYPOINTID) === id) {
            this.fp.WAYPOINTS.splice(i, 1);
            return;
          }
        }
        this.fp.WAYPOINTS.push({
          WAYPOINTID: id,
          SORT_ORDER: this.fp.WAYPOINTS.length + 1,
          REASON_FOR_STOP: "",
          DEPART_MODE: "",
          ARRIVAL_TIME: "",
          DEPARTURE_TIME: ""
        });
      },

      loadBootstrap: function () {
        var self = this;
        if (!window.Api || typeof window.Api.getFloatPlanBootstrap !== "function") {
          this.isLoading = false;
          this.handleError("API helper not available.", "Unable to load float plan.");
          return;
        }

        this.isLoading = true;
        var planId = this.initialPlanId;
        if (!(planId > 0)) {
          this.isLoading = false;
          this.handleError("New float plans must be created from a route.", "Unable to load float plan.");
          return;
        }
        var request = window.Api.getFloatPlanBootstrap(planId);

        request
          .then(function (data) {
            self.vessels = toArray(data.VESSELS);
            self.operators = toArray(data.OPERATORS);
            self.passengers = toArray(data.PASSENGERS);
            self.contacts = toArray(data.CONTACTS);
            self.waypoints = toArray(data.WAYPOINTS);
            self.rescueCenters = toArray(data.RESCUE_CENTERS).map(function (center) {
              return normalizeRescueCenter(center);
            });
            self.routeDefaults = normalizeRouteDefaults(data.ROUTE_DEFAULTS || {});
            self.legNotes = loadLegNotes(self.routeDefaults.LEGS, data.LEG_NOTES);
            self.memberAccess = data.MEMBER_ACCESS || data.memberAccess || self.memberAccess || {};
            self.applyMemberProfile(data.MEMBER_PROFILE || data.memberProfile);
            self.premiumSendReceipt = data.PREMIUM_SEND_RECEIPT || data.premiumSendReceipt || { found: false };

            self.fp.FLOATPLAN = normalizeFloatPlan(data.FLOATPLAN, self.preciseRouteClocks);
            self.plannedDelayRows = buildPlannedDelayRows(self.routeDefaults.LEGS, self.fp.FLOATPLAN.PLANNED_LEG_DELAYS);
            self.plannedDelayEdited = false;
            self.fp.PASSENGERS = sortByOrder(
              toArray(data.PLAN_PASSENGERS)
                .map(normalizePassengerSelection)
                .filter(function (item) { return !!item; }),
              "SORT_ORDER"
            );

            self.fp.CONTACTS = sortByOrder(
              toArray(data.PLAN_CONTACTS)
                .map(normalizeContactSelection)
                .filter(function (item) { return !!item; }),
              "SORT_ORDER"
            );

            self.fp.WAYPOINTS = sortByOrder(
              toArray(data.PLAN_WAYPOINTS)
                .map(normalizeWaypointSelection)
                .filter(function (item) { return !!item; }),
              "SORT_ORDER"
            );

            self.homePort = normalizeHomePort(data.HOME_PORT || data.HOMEPORT || data.homePort || {});
            self.homePortTimezone = getTimezoneForState(self.homePort ? self.homePort.state : "");
            self.applyHomePortDefaults();
            self.applyRouteDefaults();
            self.syncRescueCenterSelection();

            self.initialPlanId = numeric(self.fp.FLOATPLAN.FLOATPLANID) || self.initialPlanId;
            self.isLoading = false;
            self.clearStatus();
            if (oneTripCheckoutReturn === "success") {
              self.setStatus("Checkout completed. Your Premium Send Credit is available; this Draft has not been sent.", true);
            } else if (oneTripCheckoutReturn === "cancel") {
              self.setStatus("Checkout was canceled. Your Draft is saved and has not been sent.", false);
            }
            self.requestRouteReturnSuggestion();
            if (self.memberNameRequired && !self.hasCommittedPremiumSend) self.step = 1;
            self.completedThrough = self.step - 1;
            if (self.step === self.totalSteps) {
              self.loadPdfPreview();
            }
          })
          .catch(function (err) {
            self.isLoading = false;
            self.handleError(err, "Unable to load float plan.");
          });
      },

      clearFieldErrors: function () {
        this.fieldErrors = {};
      },

      setFieldError: function (field, message) {
        if (!field) return;
        if (!this.fieldErrors) this.fieldErrors = {};
        this.fieldErrors[field] = message || "Invalid value.";
      },

      hasError: function (field) {
        return !!(this.fieldErrors && this.fieldErrors[field]);
      },

      getError: function (field) {
        return (this.fieldErrors && this.fieldErrors[field]) ? this.fieldErrors[field] : "";
      },

      focusFirstError: function () {
        var keys = this.fieldErrors ? Object.keys(this.fieldErrors) : [];
        if (!keys.length) return;

        // Focus by name attr first (preferred)
        var first = keys[0];
        var el = document.querySelector('[name="' + first + '"]');
        if (el && typeof el.focus === "function") {
          el.focus();
        }
      }
      ,
      applySaveResponse: function (response) {
        if (this.returnSurface === "dashboard_modal" && this.step !== this.totalSteps &&
            (this.pdfPreviewBlob || this.pdfPreviewLoading)) {
          // A save on an earlier step supersedes its previously generated preview.
          this.pdfPreviewRequestId += 1;
          this.releasePdfPreviewObjectUrl();
          this.pdfPreviewUrl = "";
          this.pdfPreviewLoading = false;
        }
        var savedWaypoints = sortByOrder(
          toArray(response.PLAN_WAYPOINTS)
            .map(normalizeWaypointSelection)
            .filter(function (item) { return !!item; }),
          "SORT_ORDER"
        );
        var savedContacts = sortByOrder(
          toArray(response.PLAN_CONTACTS)
            .map(normalizeContactSelection)
            .filter(function (item) { return !!item; }),
          "SORT_ORDER"
        );
        var priorPlanId = this.fp.FLOATPLAN.FLOATPLANID;
        var priorStops = this.plannedDelayRows;
        if (this.routeReturnSuggestion.reschedulingDraft) {
          this.routeReturnSuggestion.reschedulingDraft = false;
          this.routeReturnSuggestion.lastReturnTime = "";
        }
        this.fp.FLOATPLAN = normalizeFloatPlan(response.FLOATPLAN || response, this.preciseRouteClocks);
        var samePlan = priorPlanId > 0 && priorPlanId === this.fp.FLOATPLAN.FLOATPLANID;
        this.plannedDelayRows = buildPlannedDelayRows(this.routeDefaults.LEGS, this.fp.FLOATPLAN.PLANNED_LEG_DELAYS)
          .map(function (stop, index) {
            var prior = samePlan && priorStops[index];
            // Reviewing saves the draft. Back must retain explicit departures in this editing session.
            if (prior && prior.legOrder === stop.legOrder && prior.startName === stop.startName &&
                prior.endName === stop.endName && prior.delayMinutes === stop.delayMinutes) return prior;
            return stop;
          });
        this.plannedDelayEdited = false;
        this.syncRescueCenterSelection();
        this.fp.PASSENGERS = sortByOrder(
          toArray(response.PLAN_PASSENGERS)
            .map(normalizePassengerSelection)
            .filter(function (item) { return !!item; }),
          "SORT_ORDER"
        );
        this.fp.CONTACTS = savedContacts;
        this.fp.WAYPOINTS = savedWaypoints;
        if (
          !this.fp.WAYPOINTS.length
          && this.isFromRoutePlan()
          && this.routeDefaults
          && Array.isArray(this.routeDefaults.WAYPOINT_SELECTIONS)
          && this.routeDefaults.WAYPOINT_SELECTIONS.length
        ) {
          this.fp.WAYPOINTS = sortByOrder(
            this.routeDefaults.WAYPOINT_SELECTIONS
              .map(normalizeWaypointSelection)
              .filter(function (item) { return !!item; }),
            "SORT_ORDER"
          );
        }
        this.initialPlanId = numeric(this.fp.FLOATPLAN.FLOATPLANID) || this.initialPlanId;
      },

      submitPlan: async function () {
        if (this.isSaving || this.checkoutBusy || this.basicReviewLoading || this.basicReviewSending) return;
        var self = this;
        if (!window.Api || typeof window.Api.saveFloatPlan !== "function") {
          this.handleError("API helper not available.", "Unable to save float plan.");
          return;
        }

        if (this.memberNameRequired && !(await this.ensureMemberName())) return;
        if (this.needsRescheduledReturn && (!(await this.resolveRescheduledReturn()) || this.isSaving)) return;
        if (!this.validateStepsThrough(this.step)) {
          return;
        }
        this.isSaving = true;
        this.setStatus("Saving your float plan…", true, "saving");

        return this.saveCurrentPlan()
        .then(function (response) {
          self.applySaveResponse(response);
          var notice = self.routeReturnSuggestion.updatedReturnNotice;
          self.routeReturnSuggestion.updatedReturnNotice = "";
          self.setStatus(notice ? self.savedStatusText + " " + notice : self.savedStatusText, true, "saved");
          self.isSaving = false;
          if (self.step === self.totalSteps) {
            self.loadPdfPreview();
          }
          if (typeof onSaved === "function") {
            onSaved(response, self);
          }
        })
        .catch(function (err) {
          self.isSaving = false;
          self.handleError(err, "Unable to save float plan.");
        });
      },

      openBasicReviewSend: async function () {
        var self = this;
        if (this.isSaving || this.checkoutBusy || this.basicReviewLoading || this.basicReviewSending) {
          return;
        }
        if (!window.Api || typeof window.Api.saveFloatPlan !== "function" || typeof window.Api.getBasicReviewSendConfirmation !== "function") {
          this.handleError("API helper not available.", "Unable to prepare Basic Send.");
          return;
        }
        if (this.memberNameRequired && !(await this.ensureMemberName())) return;
        if (!this.validateStepsThrough(this.totalSteps)) {
          return;
        }

        this.isSaving = true;
        this.basicReviewLoading = true;
        this.basicReviewConfirmationOpen = false;
        this.basicReviewContacts = [];
        this.basicReviewSelectedContactId = 0;
        this.basicReviewIdempotencyKey = "";
        this.setStatus("Saving your latest float-plan changes…", true);

        return this.saveCurrentPlan()
          .then(function (response) {
            self.applySaveResponse(response);
            return window.Api.getBasicReviewSendConfirmation(self.getPlanId());
          })
          .then(function (response) {
            self.basicReviewContacts = toArray(response.CONTACTS || response.contacts)
              .map(normalizeBasicReviewContact)
              .filter(function (contact) { return contact.CONTACTID > 0; });
            self.basicReviewSelectedContactId = numeric(
              response.SELECTED_CONTACT_ID || response.selectedContactId
            );
            self.basicReviewConfirmationOpen = true;
            self.isSaving = false;
            self.basicReviewLoading = false;
            self.setStatus("Your latest float-plan changes are saved. Confirm the Basic Send recipient.", true);
            self.$nextTick(function () {
              if (self.$refs.basicReviewPanel && typeof self.$refs.basicReviewPanel.focus === "function") {
                self.$refs.basicReviewPanel.focus();
              }
            });
          })
          .catch(function (err) {
            self.isSaving = false;
            self.basicReviewLoading = false;
            self.basicReviewConfirmationOpen = false;
            self.handleError(err, "Unable to save and prepare Basic Send.");
          });
      },

      closeBasicReviewSend: function () {
        var self = this;
        if (this.basicReviewSending) {
          return;
        }
        this.basicReviewConfirmationOpen = false;
        this.basicReviewContacts = [];
        this.basicReviewSelectedContactId = 0;
        this.basicReviewIdempotencyKey = "";
        this.$nextTick(function () {
          if (self.$refs.basicReviewOpenButton && typeof self.$refs.basicReviewOpenButton.focus === "function") {
            self.$refs.basicReviewOpenButton.focus();
          }
        });
      },

      upgradeFromBasicReviewSend: function () {
        if (this.basicReviewSending) {
          return;
        }
        this.basicReviewConfirmationOpen = false;
        this.basicReviewContacts = [];
        this.basicReviewSelectedContactId = 0;
        this.basicReviewIdempotencyKey = "";
        this.submitPlanAndSend();
      },

      continueBasicReviewSend: function () {
        var self = this;
        var selectedContact = this.basicReviewSelectedContact;
        if (this.basicReviewSending || !selectedContact || !selectedContact.VALID_EMAIL) {
          this.setStatus("Choose one saved contact with a valid email address.", false);
          return;
        }
        if (!window.Api || typeof window.Api.sendBasicReviewFloatPlan !== "function") {
          this.handleError("API helper not available.", "Unable to send the Basic float plan.");
          return;
        }

        if (!this.basicReviewIdempotencyKey) {
          this.basicReviewIdempotencyKey = createBasicSendIdempotencyKey();
        }
        this.basicReviewSending = true;
        this.setStatus("Sending the Basic float-plan PDF…", true);
        window.Api.sendBasicReviewFloatPlan(
          this.getPlanId(),
          selectedContact.CONTACTID,
          this.basicReviewIdempotencyKey
        )
          .then(function (response) {
            self.basicReviewSending = false;
            self.basicReviewConfirmationOpen = false;
            self.basicReviewContacts = [];
            self.basicReviewSelectedContactId = 0;
            self.basicReviewIdempotencyKey = "";
            self.setStatus(
              response && response.MESSAGE
                ? response.MESSAGE
                : "Basic float plan emailed to " + selectedContact.EMAIL + ".",
              true
            );
            self.$nextTick(function () {
              if (self.$refs.basicReviewOpenButton && typeof self.$refs.basicReviewOpenButton.focus === "function") {
                self.$refs.basicReviewOpenButton.focus();
              }
            });
          })
          .catch(function (err) {
            self.basicReviewSending = false;
            self.handleError(err, "Unable to send the Basic float plan.");
          });
      },

      startPremiumCheckout: function (priceSelector) {
        var self = this;
        var selector = String(priceSelector || "").trim().toLowerCase();
        if (this.checkoutBusy) {
          return;
        }
        if (["one_trip", "monthly", "yearly"].indexOf(selector) === -1) {
          this.setStatus("Choose Buy One Trip, Monthly Membership, or Annual Membership.", false);
          return;
        }
        if (selector === "one_trip" && !this.oneTripCheckoutAvailable) {
          this.setStatus("Buy One Trip is not configured right now. Your Draft remains saved; Monthly and Annual remain available.", false);
          return;
        }
        if (!window.Api || typeof window.Api.createPremiumCheckoutSession !== "function") {
          this.setStatus("Premium checkout is not available right now.", false);
          return;
        }

        if (window.FPWAnalytics && typeof window.FPWAnalytics.track === "function") {
          window.FPWAnalytics.track(
            selector === "one_trip" ? "buy_one_trip_clicked" : (selector === "monthly" ? "monthly_selected" : "annual_selected"),
            { source: "premium_send_review" }
          );
        }
        this.checkoutBusy = true;
        this.setStatus("Opening secure Stripe Checkout...", true);
        window.Api.createPremiumCheckoutSession(
          selector,
          selector === "one_trip" ? this.getPlanId() : 0,
          selector === "one_trip" ? this.returnSurface : ""
        )
          .then(function (response) {
            var checkoutUrl = response && (response.checkoutUrl || response.CHECKOUT_URL)
              ? String(response.checkoutUrl || response.CHECKOUT_URL)
              : "";
            if (!checkoutUrl) {
              throw response || { MESSAGE: "Premium checkout is not available right now." };
            }
            if (window.FPWAnalytics && typeof window.FPWAnalytics.track === "function") {
              window.FPWAnalytics.track("begin_checkout", {
                checkout_type: selector,
                source: "premium_send_review"
              });
            }
            window.location.href = checkoutUrl;
          })
          .catch(function (err) {
            self.checkoutBusy = false;
            self.handleError(err, "Premium checkout is not available right now.");
          });
      },

      submitPlanAndSend: async function () {
        if (this.isSaving || this.checkoutBusy || this.basicReviewLoading || this.basicReviewSending) return;
        var self = this;
        var wasCommitted = this.hasCommittedPremiumSend;
        var sendPromise = null;

        if (!window.Api || typeof window.Api.sendFloatPlan !== "function") {
          this.handleError("API helper not available.", "Unable to send float plan.");
          return;
        }
        if (!this.canSendPremiumFloatPlan) {
          this.setStatus("Premium Save & Send requires one Premium Send Credit or an active monthly or annual membership.", false);
          return;
        }

        if (wasCommitted) {
          this.isSaving = true;
          this.setStatus("Loading the original committed Premium send result...", true);
          sendPromise = Promise.resolve();
        } else {
          if (!window.Api || typeof window.Api.saveFloatPlan !== "function") {
            this.handleError("API helper not available.", "Unable to save float plan.");
            return;
          }
          if (this.memberNameRequired && !(await this.ensureMemberName())) return;
          if (!this.validateStepsThrough(this.totalSteps)) {
            return;
          }
          if (!this.fp || !Array.isArray(this.fp.CONTACTS) || this.fp.CONTACTS.length === 0) {
            this.setStatus("Select at least one contact to send this float plan.", false);
            return;
          }
          this.isSaving = true;
          this.setStatus("Saving and sending your float plan...", true);
          sendPromise = this.saveCurrentPlan().then(function (response) {
            self.applySaveResponse(response);
          });
        }

        sendPromise
          .then(function () {
            return window.Api.sendFloatPlan(self.getPlanId());
          })
          .then(function (response) {
            self.premiumSendReceipt = {
              found: true,
              originalResponse: response || {}
            };
            if (!wasCommitted && self.fp && self.fp.FLOATPLAN) {
              self.fp.FLOATPLAN.STATUS = "ACTIVE";
            }
            self.setStatus(response && response.MESSAGE ? response.MESSAGE : "Float plan sent to selected contacts.", true);
            self.isSaving = false;
            if (!wasCommitted && window.FPWAnalytics && typeof window.FPWAnalytics.track === "function") {
              window.FPWAnalytics.track("active_cruise_started", {
                plan_type: "premium_route",
                source: "float_plan_wizard"
              });
            }
            if (self.step === self.totalSteps) {
              self.loadPdfPreview();
            }
            if (typeof onSaved === "function") {
              onSaved(response, self);
            }
          })
          .catch(function (err) {
            self.isSaving = false;
            self.handleError(err, "Unable to save and send float plan.");
          });
      },

      confirmDelete: function () {
        var planId = this.getPlanId();
        if (planId <= 0) {
          return;
        }
        if (this.isFromRoutePlan()) {
          if (window.FPW && window.FPW.DashboardUtils && window.FPW.DashboardUtils.showAlertModal) {
            window.FPW.DashboardUtils.showAlertModal("Delete the parent route to remove a route-linked float plan.");
          } else {
            window.alert("Delete the parent route to remove a route-linked float plan.");
          }
          return;
        }
        var statusVal = "";
        if (this.fp && this.fp.FLOATPLAN && this.fp.FLOATPLAN.STATUS !== undefined) {
          statusVal = String(this.fp.FLOATPLAN.STATUS || "").trim().toUpperCase();
        }
        if (this.step === this.totalSteps && statusVal.length && statusVal !== "DRAFT" && statusVal !== "CLOSED") {
          if (window.FPW && window.FPW.DashboardUtils && window.FPW.DashboardUtils.showAlertModal) {
            window.FPW.DashboardUtils.showAlertModal("Only draft or closed float plans can be deleted.");
          } else {
            window.alert("Only draft or closed float plans can be deleted.");
          }
          return;
        }
        var confirmMessage = "Delete this float plan? This cannot be undone.";
        if (window.FPW && window.FPW.DashboardUtils && window.FPW.DashboardUtils.showConfirmModal) {
          window.FPW.DashboardUtils.showConfirmModal(confirmMessage)
            .then(function (confirmed) {
              if (!confirmed) return;
              this.deletePlan(planId);
            }.bind(this));
          return;
        }
        if (!window.confirm(confirmMessage)) {
          return;
        }
        this.deletePlan(planId);
      },

      deletePlan: function (planId) {
        var self = this;
        if (!window.Api || typeof window.Api.deleteFloatPlan !== "function") {
          this.handleError("API helper not available.", "Unable to delete float plan.");
          return;
        }
        this.isSaving = true;
        this.setStatus("Deleting float plan…", true);

          window.Api.deleteFloatPlan(planId)
          .then(function () {
            self.isSaving = false;
            self.setStatus("Float plan deleted.", true);
            if (typeof onDeleted === "function") {
              onDeleted(planId, self);
            } else {
              window.setTimeout(function () {
                window.location.href = BASE_PATH + "/app/dashboard.cfm";
              }, 600);
            }
          })
          .catch(function (err) {
            self.isSaving = false;
            if (window.FPW && window.FPW.DashboardUtils && window.FPW.DashboardUtils.showAlertModal) {
              window.FPW.DashboardUtils.showAlertModal((err && err.MESSAGE) ? err.MESSAGE : "Unable to delete float plan.");
            } else {
              window.alert((err && err.MESSAGE) ? err.MESSAGE : "Unable to delete float plan.");
            }
          });
      }
    },

    beforeUnmount: function () {
      disposed = true;
      this.clearStatus();
      this.routeReturnSuggestion.requestId += 1;
      this.pdfPreviewRequestId += 1;
      this.releasePdfPreviewObjectUrl();
    },

    watch: {
      plannedDelayError: function (next, previous) {
        if (previous && this.statusMessage && this.statusMessage.message === previous) {
          this.setStatus(next, false);
        }
      },
      isSaving: function (value) {
        setCloseDisabled(!!value);
      }
    }
  });
    if (returnSurface === "dashboard_modal") {
      app.component("review-pdf-viewer", Vue.defineAsyncComponent({
        loader: function () { return import("./reviewPdfViewer.js?v=20261208-review-r1"); },
        loadingComponent: { template: '<p class="review-notice" role="status">Loading PDF preview…</p>' },
        errorComponent: { template: '<p class="alert alert-warning" role="alert">Unable to load the PDF viewer.</p>' }
      }));
    }
    return app;
  }

  function setCloseDisabled(disabled) {
    var modal = document.getElementById("floatPlanWizardModal");
    if (!modal) {
      return;
    }
    var closeButton = modal.querySelector(".btn-close");
    if (!closeButton) {
      return;
    }
    closeButton.disabled = disabled;
    closeButton.setAttribute("aria-disabled", disabled ? "true" : "false");
  }

  // Both wizard mounts use these named form controls. Model hydration and route
  // suggestions do not dispatch native field events and cannot authorize a revision.
  function recordArrivalFieldEdit(event) {
    if (!wizardAppInstance || !event.target ||
        (event.target.name !== "RETURN_TIME" && event.target.name !== "RETURN_TIMEZONE")) return;
    var plan = wizardAppInstance.fp.FLOATPLAN;
    if (String(plan.STATUS).toUpperCase() === "ACTIVE") plan.REVISE_ARRIVAL_DEADLINE = true;
  }

  function initWizard(options) {
    if (!Vue) {
      console.error("Vue is required for the float plan wizard.");
      return null;
    }

    options = options || {};
    var mountEl = options.mountEl || document.getElementById("wizardApp");
    if (!mountEl) {
      return null;
    }
    if (options.contactStep == null && mountEl.dataset && mountEl.dataset.contactStep) {
      options.contactStep = mountEl.dataset.contactStep;
    }
    if (options.totalSteps == null && mountEl.dataset && mountEl.dataset.totalSteps) {
      options.totalSteps = mountEl.dataset.totalSteps;
    }

    destroyWizard();
    wizardMountEl = mountEl;
    if (!wizardTemplateHtml) {
      wizardTemplateHtml = mountEl.innerHTML;
    }
    wizardApp = createWizardApp(options);
    wizardAppInstance = wizardApp.mount(mountEl);
    mountEl.addEventListener("input", recordArrivalFieldEdit);
    mountEl.addEventListener("change", recordArrivalFieldEdit);
    if (wizardAppInstance && options.startStep != null) {
      var startStep = numeric(options.startStep);
      if (startStep > 0) {
        var maxSteps = numeric(wizardAppInstance.totalSteps) || 6;
        if (startStep > maxSteps) {
          startStep = maxSteps;
        }
        wizardAppInstance.step = startStep;
      }
    }
    return wizardAppInstance;
  }

  function destroyWizard() {
    if (wizardMountEl) {
      wizardMountEl.removeEventListener("input", recordArrivalFieldEdit);
      wizardMountEl.removeEventListener("change", recordArrivalFieldEdit);
    }
    if (wizardApp) {
      wizardApp.unmount();
    }
    if (wizardMountEl && wizardTemplateHtml) {
      wizardMountEl.innerHTML = wizardTemplateHtml;
    }
    setCloseDisabled(false);
    wizardApp = null;
    wizardAppInstance = null;
    wizardMountEl = null;
  }

  window.FloatPlanWizard = window.FloatPlanWizard || {};
  Object.assign(window.FloatPlanWizard, {
    init: initWizard,
    destroy: destroyWizard
  });

  var autoMountEl = document.getElementById("wizardApp");
  if (autoMountEl && autoMountEl.getAttribute("data-init") !== "manual") {
    initWizard({ mountEl: autoMountEl });
  }
})(window, document, window.Vue);
