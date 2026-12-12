(function () {
  'use strict';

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
    const trip = Number(panel.dataset.trip);
    if (!trip) return null;
    const storageKey = 'fpw.web.checkin.' + panel.dataset.captain + '.' + trip;
    const buttons = panel.querySelectorAll('[data-ac-v2-action]');
    let saved, immutable, busy = false;
    try { saved = JSON.parse(sessionStorage.getItem(storageKey)); } catch (error) { /* Storage may be unavailable. */ }
    if (!saved && history.state) saved = history.state[storageKey];

    function remember(record) {
      try {
        if (record) sessionStorage.setItem(storageKey, JSON.stringify(record));
        else sessionStorage.removeItem(storageKey);
      } catch (error) { /* History retains the operation ID when tab storage is restricted. */ }
      try {
        const entry = {...history.state};
        if (record) entry[storageKey] = {id:record.id,status:record.status,hadGps:record.hadGps,expectedResumeLocal:record.expectedResumeLocal};
        else delete entry[storageKey];
        history.replaceState(entry, '');
      } catch (error) { /* The immutable live copy can still be retried. */ }
    }

    async function persist(payload) {
      immutable = JSON.stringify(payload);
      saved = {id:payload.webSubmissionId, status:payload.status, hadGps:Boolean(payload.location), expectedResumeLocal:payload.expectedResumeLocal};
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
      saved = null;
      immutable = null;
    }

    async function previousPayload() {
      if (!immutable && saved.sealed) {
        try {
          const bytes = await crypto.subtle.decrypt(
            {name:'AES-GCM', iv:decode(saved.iv)}, await tabKey(), decode(saved.sealed)
          );
          immutable = new TextDecoder().decode(bytes);
        } catch (error) { /* A changed browser session can still look up its server receipt. */ }
      }
      return immutable ? JSON.parse(immutable) : null;
    }

    async function checkin(endpoint, payload) {
      if (busy) return;
      busy = true;
      try {
        let submission = null;
        const reportedAtUtc = new Date().toISOString();
        if (saved) {
          // A previous POST may have committed even when the browser lost its response.
          // Read its receipt before starting another operation, including after a reload.
          const sameStatus = saved.status === payload.status && saved.expectedResumeLocal === payload.expectedResumeLocal;
          let receipt;
          try {
            receipt = await request(endpoint, {floatPlanId:trip, webSubmissionId:saved.id, reconcileOnly:true});
          } catch (error) {
            if (!error.result || error.result.ERROR !== 'WEB_CHECKIN_NOT_RECEIVED') throw error;
          }
          if (receipt) {
            const prior = {status:saved.status};
            if (saved.hadGps) prior.location = true;
            clearSaved();
            if (sameStatus) {
              await hooks.completed(receipt.MESSAGE || 'Check-in recorded.', prior);
              return;
            }
          } else if (sameStatus) {
            submission = await previousPayload();
            if (!submission) {
              clearSaved();
              hooks.feedback('The original check-in could not be recovered from this tab. Select the status to send a new check-in.', 'is-error');
              return;
            }
          }
        }
        if (!submission) {
          hooks.feedback('Requesting GPS for this check-in...', '');
          const location = await hooks.capture().catch(() => null);
          if (!panel.isConnected) return;
          submission = {...payload, webSubmissionId:uuid(), offlineCreatedAtUtc:reportedAtUtc};
          if (location) submission.location = location;
          else delete submission.location;
        }
        hooks.feedback(submission.location ? 'GPS captured with check-in. Submitting check-in...' :
          'GPS unavailable; submitting check-in without location.', '');
        await persist(submission);
        if (!panel.isConnected) return;
        const result = await request(endpoint, submission);
        clearSaved();
        await hooks.completed(result.MESSAGE || result.message || 'Check-in recorded.', submission);
      } catch (error) {
        const reply = error.result || {};
        if (reply.recorded === false && reply.ERROR !== 'SUBMISSION_UNAVAILABLE') clearSaved();
        hooks.feedback(reply.MESSAGE || reply.message || reply.ERROR ||
          'Check-in delivery has not yet been confirmed. Select the status again to retry.', 'is-error');
      } finally {
        busy = false;
        hooks.restore(buttons);
      }
    }

    return {checkin};
  }
  window.FPWActiveCruiseGps = {bind};
})();
