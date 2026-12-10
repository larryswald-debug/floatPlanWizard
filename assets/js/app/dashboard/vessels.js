(function (window, document) {
  "use strict";

  window.FPW = window.FPW || {};
  window.FPW.DashboardModules = window.FPW.DashboardModules || {};

  var utils = window.FPW.DashboardUtils || {};
  var state = window.FPW.DashboardState || {};
  var vesselState = state.vesselState || { all: [] };

  var vesselModalEl = null;
  var vesselModal = null;
  var vesselFormEl = null;
  var vesselModalTitleEl = null;
  var vesselIdInput = null;
  var vesselNameInput = null;
  var vesselRegistrationInput = null;
  var vesselTypeInput = null;
  var vesselLengthInput = null;
  var vesselMaxSpeedInput = null;
  var vesselMostEfficientSpeedInput = null;
  var vesselGallonsPerHourInput = null;
  var vesselGphAtMaxSpeedInput = null;
  var vesselFuelCapacityInput = null;
  var vesselIsDefaultInput = null;
  var vesselMakeInput = null;
  var vesselModelInput = null;
  var vesselColorInput = null;
  var vesselHomePortInput = null;
  var vesselImageInput = null;
  var vesselImagePreviewImg = null;
  var vesselImagePreviewEmpty = null;
  var removeVesselImageBtn = null;
  var vesselImageError = null;
  var vesselSaveBtn = null;
  var vesselSaveNotice = null;
  var vesselSaveNoticeTimer = null;
  var vesselWizardSession = 0;
  var vesselNameError = null;
  var vesselTypeError = null;
  var vesselLengthError = null;
  var vesselColorError = null;
  var vesselOptionalInputs = {};
  var vesselNavigationInputs = [];
  var vesselVisualDistressInputs = [];
  var vesselAudibleDistressInputs = [];
  var vesselAdditionalGearInputs = [];
  var vesselNavigationOtherInput = null;
  var vesselOtherNavigationGroup = null;
  var vesselCurrentImage = null;
  var vesselImageRemoveRequested = false;
  var vesselImagePreviewObjectUrl = "";
  var vesselSteps = [];
  var vesselStep = 0;
  var vesselCompletedThrough = 0;

  function initVesselWizard() {
    var progress = document.getElementById("vesselWizardProgress");
    var template = document.getElementById("vesselWizardStepMarker");
    vesselSteps = Array.from(vesselFormEl.querySelectorAll(":scope > fieldset")).map(function (panel, index) {
      var title = panel.querySelector("legend");
      var item = template.content.firstElementChild.cloneNode(true);
      var button = item.querySelector("button");
      var label = title.textContent.trim();
      panel.id = "vesselWizardStep" + (index + 1);
      title.classList.add("wiz-title");
      button.setAttribute("aria-controls", panel.id);
      button.querySelector(".wiz-step-number > span").textContent = index + 1;
      button.querySelector(".wiz-step-label > span").textContent = label;
      button.querySelector(".wiz-step-label").dataset.label = label;
      button.addEventListener("click", function () { navigateVesselStep(index); });
      progress.appendChild(item);
      return { panel: panel, title: title, label: label, button: button };
    });
    progress.style.setProperty("--wiz-steps", vesselSteps.length);
    vesselFormEl.querySelectorAll(".form-control, .form-select").forEach(function (input) { input.classList.add("wiz-control"); });
    vesselFormEl.querySelectorAll(".form-label").forEach(function (label) { label.classList.add("wiz-label"); });
    document.getElementById("vesselWizardBack").addEventListener("click", function () { navigateVesselStep(vesselStep - 1); });
    document.getElementById("vesselWizardNext").addEventListener("click", function () { navigateVesselStep(vesselStep + 1); });
  }

  function showVesselStep(index, animate, focusHeading) {
    var previous = vesselSteps[vesselStep].panel;
    var current = vesselSteps[index];
    vesselStep = index;
    vesselSteps.forEach(function (step, i) {
      var active = i === index;
      var completed = !active && i < vesselCompletedThrough;
      step.panel.hidden = !active;
      step.panel.inert = false;
      step.panel.classList.remove("wiz-fade-leave-active", "wiz-fade-enter-active");
      step.button.classList.toggle("is-current", active);
      step.button.classList.toggle("is-complete", completed);
      step.button.disabled = !completed;
      step.button.setAttribute("aria-disabled", String(!completed));
      step.button.setAttribute("aria-current", active ? "step" : "false");
      step.button.setAttribute("aria-label", "Step " + (i + 1) + ": " + step.label + (completed ? ", completed" : ""));
    });
    document.getElementById("vesselWizardBack").disabled = index === 0;
    document.getElementById("vesselWizardNext").hidden = index === vesselSteps.length - 1;
    document.getElementById("vesselWizardCount").textContent = "Step " + (index + 1) + " of " + vesselSteps.length;
    vesselFormEl.parentElement.scrollTop = 0;
    if (focusHeading) current.title.focus({ preventScroll: true });

    if (animate && previous !== current.panel && !window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      previous.hidden = false;
      previous.inert = true;
      previous.classList.add("wiz-fade-leave-active");
      current.panel.classList.add("wiz-fade-enter-active");
      Promise.allSettled(current.panel.getAnimations().map(function (effect) { return effect.finished; })).then(function () {
        if (!current.panel.classList.contains("wiz-fade-enter-active")) return;
        previous.hidden = true;
        previous.inert = false;
        previous.classList.remove("wiz-fade-leave-active");
        current.panel.classList.remove("wiz-fade-enter-active");
      });
    }
  }

  function navigateVesselStep(target) {
    if (target < 0 || target >= vesselSteps.length || target === vesselStep || vesselSaveBtn.disabled ||
        vesselFormEl.querySelector(".wiz-fade-enter-active")) return;
    for (var i = vesselStep; i < target; i++) {
      if (!validateVesselFields(vesselSteps[i].panel)) return;
    }
    vesselCompletedThrough = Math.max(vesselCompletedThrough, target);
    showVesselStep(target, true, true);
  }

  function setVesselWizardMode(adding) {
    vesselModalEl.classList.toggle("fpw-wiz-reference", adding);
    vesselModalEl.querySelector(".modal-content").classList.toggle("dashboard-card", !adding);
    if (adding && !vesselSteps.length) initVesselWizard();
    vesselSteps.forEach(function (step) {
      step.panel.hidden = false;
      step.panel.inert = false;
      step.panel.classList.remove("wiz-fade-leave-active", "wiz-fade-enter-active");
      if (adding) step.title.tabIndex = -1;
      else step.title.removeAttribute("tabindex");
    });
    vesselSaveBtn.hidden = false;
    vesselStep = 0;
    vesselCompletedThrough = 0;
    if (adding) showVesselStep(0, false, false);
  }

  function setVesselsSummary(text) {
    var el = document.getElementById("vesselsSummary");
    if (!el) return;
    el.textContent = text;
  }

  function setVesselsMessage(text, isError) {
    var messageEl = document.getElementById("vesselsMessage");
    if (!messageEl) return;

    if (!text) {
      messageEl.textContent = "";
      messageEl.classList.add("d-none");
      messageEl.classList.remove("text-danger");
      return;
    }

    messageEl.textContent = text;
    messageEl.classList.remove("d-none");
    messageEl.classList.toggle("text-danger", !!isError);
  }

  function updateVesselsSummary(vessels) {
    if (!vessels || !vessels.length) {
      setVesselsSummary("No vessels yet");
      return;
    }

    setVesselsSummary(vessels.length + " total");
  }

  function renderVesselsList(vessels) {
    var listEl = document.getElementById("vesselsList");
    if (!listEl) return;

    if (!vessels || !vessels.length) {
      listEl.innerHTML = "";
      setVesselsMessage("You don’t have any vessels yet.", false);
      return;
    }

    setVesselsMessage("", false);

    var rows = vessels.map(function (vessel) {
      var vesselId = utils.pick(vessel, ["VESSELID", "ID"], "");
      var name = utils.pick(vessel, ["VESSELNAME", "NAME"], "");
      var reg = utils.pick(vessel, ["REGISTRATION", "REGNO"], "");
      var vesselType = utils.pick(vessel, ["TYPE", "VESSELTYPE"], "");
      var length = utils.pick(vessel, ["LENGTH"], "");
      var maxSpeed = utils.pick(vessel, ["MAX_SPEED"], "");
      var mostEfficientSpeed = utils.pick(vessel, ["MOST_EFFICIENT_SPEED"], "");
      var gallonsPerHour = utils.pick(vessel, ["GALLONS_PER_HOUR"], "");
      var gphAtMaxSpeed = utils.pick(vessel, ["GPH_AT_MAX_SPEED"], "");
      var color = utils.pick(vessel, ["COLOR"], "");
      var image = utils.pick(vessel, ["IMAGE"], {}) || {};
      var imageUrl = utils.pick(vessel, ["THUMBNAIL_URL", "IMAGE_URL"], "");
      if (!imageUrl) {
        imageUrl = utils.pick(image, ["thumbnailUrl", "THUMBNAILURL", "THUMBNAIL_URL", "sourceUrl", "SOURCEURL", "SOURCE_URL"], "");
      }
      var nameText = name || "Unnamed vessel";
      var metaParts = [];
      if (reg) metaParts.push("Registration: " + reg);
      if (vesselType) metaParts.push(vesselType);
      if (length) metaParts.push("Length: " + length);
      if (maxSpeed) metaParts.push("Max: " + maxSpeed + " kph");
      if (mostEfficientSpeed) metaParts.push("Efficient: " + mostEfficientSpeed + " kph");
      if (gallonsPerHour) metaParts.push("Efficient burn: " + gallonsPerHour + " gph");
      if (gphAtMaxSpeed) metaParts.push("Max burn: " + gphAtMaxSpeed + " gph");
      if (color) metaParts.push("Color: " + color);
      if (!metaParts.length) metaParts.push("Registration: N/A");
      var metaLineOne = metaParts.slice(0, 4).join(" • ");
      var metaLineTwo = metaParts.slice(4, 7).join(" • ");
      var metaLineThree = metaParts.slice(7).join(" • ");
      var thumbnailHtml = imageUrl
        ? '<div class="fpw-manage-thumb fpw-vessel-thumb has-image" aria-hidden="true"><img src="' + utils.escapeHtml(imageUrl) + '" alt="" loading="lazy" decoding="async"></div>'
        : '<div class="fpw-manage-thumb fpw-vessel-thumb" aria-hidden="true"></div>';

      return (
        '<div class="list-item fpw-manage-item fpw-vessel-item">' +
          thumbnailHtml +
          '<div class="list-main fpw-manage-item-copy">' +
            '<div class="list-title">' + utils.escapeHtml(nameText) + "</div>" +
            (metaLineOne ? '<small class="list-meta-line">' + utils.escapeHtml(metaLineOne) + "</small>" : "") +
            (metaLineTwo ? '<small class="list-meta-line">' + utils.escapeHtml(metaLineTwo) + "</small>" : "") +
            (metaLineThree ? '<small class="list-meta-line">' + utils.escapeHtml(metaLineThree) + "</small>" : "") +
          "</div>" +
          '<div class="list-actions">' +
            '<button class="btn-secondary" type="button" id="vessel-edit-' + utils.escapeHtml(vesselId) + '" data-action="edit" data-vessel-id="' + utils.escapeHtml(vesselId) + '">Edit</button>' +
            '<button class="btn-danger" type="button" id="vessel-delete-' + utils.escapeHtml(vesselId) + '" data-action="delete" data-vessel-id="' + utils.escapeHtml(vesselId) + '">Delete</button>' +
          "</div>" +
        "</div>"
      );
    }).join("");

    listEl.innerHTML = rows;
  }

  function loadVessels(limit) {
    limit = limit || 100;
    setVesselsSummary("Loading…");
    setVesselsMessage("Loading vessels…", false);

    var listEl = document.getElementById("vesselsList");
    if (listEl) {
      listEl.innerHTML = "";
    }

    if (!window.Api || typeof window.Api.getVessels !== "function") {
      setVesselsMessage("Vessels API is unavailable.", true);
      setVesselsSummary("Unavailable");
      return;
    }

    Api.getVessels({ limit: limit })
      .then(function (data) {
        if (!utils.ensureAuthResponse(data)) {
          return;
        }

        if (data.SUCCESS !== true) {
          throw data;
        }

        var vessels = data.VESSELS || data.vessels || [];
        vessels = vessels.slice().sort(function (a, b) {
          var aDefaultRaw = utils.pick(a, ["ISDEFAULTVESSEL", "isDefaultVessel"], 0);
          var bDefaultRaw = utils.pick(b, ["ISDEFAULTVESSEL", "isDefaultVessel"], 0);
          var aIsDefault = String(aDefaultRaw) === "1" || String(aDefaultRaw).toLowerCase() === "true";
          var bIsDefault = String(bDefaultRaw) === "1" || String(bDefaultRaw).toLowerCase() === "true";
          if (aIsDefault !== bIsDefault) {
            return aIsDefault ? -1 : 1;
          }
          var aId = parseInt(utils.pick(a, ["VESSELID", "ID"], 0), 10) || 0;
          var bId = parseInt(utils.pick(b, ["VESSELID", "ID"], 0), 10) || 0;
          return bId - aId;
        });
        vesselState.all = vessels;
        updateVesselsSummary(vessels);
        renderVesselsList(vessels);
      })
      .catch(function (err) {
        console.error("Failed to load vessels:", err);
        setVesselsMessage("Unable to load vessels right now.", true);
        setVesselsSummary("Error");
        utils.showDashboardAlert("Unable to load vessels. Please try again later.", "danger");
      });
  }

  function getFpwBasePath() {
    var configured = String(window.FPW_BASE || "").replace(/\/+$/, "");
    if (configured) return configured;
    return String(window.location.pathname || "").replace(/\/(app|admin)\/.*$/i, "").replace(/\/+$/, "");
  }

  function readVesselImageResponse(response) {
    return response.text().then(function (text) {
      var data;
      try {
        data = text ? JSON.parse(text) : {};
      } catch (error) {
        data = { SUCCESS: false, MESSAGE: "Non-JSON response from vessel image API." };
      }
      if (!response.ok || data.SUCCESS === false) {
        data.status = response.status;
        throw data;
      }
      return data;
    });
  }

  function uploadVesselImage(vesselId, imageFile) {
    var normalizedVesselId = parseInt(vesselId, 10) || 0;
    if (normalizedVesselId <= 0) {
      return Promise.reject({
        SUCCESS: false,
        ERROR: "INVALID_VESSEL",
        MESSAGE: "Vessel id is required."
      });
    }

    var formData = new FormData();
    formData.append("vessel_id", String(normalizedVesselId));
    formData.append("image_file", imageFile);
    return fetch(
      getFpwBasePath() + "/api/v1/vesselImageUpload.cfm?vessel_id=" + encodeURIComponent(normalizedVesselId),
      {
        method: "POST",
        credentials: "same-origin",
        body: formData
      }
    ).then(readVesselImageResponse);
  }

  function removeVesselImage(vesselId) {
    return fetch(getFpwBasePath() + "/api/v1/vessel.cfc?method=handle&returnFormat=json", {
      method: "POST",
      credentials: "same-origin",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ action: "removeimage", vesselId: vesselId })
    }).then(readVesselImageResponse);
  }

  function clearVesselImagePreviewObjectUrl() {
    if (vesselImagePreviewObjectUrl && window.URL && typeof window.URL.revokeObjectURL === "function") {
      window.URL.revokeObjectURL(vesselImagePreviewObjectUrl);
    }
    vesselImagePreviewObjectUrl = "";
  }

  function setVesselImageError(message) {
    if (vesselImageInput) {
      vesselImageInput.classList.toggle("is-invalid", !!message);
    }
    if (vesselImageError) {
      vesselImageError.textContent = message || "";
    }
  }

  function getVesselImageUrl(vessel) {
    var image = vessel ? (utils.pick(vessel, ["IMAGE"], {}) || {}) : {};
    return (
      utils.pick(image, ["sourceUrl", "SOURCEURL", "SOURCE_URL", "thumbnailUrl", "THUMBNAILURL", "THUMBNAIL_URL"], "") ||
      (vessel ? utils.pick(vessel, ["IMAGE_URL", "THUMBNAIL_URL"], "") : "")
    );
  }

  function renderVesselImagePreview(imageUrl, canRemove) {
    if (vesselImagePreviewImg) {
      if (imageUrl) {
        vesselImagePreviewImg.src = imageUrl;
        vesselImagePreviewImg.classList.remove("d-none");
      } else {
        vesselImagePreviewImg.removeAttribute("src");
        vesselImagePreviewImg.classList.add("d-none");
      }
    }
    if (vesselImagePreviewEmpty) {
      vesselImagePreviewEmpty.classList.toggle("d-none", !!imageUrl);
    }
    if (removeVesselImageBtn) {
      removeVesselImageBtn.classList.toggle("d-none", !canRemove);
    }
  }

  function resetVesselImageState(vessel) {
    clearVesselImagePreviewObjectUrl();
    if (vesselImageInput) vesselImageInput.value = "";
    setVesselImageError("");
    vesselImageRemoveRequested = false;

    var currentUrl = getVesselImageUrl(vessel);
    vesselCurrentImage = currentUrl ? { url: currentUrl } : null;
    renderVesselImagePreview(currentUrl, !!currentUrl);
  }

  function selectedVesselImageFile() {
    if (!vesselImageInput || !vesselImageInput.files || !vesselImageInput.files.length) {
      return null;
    }
    return vesselImageInput.files[0];
  }

  function validateVesselImageFile(file) {
    var mime = String(file && file.type ? file.type : "").toLowerCase();
    var fileName = String(file && file.name ? file.name : "");
    if (!file) return "";
    if (file.size > (5 * 1024 * 1024)) {
      return "Image must be 5MB or smaller.";
    }
    if ((mime && !/^image\/(jpeg|pjpeg|png|webp|x-webp)$/i.test(mime)) || !/\.(jpe?g|png|webp)$/i.test(fileName)) {
      return "Only JPG, PNG, and WebP images are allowed.";
    }
    return "";
  }

  function handleVesselImageSelection() {
    var file = selectedVesselImageFile();
    var errorMessage = validateVesselImageFile(file);
    clearVesselImagePreviewObjectUrl();
    setVesselImageError(errorMessage);

    if (errorMessage) {
      if (vesselImageInput) vesselImageInput.value = "";
      renderVesselImagePreview(vesselCurrentImage ? vesselCurrentImage.url : "", !!vesselCurrentImage);
      return;
    }
    if (!file) {
      renderVesselImagePreview(vesselCurrentImage ? vesselCurrentImage.url : "", !!vesselCurrentImage);
      return;
    }

    vesselImageRemoveRequested = false;
    if (window.URL && typeof window.URL.createObjectURL === "function") {
      vesselImagePreviewObjectUrl = window.URL.createObjectURL(file);
      renderVesselImagePreview(vesselImagePreviewObjectUrl, true);
    }
  }

  function handleVesselImageRemoval() {
    var hadStoredImage = !!vesselCurrentImage;
    clearVesselImagePreviewObjectUrl();
    if (vesselImageInput) vesselImageInput.value = "";
    setVesselImageError("");
    vesselImageRemoveRequested = hadStoredImage;
    renderVesselImagePreview("", false);
  }

  function optionalInputValue(name) {
    var input = vesselOptionalInputs[name];
    return input ? String(input.value || "").trim() : "";
  }

  function setOptionalInputValue(name, value) {
    var input = vesselOptionalInputs[name];
    if (!input) return;
    input.value = value === null || value === undefined ? "" : String(value);
  }

  function collectCheckedValues(inputs) {
    return (inputs || []).filter(function (input) {
      return !!input.checked;
    }).map(function (input) {
      return input.value;
    }).join(",");
  }

  function setCheckedValues(inputs, storedValue) {
    var selected = String(storedValue === null || storedValue === undefined ? "" : storedValue)
      .split(",")
      .map(function (value) { return value.trim().toLowerCase(); })
      .filter(function (value) { return !!value; });

    (inputs || []).forEach(function (input) {
      input.checked = selected.indexOf(String(input.value || "").toLowerCase()) !== -1;
    });
  }

  function isCheckedValue(value) {
    var normalized = String(value === null || value === undefined ? "" : value).trim().toLowerCase();
    return normalized === "1" || normalized === "true" || normalized === "yes" || normalized === "on";
  }

  function syncOtherNavigationVisibility() {
    if (!vesselOtherNavigationGroup) return;
    vesselOtherNavigationGroup.classList.toggle("d-none", !(vesselNavigationOtherInput && vesselNavigationOtherInput.checked));
  }

  function ensureVesselModal() {
    if (!vesselModalEl) {
      vesselModalEl = document.getElementById("vesselModal");
      if (vesselModalEl) {
        vesselFormEl = vesselModalEl.querySelector("#vesselForm");
        vesselModalTitleEl = vesselModalEl.querySelector("#vesselModalLabel");
        vesselIdInput = vesselModalEl.querySelector("#vesselId");
        vesselNameInput = vesselModalEl.querySelector("#vesselName");
        vesselRegistrationInput = vesselModalEl.querySelector("#vesselRegistration");
        vesselTypeInput = vesselModalEl.querySelector("#vesselType");
        vesselLengthInput = vesselModalEl.querySelector("#vesselLength");
        vesselMaxSpeedInput = vesselModalEl.querySelector("#vesselMaxSpeed");
        vesselMostEfficientSpeedInput = vesselModalEl.querySelector("#vesselMostEfficientSpeed");
        vesselGallonsPerHourInput = vesselModalEl.querySelector("#vesselGallonsPerHour");
        vesselGphAtMaxSpeedInput = vesselModalEl.querySelector("#vesselGphAtMaxSpeed");
        vesselFuelCapacityInput = vesselModalEl.querySelector("#vesselFuelCapacity");
        vesselIsDefaultInput = vesselModalEl.querySelector("#vesselIsDefault");
        vesselMakeInput = vesselModalEl.querySelector("#vesselMake");
        vesselModelInput = vesselModalEl.querySelector("#vesselModel");
        vesselColorInput = vesselModalEl.querySelector("#vesselColor");
        vesselHomePortInput = vesselModalEl.querySelector("#vesselHomePort");
        vesselImageInput = vesselModalEl.querySelector("#vesselImage");
        vesselImagePreviewImg = vesselModalEl.querySelector("#vesselImagePreviewImg");
        vesselImagePreviewEmpty = vesselModalEl.querySelector("#vesselImagePreviewEmpty");
        removeVesselImageBtn = vesselModalEl.querySelector("#removeVesselImageBtn");
        vesselImageError = vesselModalEl.querySelector("#vesselImageError");
        vesselSaveBtn = vesselModalEl.querySelector("#saveVesselBtn");
        vesselSaveNotice = vesselModalEl.querySelector("#vesselSaveNotice");
        vesselNameError = vesselModalEl.querySelector("#vesselNameError");
        vesselTypeError = vesselModalEl.querySelector("#vesselTypeError");
        vesselLengthError = vesselModalEl.querySelector("#vesselLengthError");
        vesselColorError = vesselModalEl.querySelector("#vesselColorError");
        vesselOptionalInputs = {
          hin: vesselModalEl.querySelector("#vesselHin"),
          yearBuilt: vesselModalEl.querySelector("#vesselYearBuilt"),
          draft: vesselModalEl.querySelector("#vesselDraft"),
          hullMaterial: vesselModalEl.querySelector("#vesselHullMaterial"),
          prominentFeatures: vesselModalEl.querySelector("#vesselProminentFeatures"),
          callSignNumber: vesselModalEl.querySelector("#vesselCallSignNumber"),
          dscMmsi: vesselModalEl.querySelector("#vesselDscMmsi"),
          radio1Type: vesselModalEl.querySelector("#vesselRadio1Type"),
          radio1Channel: vesselModalEl.querySelector("#vesselRadio1Channel"),
          radio2Type: vesselModalEl.querySelector("#vesselRadio2Type"),
          radio2Channel: vesselModalEl.querySelector("#vesselRadio2Channel"),
          mobilePhone: vesselModalEl.querySelector("#vesselMobilePhone"),
          satellitePhone: vesselModalEl.querySelector("#vesselSatellitePhone"),
          primaryPropulsion: vesselModalEl.querySelector("#vesselPrimaryPropulsion"),
          primaryPropulsionType: vesselModalEl.querySelector("#vesselPrimaryPropulsionType"),
          numberPrimary: vesselModalEl.querySelector("#vesselNumberPrimary"),
          primaryFuelCapacity: vesselModalEl.querySelector("#vesselPrimaryFuelCapacity"),
          auxPropulsion: vesselModalEl.querySelector("#vesselAuxPropulsion"),
          auxPropulsionType: vesselModalEl.querySelector("#vesselAuxPropulsionType"),
          numberAux: vesselModalEl.querySelector("#vesselNumberAux"),
          auxFuelCapacity: vesselModalEl.querySelector("#vesselAuxFuelCapacity"),
          otherNavigation: vesselModalEl.querySelector("#vesselOtherNavigation"),
          aepirb: vesselModalEl.querySelector("#vesselAepirb"),
          anchor: vesselModalEl.querySelector("#vesselAnchor"),
          anchorLineLength: vesselModalEl.querySelector("#vesselAnchorLineLength"),
          otherEquipment: vesselModalEl.querySelector("#vesselOtherEquipment"),
          otherEquipmentB: vesselModalEl.querySelector("#vesselOtherEquipmentB"),
          otherEquipmentC: vesselModalEl.querySelector("#vesselOtherEquipmentC"),
          otherEquipmentD: vesselModalEl.querySelector("#vesselOtherEquipmentD")
        };
        vesselNavigationInputs = Array.prototype.slice.call(vesselModalEl.querySelectorAll(".vessel-navigation-option"));
        vesselVisualDistressInputs = Array.prototype.slice.call(vesselModalEl.querySelectorAll(".vessel-visual-distress-option"));
        vesselAudibleDistressInputs = Array.prototype.slice.call(vesselModalEl.querySelectorAll(".vessel-audible-distress-option"));
        vesselAdditionalGearInputs = Array.prototype.slice.call(vesselModalEl.querySelectorAll(".vessel-additional-gear-option"));
        vesselNavigationOtherInput = vesselModalEl.querySelector("#vesselNavigationOther");
        vesselOtherNavigationGroup = vesselModalEl.querySelector("#vesselOtherNavigationGroup");
      }
    }

    if (vesselModalEl && !vesselModal && window.bootstrap && window.bootstrap.Modal) {
      vesselModal = new window.bootstrap.Modal(vesselModalEl);
    }

    if (vesselModalEl && !vesselModalEl.dataset.listenersAttached) {
      if (vesselFormEl) {
        vesselFormEl.addEventListener("submit", function (event) {
          event.preventDefault();
        });
      }
      if (vesselNameInput) {
        vesselNameInput.addEventListener("input", function () {
          utils.clearFieldError(vesselNameInput, vesselNameError);
        });
      }
      if (vesselTypeInput) {
        vesselTypeInput.addEventListener("input", function () {
          utils.clearFieldError(vesselTypeInput, vesselTypeError);
        });
      }
      if (vesselLengthInput) {
        vesselLengthInput.addEventListener("input", function () {
          utils.clearFieldError(vesselLengthInput, vesselLengthError);
        });
      }
      if (vesselColorInput) {
        vesselColorInput.addEventListener("input", function () {
          utils.clearFieldError(vesselColorInput, vesselColorError);
        });
      }
      if (vesselImageInput) {
        vesselImageInput.addEventListener("change", handleVesselImageSelection);
      }
      if (removeVesselImageBtn) {
        removeVesselImageBtn.addEventListener("click", handleVesselImageRemoval);
      }
      if (vesselNavigationOtherInput) {
        vesselNavigationOtherInput.addEventListener("change", syncOtherNavigationVisibility);
      }
      if (vesselSaveBtn) {
        vesselSaveBtn.addEventListener("click", function () {
          saveVessel();
        });
      }
      vesselModalEl.addEventListener("hide.bs.modal", function () {
        vesselWizardSession++;
        if (vesselModalEl.contains(vesselSaveNotice)) clearVesselSaveNotice();
      });
      vesselModalEl.addEventListener("hidden.bs.modal", clearVesselImagePreviewObjectUrl);
      vesselModalEl.dataset.listenersAttached = "true";
    }
  }

  function clearVesselValidation() {
    utils.clearFieldError(vesselNameInput, vesselNameError);
    utils.clearFieldError(vesselTypeInput, vesselTypeError);
    utils.clearFieldError(vesselLengthInput, vesselLengthError);
    utils.clearFieldError(vesselColorInput, vesselColorError);
  }

  function resetVesselForm() {
    if (vesselFormEl && vesselFormEl.reset) {
      vesselFormEl.reset();
    }
    if (vesselIdInput) vesselIdInput.value = "0";
    if (vesselIsDefaultInput) vesselIsDefaultInput.checked = false;
    syncOtherNavigationVisibility();
    resetVesselImageState(null);
    clearVesselValidation();
  }

  function populateVesselForm(vessel) {
    if (!vessel) {
      resetVesselForm();
      return;
    }
    if (vesselIdInput) vesselIdInput.value = utils.pick(vessel, ["VESSELID", "ID"], 0);
    if (vesselNameInput) vesselNameInput.value = utils.pick(vessel, ["VESSELNAME", "NAME"], "");
    if (vesselRegistrationInput) vesselRegistrationInput.value = utils.pick(vessel, ["REGISTRATION", "REGNO"], "");
    if (vesselTypeInput) vesselTypeInput.value = utils.pick(vessel, ["TYPE"], "");
    if (vesselLengthInput) vesselLengthInput.value = utils.pick(vessel, ["LENGTH"], "");
    if (vesselMaxSpeedInput) vesselMaxSpeedInput.value = utils.pick(vessel, ["MAX_SPEED"], "");
    if (vesselMostEfficientSpeedInput) vesselMostEfficientSpeedInput.value = utils.pick(vessel, ["MOST_EFFICIENT_SPEED"], "");
    if (vesselGallonsPerHourInput) vesselGallonsPerHourInput.value = utils.pick(vessel, ["GALLONS_PER_HOUR"], "");
    if (vesselGphAtMaxSpeedInput) vesselGphAtMaxSpeedInput.value = utils.pick(vessel, ["GPH_AT_MAX_SPEED"], "");
    if (vesselFuelCapacityInput) vesselFuelCapacityInput.value = utils.pick(vessel, ["FUEL_CAPACITY"], "");
    if (vesselIsDefaultInput) {
      var isDefaultRaw = utils.pick(vessel, ["ISDEFAULTVESSEL", "isDefaultVessel"], 1);
      vesselIsDefaultInput.checked = String(isDefaultRaw) === "1" || String(isDefaultRaw).toLowerCase() === "true";
    }
    if (vesselMakeInput) vesselMakeInput.value = utils.pick(vessel, ["MAKE"], "");
    if (vesselModelInput) vesselModelInput.value = utils.pick(vessel, ["MODEL"], "");
    if (vesselColorInput) vesselColorInput.value = utils.pick(vessel, ["COLOR"], "");
    if (vesselHomePortInput) vesselHomePortInput.value = utils.pick(vessel, ["HOMEPORT"], "");
    setOptionalInputValue("hin", utils.pick(vessel, ["HIN", "hin"], ""));
    setOptionalInputValue("yearBuilt", utils.pick(vessel, ["YEARBUILT", "yearBuilt"], ""));
    setOptionalInputValue("draft", utils.pick(vessel, ["DRAFT", "draft"], ""));
    setOptionalInputValue("hullMaterial", utils.pick(vessel, ["HULLMATERIAL", "hullMaterial"], ""));
    setOptionalInputValue("prominentFeatures", utils.pick(vessel, ["PROMINENTFEATURES", "prominentFeatures"], ""));
    setOptionalInputValue("callSignNumber", utils.pick(vessel, ["CALLSIGNNUMBER", "callSignNumber"], ""));
    setOptionalInputValue("dscMmsi", utils.pick(vessel, ["DSCMMSI", "dscMmsi"], ""));
    setOptionalInputValue("radio1Type", utils.pick(vessel, ["RADIO_1_TYPE", "radio_1_type"], ""));
    setOptionalInputValue("radio1Channel", utils.pick(vessel, ["RADIO_1_CHANNEL", "radio_1_channel"], ""));
    setOptionalInputValue("radio2Type", utils.pick(vessel, ["RADIO_2_TYPE", "radio_2_type"], ""));
    setOptionalInputValue("radio2Channel", utils.pick(vessel, ["RADIO_2_CHANNEL", "radio_2_channel"], ""));
    setOptionalInputValue("mobilePhone", utils.pick(vessel, ["MOBILEPHONE", "mobilePhone"], ""));
    setOptionalInputValue("satellitePhone", utils.pick(vessel, ["SATTELITE", "sattelite"], ""));
    setOptionalInputValue("primaryPropulsion", utils.pick(vessel, ["PRIMARYPROPULSION", "primaryPropulsion"], ""));
    setOptionalInputValue("primaryPropulsionType", utils.pick(vessel, ["PRIMARYPROPULSIONTYPE", "primaryPropulsionType"], ""));
    setOptionalInputValue("numberPrimary", utils.pick(vessel, ["NUMBERPRIMARY", "numberPrimary"], ""));
    setOptionalInputValue("primaryFuelCapacity", utils.pick(vessel, ["PRIMARYFUELCAPACITY", "primaryFuelCapacity"], ""));
    setOptionalInputValue("auxPropulsion", utils.pick(vessel, ["AUXPROPULSION", "auxPropulsion"], ""));
    setOptionalInputValue("auxPropulsionType", utils.pick(vessel, ["AUXPROPULSIONTYPE", "auxPropulsionType"], ""));
    setOptionalInputValue("numberAux", utils.pick(vessel, ["NUMBERAUX", "numberAux"], ""));
    setOptionalInputValue("auxFuelCapacity", utils.pick(vessel, ["AUXFUELCAPACITY", "auxFuelCapacity"], ""));
    setCheckedValues(vesselNavigationInputs, utils.pick(vessel, ["NAVIGATION", "navigation"], ""));
    setOptionalInputValue("otherNavigation", utils.pick(vessel, ["OTHERNAVIGATION", "otherNavigation"], ""));
    setCheckedValues(vesselVisualDistressInputs, utils.pick(vessel, ["VISUALDISTRESSSIGNALS", "visualDistressSignals"], ""));
    setCheckedValues(vesselAudibleDistressInputs, utils.pick(vessel, ["AUDIBLEDISTRESSSIGNALS", "audibleDistressSignals"], ""));
    setOptionalInputValue("aepirb", utils.pick(vessel, ["AEPIRB", "aepirb"], ""));
    if (vesselOptionalInputs.anchor) {
      vesselOptionalInputs.anchor.checked = isCheckedValue(utils.pick(vessel, ["ANCHOR", "anchor"], ""));
    }
    setOptionalInputValue("anchorLineLength", utils.pick(vessel, ["ANCHORLINELENGTH", "anchorLineLength"], ""));
    setCheckedValues(vesselAdditionalGearInputs, utils.pick(vessel, ["ADDITIONALGEAR", "additionalGear"], ""));
    setOptionalInputValue("otherEquipment", utils.pick(vessel, ["OTHEREQUIPMENT", "otherEquipment"], ""));
    setOptionalInputValue("otherEquipmentB", utils.pick(vessel, ["OTHEREQUIPMENT_B", "otherEquipment_b"], ""));
    setOptionalInputValue("otherEquipmentC", utils.pick(vessel, ["OTHEREQUIPMENT_C", "otherEquipment_c"], ""));
    setOptionalInputValue("otherEquipmentD", utils.pick(vessel, ["OTHEREQUIPMENT_D", "otherEquipment_d"], ""));
    syncOtherNavigationVisibility();
    resetVesselImageState(vessel);
    clearVesselValidation();
  }

  function openVesselModal(vessel) {
    ensureVesselModal();
    if (!vesselModalEl || !vesselModal) {
      return;
    }
    var vesselId = vessel ? utils.pick(vessel, ["VESSELID", "ID"], 0) : 0;
    if (vesselModalTitleEl) {
      vesselModalTitleEl.textContent = vesselId ? "Edit Vessel" : "Vessel Wizard";
    }
    clearVesselSaveNotice();
    setVesselSaving(false);
    populateVesselForm(vessel);
    setVesselWizardMode(true);
    vesselModal.show();
  }

  function buildVesselPayload() {
    return {
      VESSELID: parseInt(vesselIdInput ? vesselIdInput.value : "0", 10) || 0,
      VESSELNAME: vesselNameInput ? vesselNameInput.value.trim() : "",
      REGISTRATION: vesselRegistrationInput ? vesselRegistrationInput.value.trim() : "",
      TYPE: vesselTypeInput ? vesselTypeInput.value.trim() : "",
      LENGTH: vesselLengthInput ? vesselLengthInput.value.trim() : "",
      MAX_SPEED: vesselMaxSpeedInput ? vesselMaxSpeedInput.value.trim() : "",
      MOST_EFFICIENT_SPEED: vesselMostEfficientSpeedInput ? vesselMostEfficientSpeedInput.value.trim() : "",
      GALLONS_PER_HOUR: vesselGallonsPerHourInput ? vesselGallonsPerHourInput.value.trim() : "",
      GPH_AT_MAX_SPEED: vesselGphAtMaxSpeedInput ? vesselGphAtMaxSpeedInput.value.trim() : "",
      FUEL_CAPACITY: vesselFuelCapacityInput ? vesselFuelCapacityInput.value.trim() : "",
      ISDEFAULTVESSEL: vesselIsDefaultInput && vesselIsDefaultInput.checked ? 1 : 0,
      MAKE: vesselMakeInput ? vesselMakeInput.value.trim() : "",
      MODEL: vesselModelInput ? vesselModelInput.value.trim() : "",
      COLOR: vesselColorInput ? vesselColorInput.value.trim() : "",
      HOMEPORT: vesselHomePortInput ? vesselHomePortInput.value.trim() : "",
      HIN: optionalInputValue("hin"),
      YEARBUILT: optionalInputValue("yearBuilt"),
      DRAFT: optionalInputValue("draft"),
      HULLMATERIAL: optionalInputValue("hullMaterial"),
      PROMINENTFEATURES: optionalInputValue("prominentFeatures"),
      CALLSIGNNUMBER: optionalInputValue("callSignNumber"),
      DSCMMSI: optionalInputValue("dscMmsi"),
      RADIO_1_TYPE: optionalInputValue("radio1Type"),
      RADIO_1_CHANNEL: optionalInputValue("radio1Channel"),
      RADIO_2_TYPE: optionalInputValue("radio2Type"),
      RADIO_2_CHANNEL: optionalInputValue("radio2Channel"),
      MOBILEPHONE: optionalInputValue("mobilePhone"),
      SATTELITE: optionalInputValue("satellitePhone"),
      PRIMARYPROPULSION: optionalInputValue("primaryPropulsion"),
      PRIMARYPROPULSIONTYPE: optionalInputValue("primaryPropulsionType"),
      NUMBERPRIMARY: optionalInputValue("numberPrimary"),
      PRIMARYFUELCAPACITY: optionalInputValue("primaryFuelCapacity"),
      AUXPROPULSION: optionalInputValue("auxPropulsion"),
      AUXPROPULSIONTYPE: optionalInputValue("auxPropulsionType"),
      NUMBERAUX: optionalInputValue("numberAux"),
      AUXFUELCAPACITY: optionalInputValue("auxFuelCapacity"),
      NAVIGATION: collectCheckedValues(vesselNavigationInputs),
      OTHERNAVIGATION: optionalInputValue("otherNavigation"),
      VISUALDISTRESSSIGNALS: collectCheckedValues(vesselVisualDistressInputs),
      AUDIBLEDISTRESSSIGNALS: collectCheckedValues(vesselAudibleDistressInputs),
      AEPIRB: optionalInputValue("aepirb"),
      ANCHOR: vesselOptionalInputs.anchor && vesselOptionalInputs.anchor.checked ? 1 : 0,
      ANCHORLINELENGTH: optionalInputValue("anchorLineLength"),
      ADDITIONALGEAR: collectCheckedValues(vesselAdditionalGearInputs),
      OTHEREQUIPMENT: optionalInputValue("otherEquipment"),
      OTHEREQUIPMENT_B: optionalInputValue("otherEquipmentB"),
      OTHEREQUIPMENT_C: optionalInputValue("otherEquipmentC"),
      OTHEREQUIPMENT_D: optionalInputValue("otherEquipmentD")
    };
  }

  function revealVesselField(input) {
    var index = vesselSteps.findIndex(function (step) { return step.panel.contains(input); });
    if (index !== vesselStep) showVesselStep(index, false, false);
    input.focus();
  }

  function validateVesselFields(section) {
    var firstInvalid = null;
    var adding = vesselModalEl.classList.contains("fpw-wiz-reference");
    if (!section || section.contains(vesselNameInput)) {
      clearVesselValidation();
      var imageError = validateVesselImageFile(selectedVesselImageFile());
      setVesselImageError(imageError);
      if (imageError) firstInvalid = vesselImageInput;
      [
        [vesselNameInput, vesselNameError, "Vessel name is required."],
        [vesselTypeInput, vesselTypeError, "Vessel type is required."],
        [vesselLengthInput, vesselLengthError, "Vessel length is required."],
        [vesselColorInput, vesselColorError, "Hull color is required."]
      ].forEach(function (field) {
        if (!field[0].value.trim()) {
          utils.setFieldError(field[0], field[1], field[2]);
          firstInvalid = firstInvalid || field[0];
        }
      });
    }
    [vesselOptionalInputs.primaryFuelCapacity, vesselOptionalInputs.auxFuelCapacity,
      vesselOptionalInputs.numberPrimary, vesselOptionalInputs.numberAux].forEach(function (input) {
      if (input && (!section || section.contains(input)) && !input.checkValidity()) {
        firstInvalid = firstInvalid || input;
        if (!adding) input.reportValidity();
      }
    });
    if (firstInvalid && adding) {
      revealVesselField(firstInvalid);
      if (!firstInvalid.classList.contains("is-invalid")) firstInvalid.reportValidity();
    }
    return !firstInvalid;
  }

  function clearVesselSaveNotice() {
    window.clearTimeout(vesselSaveNoticeTimer);
    vesselSaveNoticeTimer = null;
    vesselSaveNotice.classList.remove("is-fading");
    vesselSaveNotice.textContent = "";
  }

  function showVesselSaved(finalStep) {
    var host = finalStep ? document.body : document.getElementById("vesselWizardSubtitle");
    clearVesselSaveNotice();
    if (vesselSaveNotice.parentNode !== host) host.appendChild(vesselSaveNotice);
    vesselSaveNotice.textContent = "Vessel saved.";
    vesselSaveNoticeTimer = window.setTimeout(function () {
      if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
        clearVesselSaveNotice();
        return;
      }
      vesselSaveNotice.classList.add("is-fading");
      vesselSaveNoticeTimer = window.setTimeout(clearVesselSaveNotice, 500);
    }, 3000);
  }

  function setVesselSaving(saving) {
    vesselSaveBtn.disabled = saving;
    vesselSaveBtn.firstElementChild.textContent = saving ? "Saving…" : "Save Vessel";
    var savingImage = saving && !!(selectedVesselImageFile() || vesselImageRemoveRequested);
    vesselImageInput.disabled = savingImage;
    removeVesselImageBtn.disabled = savingImage;
  }

  function saveVessel() {
    if (vesselSaveBtn.disabled || !vesselModalEl.classList.contains("show") || vesselFormEl.querySelector(".wiz-fade-enter-active")) return;
    if (!window.Api || typeof window.Api.saveVessel !== "function") {
      utils.showAlertModal("Vessel API is unavailable.");
      return;
    }
    if (!validateVesselFields()) {
      clearVesselSaveNotice();
      return;
    }
    var payload = buildVesselPayload();
    var imageFile = selectedVesselImageFile();
    var removeImage = vesselImageRemoveRequested;
    var session = vesselWizardSession;
    var finalStep = vesselStep === vesselSteps.length - 1;
    setVesselSaving(true);

    Api.saveVessel({ vessel: payload })
      .then(function (data) {
        var savedVesselId;

        if (!utils.ensureAuthResponse(data)) {
          return null;
        }
        if (data.SUCCESS !== true) {
          throw data;
        }

        savedVesselId = parseInt(data.VESSELID || payload.VESSELID || 0, 10) || 0;
        if (session === vesselWizardSession) vesselIdInput.value = String(savedVesselId);
        if (!imageFile && !removeImage) return data;
        if (imageFile && session === vesselWizardSession) vesselSaveBtn.firstElementChild.textContent = "Uploading image…";
        return (imageFile ? uploadVesselImage(savedVesselId, imageFile) : removeVesselImage(savedVesselId))
          .then(function (imageResult) {
            if (session === vesselWizardSession) resetVesselImageState(imageResult);
            return data;
          })
          .catch(function (imageError) {
            if (imageError && typeof imageError === "object") {
              imageError.VESSEL_IMAGE_ERROR = true;
              throw imageError;
            }
            throw { MESSAGE: "Vessel saved, but the image could not be updated.", VESSEL_IMAGE_ERROR: true };
          });
      })
      .then(function (data) {
        if (!data) return;
        if (session === vesselWizardSession) {
          showVesselSaved(finalStep);
          if (finalStep) vesselModal.hide();
        }
        loadVessels();
      })
      .catch(function (err) {
        var message = (err && err.MESSAGE) ? err.MESSAGE : "Unable to save vessel.";
        console.error("Failed to save vessel:", err);
        if (session !== vesselWizardSession) return;
        clearVesselSaveNotice();
        if (err && err.VESSEL_IMAGE_ERROR) {
          setVesselImageError(message);
          if (vesselModalEl.classList.contains("fpw-wiz-reference")) revealVesselField(vesselImageInput);
          message = "Vessel saved, but the image could not be updated. " + message;
        } else if (vesselModalEl.classList.contains("fpw-wiz-reference") && err &&
                   /^(Primary|Auxiliary) fuel capacity must be between /.test(err.DETAIL)) {
          revealVesselField(err.DETAIL.startsWith("Primary") ? vesselOptionalInputs.primaryFuelCapacity : vesselOptionalInputs.auxFuelCapacity);
          message = err.DETAIL;
        }
        utils.showAlertModal(message);
      })
      .finally(function () {
        if (session === vesselWizardSession) setVesselSaving(false);
      });
  }

  function findVesselById(vesselId) {
    var list = vesselState.all || [];
    for (var i = 0; i < list.length; i++) {
      var currentId = utils.pick(list[i], ["VESSELID", "ID"], 0);
      if (String(currentId) === String(vesselId)) {
        return list[i];
      }
    }
    return null;
  }

  function deleteVessel(vesselId, triggerButton) {
    if (!window.Api || typeof window.Api.deleteVessel !== "function") {
      return;
    }

    var originalText = "";
    if (triggerButton) {
      originalText = triggerButton.textContent;
      triggerButton.disabled = true;
      triggerButton.textContent = "Deleting…";
    }

    Api.deleteVessel(vesselId)
      .then(function (data) {
        if (!utils.ensureAuthResponse(data)) {
          return;
        }
        if (!data.SUCCESS) {
          throw data;
        }
        loadVessels();
      })
      .catch(function (err) {
        console.error("Failed to delete vessel:", err);
        utils.showDashboardAlert((err && err.MESSAGE) ? err.MESSAGE : "Delete failed.", "danger");
      })
      .finally(function () {
        if (triggerButton) {
          triggerButton.disabled = false;
          triggerButton.textContent = originalText || "Delete";
        }
      });
  }

  function handleVesselsListClick(event) {
    var target = event.target;
    if (!target) return;
    var button = target.closest("button[data-vessel-id]");
    if (!button) return;

    var vesselId = button.getAttribute("data-vessel-id");
    var action = button.getAttribute("data-action");
    if (!vesselId) return;

    if (action === "edit") {
      var vessel = findVesselById(vesselId);
      openVesselModal(vessel);
    } else if (action === "delete") {
      if (!window.Api || typeof window.Api.canDeleteVessel !== "function") {
        return;
      }
      button.disabled = true;
      Api.canDeleteVessel(vesselId)
        .then(function (data) {
          if (!utils.ensureAuthResponse(data)) {
            return;
          }
          if (data.SUCCESS !== true) {
            throw data;
          }
          if (!data.CANDELETE) {
            utils.showAlertModal(data.MESSAGE || "This vessel cannot be deleted.");
            return;
          }
          var vessel = findVesselById(vesselId);
          var vesselName = vessel ? utils.pick(vessel, ["VESSELNAME", "NAME"], "") : "";
          var confirmText = vesselName ? "Delete " + vesselName + "?" : "Delete this vessel?";
          utils.showConfirmModal(confirmText).then(function (confirmed) {
            if (!confirmed) return;
            deleteVessel(vesselId, button);
          });
        })
        .catch(function (err) {
          console.error("Failed to check vessel usage:", err);
          utils.showAlertModal((err && err.MESSAGE) ? err.MESSAGE : "Unable to check vessel usage.");
        })
        .finally(function () {
          button.disabled = false;
        });
    }
  }

  function initVessels() {
    var listEl = document.getElementById("vesselsList");
    var addVesselBtn = document.getElementById("addVesselBtn");
    if (!listEl && !addVesselBtn) return;

    ensureVesselModal();

    if (addVesselBtn) {
      addVesselBtn.addEventListener("click", function () {
        openVesselModal(null);
      });
    }

    if (listEl) {
      listEl.addEventListener("click", handleVesselsListClick);
    }

    document.addEventListener("fpw:dashboard:user-ready", function () {
      loadVessels();
    });
  }

  window.FPW.DashboardModules.vessels = {
    init: initVessels
  };
})(window, document);











