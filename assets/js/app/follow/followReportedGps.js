(function (window, document) {
  "use strict";

  var stopWatching;
  var sources = {
    MANUAL_COMPANION: "Manual check-in (Companion)",
    MANUAL_WEB: "Manual check-in (website)"
  };
  var pin = '<svg xmlns="http://www.w3.org/2000/svg" width="30" height="40" viewBox="0 0 30 40" aria-hidden="true">' +
    '<path d="M15 39S1 23 1 15a14 14 0 0 1 28 0c0 8-14 24-14 24Z" fill="#176ac0" stroke="white" stroke-width="2"/>' +
    '<g fill="none" stroke="white" stroke-width="1.8"><circle cx="15" cy="15" r="6"/>' +
    '<path d="M15 5v6m0 8v6M5 15h6m8 0h6"/></g></svg>';

  function start(map, stream, invite, updateEntries) {
    if (stopWatching) stopWatching();
    var panel = document.getElementById("followReportedGps");
    if (!panel || (!map && !updateEntries) || !stream || stream.privacy_mode !== "invite" || !invite) return;
    var streamId = Number(stream.id || stream.stream_id);
    if (!Number.isSafeInteger(streamId) || streamId <= 0) return;

    var marker = null;
    var timer;
    var pending;
    var summary = document.createElement("span");
    summary.setAttribute("role", "status");
    var focus = document.createElement("button");
    focus.type = "button";
    focus.className = "btn secondary";
    focus.textContent = "Show on map";
    focus.setAttribute("aria-label", "Show latest reported GPS on map");
    focus.addEventListener("click", function () {
      if (marker) map.panTo(marker.getLatLng());
    });
    panel.replaceChildren(summary, document.createTextNode(" "), focus);

    function clear() {
      if (marker) marker.remove();
      marker = null;
      summary.textContent = "";
      panel.hidden = true;
    }

    function display(point) {
      if (!map || !point || point.hasLocation !== true || !Number.isFinite(point.latitude) || Math.abs(point.latitude) > 90 ||
          !Number.isFinite(point.longitude) || Math.abs(point.longitude) > 180 ||
          !Object.prototype.hasOwnProperty.call(sources, point.source)) {
        clear();
        return;
      }
      var captured = new Date(point.capturedAtUtc);
      if (!Number.isFinite(captured.getTime()) || typeof point.capturedAtUtc !== "string") {
        clear();
        return;
      }
      var age = Math.max(0, Date.now() - captured.getTime());
      var minutes = Math.floor(age / 60000);
      var elapsed = minutes === 0 ? "Less than a minute ago" : minutes + (minutes === 1 ? " minute ago" : " minutes ago");
      var freshness = age < 300000 ? "Recently reported · " + elapsed :
        age <= 1800000 ? "Last reported " + elapsed : "Older position — no recent GPS update · " + elapsed;
      var details = ["Latest reported GPS", freshness, "Captured " + captured.toLocaleString(undefined, {
        year: "numeric", month: "short", day: "numeric", hour: "numeric", minute: "2-digit", second: "2-digit", timeZoneName: "short"
      }), sources[point.source]];
      if (Number.isFinite(point.accuracyMeters) && point.accuracyMeters >= 0) {
        details.push("Accuracy ±" + point.accuracyMeters.toLocaleString(undefined, {maximumFractionDigits: 1}) + " m");
      }
      var label = details.join(" · ");
      var coords = [point.latitude, point.longitude];
      if (!marker) {
        marker = window.L.marker(coords, {
          icon: window.L.divIcon({className: "follow-reported-gps-pin", html: pin, iconSize: [30, 40], iconAnchor: [15, 39]}),
          title: "Latest reported GPS", alt: "Latest reported GPS", zIndexOffset: 1000
        }).addTo(map);
        marker.bindTooltip(document.createElement("span"), {direction: "top", offset: [0, -34]});
      } else {
        marker.setLatLng(coords);
      }
      marker.getTooltip().getContent().textContent = label;
      marker.getTooltip().update();
      if (summary.textContent !== label) summary.textContent = label;
      panel.hidden = false;
    }

    async function refresh() {
      if (document.hidden || pending) return;
      var request = new AbortController();
      pending = request;
      var timeout = window.setTimeout(function () { request.abort(); }, 10000);
      try {
        var response = await window.fetch((window.FPW_BASE || "") + "/api/v1/followGps.cfc?method=latest&returnFormat=json", {
          method: "POST", credentials: "omit", mode: "same-origin", cache: "no-store", redirect: "error", referrerPolicy: "no-referrer",
          headers: {"Content-Type": "application/json"}, body: JSON.stringify(updateEntries ? {streamId: streamId, invite: invite, includeEntries: true} : {streamId: streamId, invite: invite}), signal: request.signal
        });
        var point = response.ok ? await response.json() : null;
        if (pending === request && !document.hidden) {
          if (updateEntries) updateEntries(point && point.entries || {});
          display(point);
        }
      } catch (error) {
        if (pending === request) { clear(); if (updateEntries) updateEntries({}); }
      } finally {
        window.clearTimeout(timeout);
        if (pending === request) pending = null;
      }
    }

    function pause() {
      window.clearInterval(timer);
      if (pending) pending.abort();
      pending = null;
      clear();
      if (updateEntries) updateEntries({});
    }

    function resume() {
      pause();
      if (!document.hidden) {
        refresh();
        timer = window.setInterval(refresh, 30000);
      }
    }

    document.addEventListener("visibilitychange", resume);
    window.addEventListener("pagehide", pause);
    window.addEventListener("pageshow", resume);
    stopWatching = function () {
      pause();
      document.removeEventListener("visibilitychange", resume);
      window.removeEventListener("pagehide", pause);
      window.removeEventListener("pageshow", resume);
      stopWatching = null;
    };
    resume();
  }

  window.FPWFollowReportedGps = {start: start};
})(window, document);
