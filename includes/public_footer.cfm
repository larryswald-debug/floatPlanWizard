<cfif NOT structKeyExists(request, "fpwBase") AND NOT isDefined("topNavBasePath")>
  <cfinclude template="fpw_base_path.cfm">
</cfif>
<cfset footerBasePath = encodeForHTMLAttribute(structKeyExists(request, "fpwBase") ? request.fpwBase : topNavBasePath)>
<cfoutput>
<link rel="stylesheet" href="#footerBasePath#/assets/css/fpw-public-footer.css">
<footer class="fpw-site-footer fpw-public-footer">
  <div class="fpw-footer__intro">
    <div class="fpw-footer__wrap">
      <p class="fpw-footer__wordmark">
        <span class="fpw-footer__monogram" aria-hidden="true">FPW</span>
        <span class="fpw-footer__name">FloatPlanWizard</span>
      </p>
      <div class="fpw-footer__description">
        <p>Boating trip planning, float plans, check-ins, and trip monitoring for recreational boaters.</p>
        <p>Built for Great Loopers, coastal cruisers, and serious recreational boaters.</p>
      </div>
    </div>
  </div>

  <nav class="fpw-footer__wrap fpw-footer__nav" aria-label="Footer">
    <section class="fpw-footer__group" aria-labelledby="fpw-footer-plan">
      <h2 id="fpw-footer-plan">Plan</h2>
      <ul>
        <li><a href="#footerBasePath#/app/dashboard.cfm" data-fpw-auth-intent="dashboard" data-fpw-auth-source-page="footer" data-fpw-auth-section="footer" data-fpw-auth-cta-type="dashboard" data-fpw-auth-label="Dashboard">Dashboard</a></li>
        <li><a href="#footerBasePath#/app/weather.cfm">Marine Weather</a></li>
        <li><a href="#footerBasePath#/boat-fuel-calculator/boat-fuel-calculator.cfm">Fuel Calculator</a></li>
      </ul>
    </section>

    <section class="fpw-footer__group" aria-labelledby="fpw-footer-safety">
      <h2 id="fpw-footer-safety">Safety</h2>
      <ul>
        <li><a href="#footerBasePath#/solo-boating-safety-guide/">Boating Safety</a></li>
        <li><a href="#footerBasePath#/why-use-a-float-plan/">Float Plan Guide</a></li>
        <li><a href="#footerBasePath#/solo-boating-safety-guide/">Solo Boating Safety Guide</a></li>
        <li><a href="#footerBasePath#/common-boating-emergencies/">Common Boating Emergencies</a></li>
        <li><a href="#footerBasePath#/shore-contact-overdue-boater/">Shore Contact / Overdue Boater Guide</a></li>
      </ul>
    </section>

    <section class="fpw-footer__group" aria-labelledby="fpw-footer-great-loop">
      <h2 id="fpw-footer-great-loop">Great Loop</h2>
      <ul>
        <li><a href="#footerBasePath#/great-loop/locks/">Great Loop Locks</a></li>
        <li><a href="#footerBasePath#/great-loop/bridges/">Great Loop Bridges</a></li>
        <li><a href="#footerBasePath#/great-loop/ports/">Great Loop Ports</a></li>
        <li><a href="#footerBasePath#/great-loop/anchorages/">Great Loop Anchorages</a></li>
      </ul>
    </section>

    <section class="fpw-footer__group" aria-labelledby="fpw-footer-account">
      <h2 id="fpw-footer-account">Account</h2>
      <ul>
        <li><a href="#footerBasePath#/app/account.cfm" data-fpw-auth-intent="account" data-fpw-auth-source-page="footer" data-fpw-auth-section="account" data-fpw-auth-cta-type="account" data-fpw-auth-label="My Account">My Account</a></li>
        <li><a href="#footerBasePath#/app/login.cfm" data-fpw-auth-intent="account" data-fpw-auth-source-page="footer" data-fpw-auth-section="account" data-fpw-auth-cta-type="account" data-fpw-auth-label="Account">Log In</a></li>
        <li><a href="#footerBasePath#/app/join.cfm" data-fpw-auth-intent="dashboard" data-fpw-auth-source-page="footer" data-fpw-auth-section="account" data-fpw-auth-cta-type="dashboard" data-fpw-auth-label="Dashboard">Join Free</a></li>
        <li><a href="#footerBasePath#/app/pricing.cfm">Memberships</a></li>
      </ul>
    </section>

    <section class="fpw-footer__group" aria-labelledby="fpw-footer-help">
      <h2 id="fpw-footer-help">Help</h2>
      <ul>
        <li><a href="#footerBasePath#/app/help.cfm">Help Center</a></li>
        <li><a href="#footerBasePath#/faq/">FAQ</a></li>
        <li><a href="#footerBasePath#/app/contact.cfm">Contact Support</a></li>
      </ul>
    </section>

    <section class="fpw-footer__group" aria-labelledby="fpw-footer-legal">
      <h2 id="fpw-footer-legal">Legal</h2>
      <ul>
        <li><a href="#footerBasePath#/about">About FPW</a></li>
        <li><a href="#footerBasePath#/terms_of_service.cfm">Terms of Service</a></li>
        <li><a href="#footerBasePath#/privacy_policy.cfm">Privacy Policy</a></li>
        <li><a href="#footerBasePath#/press.cfm">Press &amp; Media</a></li>
      </ul>
    </section>
  </nav>

  <div class="fpw-footer__wrap fpw-footer__notices">
    <div class="fpw-footer__alert" id="fpwFooterEmergencyNotice">
      <strong>Emergency notice:</strong>
      FloatPlanWizard is not a rescue, dispatch, or emergency response service.
      In an emergency, use official channels such as VHF Channel 16, DSC distress, 911, EPIRB/PLB, or local emergency services.
    </div>
    <cfif structKeyExists(request, "fpwApprovedHomepage") AND request.fpwApprovedHomepage>
      <div class="fpw-footer__home-notes">
        <p>Independent boating trip-planning service. Not affiliated with the U.S. Coast Guard.</p>
        <p class="fpw-footer__tracking-long">Tracking depends on mobile connectivity. Location accuracy, timing and notices may be delayed. Always use safe boating practices.</p>
        <p class="fpw-footer__tracking-short">Tracking depends on permissions and connectivity. Positions may be delayed.</p>
      </div>
    </cfif>
    <div class="fpw-footer__bottom">
      <span>&copy; 2026 FloatPlanWizard. All rights reserved.</span>
      <span>Now live for recreational boaters.</span>
    </div>
  </div>
</footer>
</cfoutput>
<cfinclude template="../partials/fpw-auth-modal.cfm">
