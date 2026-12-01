(function () {
  'use strict';
  let active;
  function refreshVisible() {
    if (active && active.panel.isConnected && !document.hidden) active.refresh();
  }
  window.addEventListener('pageshow', refreshVisible);
  window.addEventListener('focus', refreshVisible);
  document.addEventListener('visibilitychange', refreshVisible);

  function uuid() {
    if (crypto.randomUUID) return crypto.randomUUID();
    const bytes = crypto.getRandomValues(new Uint8Array(16));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    const hex = Array.from(bytes, n => n.toString(16).padStart(2, '0')).join('');
    return [hex.slice(0,8), hex.slice(8,12), hex.slice(12,16), hex.slice(16,20), hex.slice(20)].join('-');
  }
  async function request(url, body) {
    const headers = {Accept: 'application/json'};
    if (body) {
      headers['Content-Type'] = 'application/json';
      headers['X-CSRF-Token'] = await window.Api.getAuthCsrfToken();
    }
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 18000);
    try {
      const res = await fetch(url, {method: body ? 'POST' : 'GET', credentials: 'same-origin',
        cache: 'no-store', headers, body: body ? JSON.stringify(body) : undefined, signal: controller.signal});
      const result = await res.json();
      if (res.status === 202 || !res.ok || (result.SUCCESS !== true && result.success !== true)) {
        const error = new Error('FPW acknowledgement unavailable');
        error.result = result;
        throw error;
      }
      return result;
    } finally { clearTimeout(timer); }
  }

  // The tab retains the operation ID. Its exact retry payload is sealed for the current signed-in session.
  function encode(bytes) { return btoa(String.fromCharCode(...new Uint8Array(bytes))); }
  function decode(text) { return Uint8Array.from(atob(text), c => c.charCodeAt(0)); }
  async function tabKey() {
    const token = await window.Api.getAuthCsrfToken();
    const raw = await crypto.subtle.digest('SHA-256', new TextEncoder().encode('FPW web check-in retry v1 ' + token));
    return crypto.subtle.importKey('raw', raw, 'AES-GCM', false, ['encrypt','decrypt']);
  }

  function bind(panel, hooks) {
    const box = panel.querySelector('[data-ac-gps-sharing]');
    if (!box) return null;
    const trip = Number(box.dataset.trip);
    const base = panel.dataset.fpwBase || '';
    const share = base + '/api/v1/tripGpsSharing.cfc?method=handle&action=';
    const endpoint = base + '/api/v1/floatplan.cfc?method=handle&action=checkin';
    const storageKey = 'fpw.web.checkin.' + box.dataset.captain + '.' + trip;
    const toggle = box.querySelector('[data-gps-switch]');
    const status = box.querySelector('[role=status]');
    const retry = box.querySelector('[data-gps-retry]');
    const privateButton = box.querySelector('[data-gps-private]');
    const noFix = box.querySelector('[data-gps-no-fix]');
    const buttons = panel.querySelectorAll('[data-ac-v2-action]');
    let state, preference, draft, immutable, saved, recovery, fallback, retryAction, busy = false, serial = 0, acquisition = 0;
    try { saved = JSON.parse(sessionStorage.getItem(storageKey)); } catch (error) { /* Tab storage may be unavailable. */ }

    if (!saved && history.state) saved = history.state[storageKey];
    function remember(record) {
      try {
        if (record) sessionStorage.setItem(storageKey, JSON.stringify(record));
        else sessionStorage.removeItem(storageKey);
      } catch (error) { /* History retains the operation ID when tab storage is restricted. */ }
      try {
        const entry = {...history.state};
        if (record) entry[storageKey] = {id:record.id,status:record.status,hadGps:record.hadGps};
        else delete entry[storageKey];
        history.replaceState(entry, '');
      } catch (error) { /* The immutable live copy can still be retried. */ }
    }

    function lockButtons() {
      if (busy || saved || fallback) buttons.forEach(b => { b.disabled = true; });
      else hooks.restore(buttons);
      toggle.disabled = !state || busy || Boolean(preference || saved || fallback);
    }
    function controls() {
      retry.hidden = !retryAction;
      privateButton.hidden = !fallback;
      noFix.hidden = true;
      lockButtons();
    }
    function display(message) {
      if (state) {
        toggle.hidden = false;
        toggle.setAttribute('aria-checked', String(state.enabled));
        toggle.textContent = state.enabled ? 'On' : 'Off';
      }
      if (message) status.textContent = message;
      else if (!state) status.textContent = 'GPS sharing status is currently unavailable.';
      else if (!state.enabled) status.textContent = 'GPS sharing is off. Your reported GPS positions remain private.';
      else if (!state.publicationAvailable) status.textContent = 'GPS sharing is not currently available for this trip. You can still check in.';
      else if (state.confirmed) status.textContent = 'GPS sharing is active for authorized Follow viewers. Choosing a check-in status shares its new GPS fix.';
      else status.textContent = 'GPS sharing is on. Choosing a check-in status confirms sharing its new GPS fix.';
      lockButtons();
    }
    function readState() { return request(share + 'getState&floatPlanId=' + trip); }
    async function refresh() {
      if (busy || preference) return;
      const turn = ++serial;
      try {
        const next = await readState();
        if (turn === serial && panel.isConnected) {
          state = next; if (retryAction === refresh) { retryAction = null; controls(); }
          display();
        }
      } catch (error) {
        if (turn === serial && panel.isConnected) {
          if (!saved && !fallback && !preference) { retryAction = refresh; controls(); }
          display('GPS sharing status is currently unavailable.');
        }
      }
    }
    async function updatePreference() {
      if (!preference || busy) return;
      busy = true; ++serial; retryAction = null; controls();
      display('Updating GPS sharing preference… Waiting for FPW to confirm.');
      try {
        state = await request(share + 'setPreference', preference);
        preference = null;
        display();
      } catch (error) {
        if (error.result && error.result.error === 'STALE_PREFERENCE_REVISION') {
          preference = null;
          try { state = await readState(); display('The sharing choice changed elsewhere. Review the current switch before changing it.'); }
          catch (unavailable) { display('GPS sharing status is currently unavailable.'); }
        } else {
          display('FPW has not confirmed your sharing change. Retry to verify the current preference.');
          retryAction = updatePreference;
        }
      } finally { busy = false; controls(); }
    }
    toggle.addEventListener('click', () => {
      if (toggle.disabled || !state) return;
      preference = {floatPlanId:trip, operationId:uuid(), expectedRevision:state.revision, enabled:!state.enabled};
      updatePreference();
    });
    retry.addEventListener('click', () => { if (!busy && retryAction) retryAction(); });
    privateButton.addEventListener('click', () => {
      if (busy || !fallback) return;
      const original = fallback; fallback = null; retryAction = null;
      acquire(original, null);
    });

    async function persist(payload) {
      immutable = JSON.stringify(payload);
      saved = {id:payload.webSubmissionId, status:payload.status, hadGps:Boolean(payload.location)};
      try {
        if (crypto.subtle) {
          const iv = crypto.getRandomValues(new Uint8Array(12));
          const sealed = await crypto.subtle.encrypt({name:'AES-GCM', iv}, await tabKey(), new TextEncoder().encode(immutable));
          saved.iv = encode(iv); saved.sealed = encode(sealed);
        }
      } catch (error) { /* Receipt lookup still works with the operation ID. */ }
      remember(saved);
    }
    function clearSaved() {
      remember(null);
      saved = null; immutable = null; recovery = null;
    }
    function pending() {
      busy = false; fallback = null; retryAction = deliver; controls();
      hooks.feedback('Check-in delivery has not yet been confirmed. Retry to verify your submission.', 'is-error');
    }
    async function deliver() {
      if (!saved || busy) return;
      busy = true; retryAction = null; controls();
      let payload;
      try {
        if (!immutable && saved.sealed) {
          try {
            const bytes = await crypto.subtle.decrypt({name:'AES-GCM', iv:decode(saved.iv)}, await tabKey(), decode(saved.sealed));
            immutable = new TextDecoder().decode(bytes);
          } catch (error) { /* Ask the server for the original receipt after a session change. */ }
        }
        payload = immutable ? JSON.parse(immutable) : null;
        const result = await request(endpoint, payload || {floatPlanId:trip, webSubmissionId:saved.id, reconcileOnly:true});
        const report = payload || {status:saved.status};
        clearSaved(); busy = false; controls();
        await hooks.completed(result.MESSAGE || 'Check-in recorded.', report);
      } catch (error) {
        if (!saved) return;
        const rejection = error.result || {};
        if (rejection.ERROR === 'WEB_CHECKIN_NOT_RECEIVED' && !payload) {
          recovery = saved;
          draft = {floatPlanId:trip,status:saved.status,webSubmissionId:saved.id};
          busy = false; retryAction = () => {
            const note = panel.querySelector('textarea');
            if (note && note.value.trim()) draft.note = note.value;
            start(draft);
          }; controls();
          hooks.feedback('FPW has no record of this check-in. Review your note and sharing choice, then retry the same status and submission.', 'is-error');
        } else if (rejection.ERROR === 'SUBMISSION_PAYLOAD_CONFLICT') {
          immutable = null; delete saved.sealed; delete saved.iv;
          remember(saved);
          pending();
        } else if (rejection.recorded === false && payload && payload.publicationIntent &&
            !['SUBMISSION_PAYLOAD_CONFLICT','SUBMISSION_UNAVAILABLE'].includes(rejection.ERROR)) {
          clearSaved(); busy = false; fallback = {...payload}; delete fallback.location; delete fallback.publicationIntent;
          controls(); hooks.feedback('FPW did not record this check-in. You can send it without sharing a position.', 'is-error'); refresh();
        } else if (rejection.recorded === false && payload && !['SUBMISSION_PAYLOAD_CONFLICT','SUBMISSION_UNAVAILABLE'].includes(rejection.ERROR)) {
          clearSaved(); busy = false; controls(); hooks.feedback(rejection.MESSAGE || 'FPW could not record this check-in. Review the trip and try again.', 'is-error');
        } else pending();
      }
    }
    async function acquire(payload, intent) {
      busy = true; retryAction = null; fallback = null; controls();
      const generation = ++acquisition;
      hooks.feedback('Requesting GPS for this check-in…', '');
      let submitted = false;
      async function finish(location) {
        if (submitted || generation !== acquisition || !panel.isConnected) return;
        submitted = true; noFix.hidden = true;
        const body = {...payload};
        if (location) { body.location = location; if (intent) body.publicationIntent = intent; }
        hooks.feedback(location ? 'Submitting check-in…' : 'Submitting check-in without GPS…', '');
        await persist(body); busy = false; await deliver();
      }
      noFix.hidden = false; noFix.onclick = () => finish(null);
      let location;
      try { location = await hooks.capture(Boolean(intent)); } catch (error) { location = null; }
      if (!location && recovery && recovery.hadGps && !submitted) {
        hooks.feedback('A fresh GPS fix is unavailable. Select Send without GPS to confirm this change.', 'is-error');
        return;
      }
      await finish(location);
    }
    async function start(payload) {
      if (busy || (saved && (!recovery || recovery.id !== payload.webSubmissionId)) || preference) return;
      busy = true; ++serial; retryAction = null; fallback = null; controls();
      const reviewed = state;
      try {
        state = await readState(); display();
        if (!reviewed || reviewed.revision !== state.revision || reviewed.disclosureVersion !== state.disclosureVersion ||
            reviewed.enabled !== state.enabled || reviewed.publicationAvailable !== state.publicationAvailable) {
          busy = false; if (recovery) retryAction = () => start(payload); controls();
          hooks.feedback(recovery ? 'Review the current sharing choice, then retry your check-in.' : 'Review the current GPS sharing choice, then select your check-in status again.', ''); return;
        }
        let intent = null;
        if (state.enabled && state.publicationAvailable) {
          const answer = await request(share+'confirmPublication', {floatPlanId:trip,status:payload.status,
            operationId:payload.webSubmissionId, webSubmissionId:payload.webSubmissionId, expectedRevision:state.revision,
            disclosureVersion:state.disclosureVersion, purpose:'manual',publishAccepted:true});
          intent = answer.publicationIntent;
          if (!intent) throw new Error('Missing publication acknowledgement');
        }
        await acquire(payload,intent);
      } catch (error) {
        busy = false; fallback = payload; retryAction = () => start(payload); controls();
        hooks.feedback('GPS sharing could not be confirmed. Retry or send this check-in without sharing.', 'is-error');
      }
    }
    function checkin(url, payload) {
      if (saved || busy) { lockButtons(); return; }
      draft = {...payload,webSubmissionId:uuid()};
      if (preference) {
        fallback = draft; controls();
        hooks.feedback('Your sharing change is unconfirmed. You can send this safety check-in without sharing a location.', 'is-error');
        return;
      }
      start(draft);
    }
    active = {panel,refresh}; refresh();
    if (saved && saved.id) pending(); else controls();
    return {checkin};
  }
  window.FPWActiveCruiseGps = {bind};
})();
