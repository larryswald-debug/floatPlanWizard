<cfprocessingdirective pageencoding="utf-8">
<cfinclude template="../includes/require_auth.cfm">
<cfset request.fpwAuthAccountHandoff = request.fpwAuthHandoff>
<cfset accountCompanionDevSite = (
  structKeyExists(application, "env")
  AND listFindNoCase("dev,development,local", trim(toString(application.env))) GT 0
)>
<cfset accountCreditModelEnabled = (
  structKeyExists(application, "premiumSendCreditModelEnabled")
  AND listFindNoCase("1,true,yes,on", lCase(trim(toString(application.premiumSendCreditModelEnabled)))) GT 0
)>
<cfset accountOneTripCheckoutAvailable = (
  structKeyExists(application, "oneTripCheckoutAvailable")
  AND listFindNoCase("1,true,yes,on", lCase(trim(toString(application.oneTripCheckoutAvailable)))) GT 0
)>
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>Account Settings</title>
  <meta name="viewport" content="width=device-width, initial-scale=1">

  <script>
    (function () {
      if (typeof URLSearchParams === "undefined" || !window.history || typeof window.history.replaceState !== "function") return;
      var params = new URLSearchParams(window.location.search || "");
      var state = String(params.get("stripe_checkout") || params.get("stripe") || params.get("checkout") || "").trim().toLowerCase();
      var product = String(params.get("fpw_checkout") || "").trim().toLowerCase();
      var rawNonce = String(params.get("fpw_return") || "").trim().toLowerCase();
      var rawPlanId = String(params.get("floatPlanId") || "").trim();
      var hasCheckoutReturn = state === "success" || state === "cancel" || product === "one_trip" || rawNonce.length > 0;
      var planId = /^[0-9]+$/.test(rawPlanId) ? (parseInt(rawPlanId, 10) || 0) : 0;

      if (!hasCheckoutReturn) return;

      window.FPW_ONE_TRIP_CHECKOUT_RETURN = {
        success: state === "success",
        cancelled: state === "cancel",
        oneTrip: product === "one_trip",
        floatPlanId: planId,
        returnNonce: /^[a-f0-9]{64}$/.test(rawNonce) ? rawNonce : ""
      };

      ["stripe", "stripe_checkout", "checkout", "fpw_checkout", "floatPlanId", "fpw_return"].forEach(function (key) {
        params.delete(key);
      });
      var query = params.toString();
      window.history.replaceState(
        window.history.state,
        document.title,
        window.location.pathname + (query ? "?" + query : "") + (window.location.hash || "")
      );
    })();
  </script>
  <cfinclude template="../includes/header_styles.cfm">
  <link rel="stylesheet" href="<cfoutput>#request.fpwBase#</cfoutput>/assets/css/dashboard-console.css?v=20260526-cache-bump">
  <link rel="stylesheet" href="<cfoutput>#request.fpwBase#</cfoutput>/assets/css/account.css?v=20260526-cache-bump">
</head>

<body class="dashboard-body account-body" data-auth-handoff="<cfoutput>#encodeForHTMLAttribute(serializeJSON(request.fpwAuthAccountHandoff))#</cfoutput>" data-premium-send-credit-model="<cfoutput>#accountCreditModelEnabled ? 'true' : 'false'#</cfoutput>">

<cfset request.fpwTopNavActive = "account">
<cfinclude template="../includes/top_nav.cfm">

<div class="account-main fpw-layout-rail pb-5">
  <div class="row g-4">
    <div class="col-12 col-lg-7">

      <div class="card shadow-sm mb-4">
        <div class="card-body">
          <div class="d-flex justify-content-between align-items-center mb-3">
            <h1 class="h4 mb-0">Profile</h1>
            <button class="btn btn-outline-primary btn-sm" id="refreshProfileBtn" type="button">Refresh</button>
          </div>

          <dl class="row small text-muted mb-4">
            <dt class="col-sm-4">Email</dt>
            <dd class="col-sm-8" id="emailDisplay">Loading…</dd>
            <dt class="col-sm-4">Last Login</dt>
            <dd class="col-sm-8" id="lastLogin">—</dd>
            <dt class="col-sm-4">Last Update</dt>
            <dd class="col-sm-8" id="lastUpdate">—</dd>
          </dl>

          <form id="profileForm" novalidate>
            <div class="row g-3">
              <div class="col-md-6">
                <label for="fName" class="form-label">First Name</label>
                <input type="text" class="form-control" id="fName" autocomplete="given-name">
              </div>
              <div class="col-md-6">
                <label for="lName" class="form-label">Last Name</label>
                <input type="text" class="form-control" id="lName" autocomplete="family-name">
              </div>
              <div class="col-12">
                <label for="mobilePhone" class="form-label">Mobile Phone</label>
                <input type="tel" class="form-control" id="mobilePhone" inputmode="tel" autocomplete="tel" aria-describedby="mobilePhoneError">
                <div class="invalid-feedback" id="mobilePhoneError">Please enter a valid US phone number or leave the phone field blank.</div>
              </div>
            </div>

            <div class="mt-4">
              <button class="btn btn-primary" type="submit" id="saveProfileBtn">Save Profile</button>
            </div>
          </form>
        </div>
      </div>

      <section class="card shadow-sm mb-4" id="email-preferences" aria-labelledby="emailPreferencesHeading">
        <div class="card-body">
          <h2 class="h5 mb-3" id="emailPreferencesHeading">Email Preferences</h2>
          <form id="emailPreferencesForm">
            <label for="optionalEmailsEnabled" class="form-label fw-semibold">Optional Emails</label>
            <p class="small text-muted" id="optionalEmailsDescription">Control non-essential FloatPlanWizard emails such as recovery, engagement, referral, or promotional messages. Important account, trip, safety, monitoring, and requested service emails are not affected.</p>
            <div class="d-flex flex-wrap align-items-center gap-3">
              <select class="form-select w-auto" id="optionalEmailsEnabled" aria-describedby="optionalEmailsDescription emailPreferencesStatus" disabled>
                <option value="" disabled selected>Loading…</option>
                <option value="on">ON</option>
                <option value="off">OFF</option>
              </select>
              <button class="btn btn-primary" type="submit" id="saveEmailPreferencesBtn" disabled>Save Preferences</button>
            </div>
            <p class="small mt-3 mb-0" id="emailPreferencesStatus" role="status" aria-live="polite">Loading email preferences…</p>
          </form>
        </div>
      </section>

      <div class="card shadow-sm">
        <div class="card-body">
          <h2 class="h5 mb-3">Home Port</h2>
          <form id="homePortForm" novalidate>
            <div class="mb-3">
              <label for="homeAddress" class="form-label">Street Address</label>
              <input type="text" class="form-control" id="homeAddress" autocomplete="street-address">
            </div>
            <div class="row g-3">
              <div class="col-md-6">
                <label for="homeCity" class="form-label">City</label>
                <input type="text" class="form-control" id="homeCity" autocomplete="address-level2">
              </div>
              <div class="col-md-3">
                <label for="homeState" class="form-label">State</label>
                <input type="text" class="form-control" id="homeState" maxlength="2" autocomplete="address-level1">
              </div>
              <div class="col-md-3">
                <label for="homeZip" class="form-label">ZIP</label>
                <input type="text" class="form-control" id="homeZip" autocomplete="postal-code">
              </div>
            </div>
            <div class="row g-3 mt-1">
              <div class="col-md-6">
                <label for="homePhone" class="form-label">Phone</label>
                <input type="tel" class="form-control" id="homePhone" inputmode="tel" autocomplete="tel" aria-describedby="homePhoneError">
                <div class="invalid-feedback" id="homePhoneError">Please enter a valid US phone number or leave the phone field blank.</div>
              </div>
              <div class="col-md-3">
                <label for="homeLat" class="form-label">Latitude</label>
                <input type="text" class="form-control" id="homeLat" inputmode="decimal">
              </div>
              <div class="col-md-3">
                <label for="homeLng" class="form-label">Longitude</label>
                <input type="text" class="form-control" id="homeLng" inputmode="decimal">
              </div>
            </div>
            <div class="mt-4">
              <button class="btn btn-outline-primary" type="submit" id="saveHomePortBtn">Save Home Port</button>
            </div>
          </form>
        </div>
      </div>

    </div>

    <div class="col-12 col-lg-5">
      <div class="card shadow-sm mb-4" id="membershipBillingCard">
        <div class="card-body">
          <div class="d-flex flex-wrap justify-content-between align-items-start gap-3 mb-3">
            <div>
              <h2 class="h5 mb-1">Membership &amp; Billing</h2>
              <p class="small text-muted mb-0" id="membershipBillingSummary">Checking membership status...</p>
            </div>
            <span class="membership-status-badge" id="membershipBillingStatus">Loading</span>
          </div>

          <cfif accountCreditModelEnabled>
            <dl class="row small text-muted mb-3" id="membershipAccessDetails">
              <dt class="col-sm-6">Planning tools</dt>
              <dd class="col-sm-6" id="membershipPlanningAccess">Loading...</dd>
              <dt class="col-sm-6">Basic sending</dt>
              <dd class="col-sm-6" id="membershipBasicSendAccess">Loading...</dd>
              <dt class="col-sm-6">Premium Send Credits</dt>
              <dd class="col-sm-6" id="membershipCreditCount">Loading...</dd>
              <dt class="col-sm-6">Exact active trip</dt>
              <dd class="col-sm-6" id="membershipExactTripAccess">Loading...</dd>
            </dl>

            <div class="membership-billing-actions d-none" id="membershipUpgradeActions">
              <button class="btn btn-primary btn-sm" type="button" data-membership-upgrade="one_trip" data-config-disabled="<cfoutput>#accountOneTripCheckoutAvailable ? 'false' : 'true'#</cfoutput>"<cfif NOT accountOneTripCheckoutAvailable> disabled aria-disabled="true"</cfif>><cfif accountOneTripCheckoutAvailable>Buy One Trip<cfelse>Buy One Trip Unavailable</cfif></button>
              <button class="btn btn-outline-primary btn-sm" type="button" data-membership-upgrade="monthly">Monthly Membership</button>
              <button class="btn btn-outline-primary btn-sm" type="button" data-membership-upgrade="yearly">Annual Membership</button>
            </div>
          <cfelse>
            <div class="membership-billing-actions d-none" id="membershipUpgradeActions">
              <button class="btn btn-primary btn-sm" type="button" data-membership-upgrade="monthly">Upgrade Monthly</button>
              <button class="btn btn-outline-primary btn-sm" type="button" data-membership-upgrade="yearly">Upgrade Yearly</button>
            </div>
          </cfif>

          <div class="membership-billing-actions d-none" id="membershipPortalActions">
            <button class="btn btn-primary btn-sm" type="button" id="membershipManageBillingBtn">Manage Billing</button>
          </div>

          <p class="small text-muted mt-3 mb-0" id="membershipBillingMessage" aria-live="polite"></p>

          <div class="membership-promo-panel mt-4" id="membershipPromoPanel">
            <h3 class="h6 mb-1"><cfif accountCreditModelEnabled>Redeem Founder or Promotional Code<cfelse>Redeem Launch or Founder Code</cfif></h3>
            <p class="small text-muted mb-3"><cfif accountCreditModelEnabled>Enter an eligible Founder or promotional code. Existing trial and promotional access remains supported.<cfelse>Enter a Launch or Founder code. Promo codes opens a secure Stripe Checkout, and no credit card is required to start.</cfif></p>
            <form id="promoCodeForm" novalidate>
              <label class="visually-hidden" for="promoCodeInput"><cfif accountCreditModelEnabled>Founder or promotional code<cfelse>Launch or Founder code</cfif></label>
              <div class="membership-promo-input-group">
                <input type="text" class="form-control" id="promoCodeInput" autocomplete="off" autocapitalize="characters" spellcheck="false" placeholder="Enter code">
                <button class="btn btn-outline-primary btn-sm" id="promoCodeRedeemBtn" type="submit">Redeem Code</button>
              </div>
            </form>
            <p class="small text-muted mt-2 mb-0" id="promoCodeMessage" aria-live="polite"></p>
          </div>
        </div>
      </div>

      <div class="card shadow-sm">
        <div class="card-body">
          <h2 class="h5 mb-3">Change Password</h2>
          <form id="passwordForm" novalidate>
            <div class="mb-3">
              <label for="currentPassword" class="form-label">Current Password</label>
              <input type="password" class="form-control" id="currentPassword" autocomplete="current-password" required>
            </div>
            <div class="mb-3">
              <label for="newPassword" class="form-label">New Password</label>
              <input type="password" class="form-control" id="newPassword" autocomplete="new-password" required>
            </div>
            <div class="mb-4">
              <label for="confirmPassword" class="form-label">Confirm New Password</label>
              <input type="password" class="form-control" id="confirmPassword" autocomplete="new-password" required>
            </div>
            <button class="btn btn-primary w-100" type="submit" id="changePwBtn">Change Password</button>
          </form>
        </div>
      </div>
    </div>

    <cfif fpwRequireAuthUserId EQ 1 OR (accountCompanionDevSite AND fpwRequireAuthUserId GT 0)
      OR (fpwRequireAuthUserId EQ 56 AND compareNoCase(trim(session.user.email ?: ""), "appleTester@floatplanwizard.com") EQ 0)>
    <div class="col-12">
      <div class="card shadow-sm" id="companionDevicesCard">
        <div class="card-body">
          <div class="d-flex flex-wrap justify-content-between align-items-start gap-3 mb-3">
            <div>
              <h2 class="h5 mb-1">Companion Devices<cfif NOT accountCompanionDevSite> (coming soon)</cfif></h2>
              <p class="small text-muted mb-0">Pair and manage devices that can use the FPW Companion App.</p>
            </div>
            <div class="d-flex flex-wrap gap-2">
              <button class="btn btn-outline-primary btn-sm" id="refreshCompanionDevicesBtn" type="button">Refresh</button>
              <button class="btn btn-primary btn-sm" id="companionPairBtn" type="button">Pair Companion App</button>
            </div>
          </div>

          <div class="companion-safety-note mb-4" role="note">
            <p class="mb-1">Only pair devices you control. The Companion App can submit trip check-ins for your active float plan.</p>
            <p class="mb-1">Pairing codes are single-use and expire in 10 minutes. Do not share a pairing code with anyone.</p>
            <p class="mb-1">If a phone is lost, stolen, replaced, or no longer yours, revoke it immediately.</p>
            <p class="mb-0">Bearer tokens are never shown here.</p>
          </div>

          <div id="companionPairingPanel" class="companion-pairing-panel d-none mb-4" aria-live="polite">
            <div class="d-flex flex-wrap justify-content-between align-items-center gap-3">
              <div>
                <div class="small text-muted mb-1">Manual pairing code</div>
                <div class="companion-pairing-code" id="companionPairingCode">----</div>
              </div>
              <button class="btn btn-outline-primary btn-sm" id="copyCompanionPairingCodeBtn" type="button">Copy Code</button>
            </div>
            <div class="small text-muted mt-3" id="companionPairingExpires">Expires at --</div>
            <p class="small text-muted mb-0 mt-2" id="companionPairingMessage">
              Enter this code in the Companion App. QR pairing can be added later, but is not enabled in this phase.
            </p>
          </div>

          <div id="companionDevicesStatus" class="small text-muted mb-3" aria-live="polite">Loading companion devices...</div>
          <div id="companionDevicesEmpty" class="companion-empty-state d-none">No companion devices are paired yet.</div>
          <div id="companionDevicesList" class="companion-device-list"></div>
        </div>
      </div>
    </div>
    </cfif>
  </div>
</div>

<cfinclude template="../includes/footer.cfm">

<cfinclude template="../includes/footer_scripts.cfm">
<script src="<cfoutput>#request.fpwBase#</cfoutput>/assets/js/app/account.js?v=20261005-email-preferences"></script>

</body>
</html>
