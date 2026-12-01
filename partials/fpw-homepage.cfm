<cfprocessingdirective pageencoding="utf-8">
<cfscript>
homeArt = landingBasePath & "/assets/images/home/redesign";
homeMap = homeArt & "/maps/fpw-anclote-key-map-hd";
homeCreateUrl = landingBasePath & (topNavIsLoggedIn ? "/app/dashboard.cfm?recoveryAction=plans" : "/app/join.cfm");
homePlannerUrl = landingBasePath & "/app/dashboard.cfm?recoveryAction=planner";
homeTripAmount = trim(toString(application.oneTripDisplayAmount ?: ""));
homeTripAvailable = (application.oneTripCheckoutAvailable ?: false) AND len(homeTripAmount);

// Each responsive illustration uses its own crop from the approved board.
function fpwHomePicture(required string folder, required string name, string alt="") {
  var prefix = encodeForHTMLAttribute(request.fpwBase & "/assets/images/home/redesign/" & arguments.folder & "/" & arguments.name);
  return '<picture><source media="(max-width: 1040px)" srcset="' & prefix & '-mobile.png">'
    & '<img src="' & prefix & '-desktop.png" alt="' & encodeForHTMLAttribute(arguments.alt) & '"></picture>';
}

homeBenefits = [
  {icon="benefit-location", title="See the planned route", body="Stops, destinations and expected timing."},
  {icon="benefit-gps", title="Follow shared GPS positions", body="Optional automatic tracking from the companion app."},
  {icon="benefit-check-in", title="Review check-in status", body="See the latest check-in and when another is expected."}
];
homeSteps = [
  {title="Prepare your float plan", desktop="Save your boat, people, route and expected return.", mobile="Save boat, people, route and expected return."},
  {title="Share and head out", desktop="Send your plan and enable optional GPS tracking.", mobile="Send your plan. Enable optional GPS tracking."},
  {title="Check in and close your trip", desktop="Report changes and let your contact know you’re back.", mobile="Report changes and confirm your return."}
];
homeOutings = [
  {image="fishing", title="Fishing & solo outings", desktop="Share your plan and give someone a clear picture of your trip.", mobile="Give someone a clear picture of your trip."},
  {image="sandbar", title="Sandbar & day trips", desktop="Let someone ashore follow your route and progress while you enjoy the day.", mobile="Keep someone ashore informed while you enjoy the day."},
  {image="coastal-cruising", title="Weekend & coastal cruising", desktop="Keep your plan and check-ins shared for longer outings and coastal exploring.", mobile="Share your plan and check-ins for longer outings."}
];
</cfscript>
<cfoutput>
<main class="home-main" id="fpwConversionLanding">
  <section class="home-hero" aria-labelledby="fpwHeroTitle">
    <div class="home-frame">
      <div class="home-hero-copy">
        <p class="home-eyebrow">Don't Get Caught in a Storm without a Float Plan</p>
        <h1 id="fpwHeroTitle">If you’re late <br class="home-mobile">getting back, <br>would someone <br class="home-mobile">even know <br><span class="fpw-hero-headline-highlight">you’re missing?</span></h1>
        <p class="home-hero-intro">Share your float plan with someone you trust. Let them follow <br class="home-desktop">your planned route and latest shared GPS position, with notices <br class="home-desktop">when a scheduled check-in remains missed.</p>
        <div class="home-hero-actions">
          <a class="home-button" href="#homeCreateUrl#" data-fpw-track="homepage_hero_primary_cta_click" data-fpw-track-label="Create My Free Float Plan" data-fpw-track-section="hero">Create My Free Float Plan</a>
          <a class="home-button home-button-outline" href="##fpwProductPreview" data-fpw-track="homepage_hero_secondary_cta_click" data-fpw-track-label="See What They Receive" data-fpw-track-section="hero">See What They Receive</a>
        </div>
        <p class="home-hero-offer">Free to start. Your first Premium trip is included.</p>
      </div>
      <aside class="home-hero-card home-desktop" aria-label="Example trip underway">
        <h2>Saturday at Anclote Key</h2>
        <div class="home-hero-data">
          <div>
            <span class="home-status"><img src="#homeArt#/icons/hero-underway-boat-desktop.png" alt=""> Underway</span>
            <dl class="home-hero-readings">
              <div><dt><img src="#homeArt#/icons/hero-location-desktop.png" alt="">Latest GPS update</dt><dd>10:42 AM</dd></div>
              <div><dt><img src="#homeArt#/icons/hero-check-in-desktop.png" alt="">Next <span class="home-nowrap">check-in</span></dt><dd>12:00 PM</dd></div>
            </dl>
          </div>
          <picture>
            <source type="image/webp" srcset="#homeMap#.webp">
            <img class="home-hero-map" src="#homeMap#.png" width="1672" height="941" alt="Planned route and reported GPS trail between Tarpon Springs and Anclote Key.">
          </picture>
        </div>
        <p class="home-legend"><span>Planned route</span><span>Reported GPS trail</span></p>
      </aside>
    </div>
  </section>

  <aside class="home-coast" aria-label="U.S. Coast Guard float plan guidance">
    <div class="home-frame">
      <strong class="home-desktop">The U.S. Coast Guard recommends leaving a float plan before every trip.</strong>
      <a class="home-desktop" href="#landingBasePath#/why-use-a-float-plan/">Why a float plan matters <span aria-hidden="true">→</span></a>
      <a class="home-mobile" href="#landingBasePath#/why-use-a-float-plan/">The U.S. Coast Guard recommends leaving a float plan before every trip.</a>
    </div>
  </aside>

  <section class="home-shore home-paper" id="fpwFeatures" aria-labelledby="fpwProductPreview">
    <div class="home-frame">
      <header class="home-shore-title">
        <p class="home-eyebrow">SOMEONE ASHORE SHOULD HAVE THE DETAILS</p>
        <h2 id="fpwProductPreview" tabindex="-1">Your plan. Your progress. <br class="home-mobile">One private link.</h2>
      </header>
      <article class="home-trip" aria-labelledby="home-trip-name">
        <header class="home-trip-bar">
          <a href="#landingBasePath#/" aria-label="FloatPlanWizard home">
            <svg class="home-trip-compass" width="27" height="27" viewBox="0 0 27 27" aria-hidden="true" focusable="false">
              <ellipse cx="13.2" cy="13.4" rx="7.8" ry="7.9" fill="none" stroke="currentColor" stroke-width="1.25"/>
              <path fill="currentColor" d="M13.2 0 14.8 11.9 27 13.4 15.2 14.9 13.2 27 12.1 14.9 0 13.7 11.9 11.7Z"/>
            </svg>
            <span>FloatPlanWizard</span>
          </a>
          <span class="home-trip-bar-title home-desktop">Trip Page</span><span class="home-example">Example trip</span>
        </header>
        <div class="home-trip-body">
          <h3 id="home-trip-name">Saturday at Anclote Key</h3>
          <div class="home-trip-map">
            <picture>
              <source type="image/webp" srcset="#homeMap#.webp">
              <img src="#homeMap#.png" width="1672" height="941" alt="Anclote Key and Tarpon Springs with the planned route, shared GPS trail and last shared position.">
            </picture>
          </div>
          <dl class="home-trip-readings">
            <div><dt>#fpwHomePicture("icons", "shore-location")#<span class="home-desktop">Last position shared</span><span class="home-mobile">Last shared</span></dt><dd>10:42 AM</dd></div>
            <div><dt>#fpwHomePicture("icons", "shore-return")#Expected return</dt><dd>3:30 PM</dd></div>
            <div><dt>#fpwHomePicture("icons", "shore-check-in")#Next <span class="home-nowrap">check-in</span></dt><dd>12:00 PM</dd></div>
          </dl>
          <p class="home-legend home-shore-legend"><span>Planned route</span><span>Shared GPS positions</span></p>
        </div>
      </article>
      <div class="home-benefits">
        <ul>
          <cfloop array="#homeBenefits#" item="homeBenefit">
            <li><div class="home-benefit-icon">#fpwHomePicture("icons", homeBenefit.icon)#</div><div><h3>#encodeForHTML(homeBenefit.title)#</h3><p>#encodeForHTML(homeBenefit.body)#</p></div></li>
          </cfloop>
        </ul>
        <p class="home-account-note"><span class="home-desktop">Your shore contact opens the link without an FPW account.</span><span class="home-mobile">No FPW account needed for your shore contact.</span></p>
      </div>
    </div>
  </section>

  <section class="home-routine" id="fpwHowItWorks" aria-labelledby="fpwHowTitle">
    <div class="home-frame">
      <h2 id="fpwHowTitle">Make it part of leaving the dock.</h2>
      <ol><cfloop from="1" to="#arrayLen(homeSteps)#" index="homeStepIndex">
        <cfset homeStep = homeSteps[homeStepIndex]>
        <li><span aria-hidden="true" class="home-number">#homeStepIndex#</span><div><h3>#encodeForHTML(homeStep.title)#</h3><p><span class="home-desktop">#encodeForHTML(homeStep.desktop)#</span><span class="home-mobile">#encodeForHTML(homeStep.mobile)#</span></p></div></li>
      </cfloop></ol>
      <p class="home-reuse home-desktop">Save your details once. Reuse them on your next outing.</p>
    </div>
  </section>

  <section class="home-monitor" aria-labelledby="home-monitor-title">
    <div class="home-frame">
      <div class="home-monitor-copy">
        <h2 id="home-monitor-title">A missed check-in shouldn’t go unnoticed.</h2>
        <p>FPW monitors your check-in schedule and can notify your <br class="home-desktop">selected contacts when a missed check-in remains unresolved.</p>
      </div>
      <div class="home-monitor-flow">
        <ol>
          <li>#fpwHomePicture("icons", "monitor-schedule")#<span>Scheduled check-in</span></li>
          <li>#fpwHomePicture("icons", "monitor-reminder")#<span>Captain reminder</span></li>
          <li>#fpwHomePicture("icons", "monitor-contact")#<span>Contact notice</span></li>
        </ol>
        <p class="home-monitor-note">Automatic GPS updates and safety check-ins serve different purposes.</p>
      </div>
      <p class="home-monitor-fine"><span class="home-desktop">Automated check-in monitoring. </span>Your shore contact follows the agreed response. <br class="home-mobile">FPW does not dispatch emergency assistance.</p>
    </div>
  </section>

  <section class="home-outings home-paper" aria-labelledby="fpwUseTitle">
    <div class="home-frame">
      <h2 id="fpwUseTitle">For the trips you actually take.</h2>
      <div class="home-outing-list">
        <cfloop array="#homeOutings#" item="homeOuting">
          <article>#fpwHomePicture("photos", homeOuting.image)#<div><h3>#encodeForHTML(homeOuting.title)#</h3><p><span class="home-desktop">#encodeForHTML(homeOuting.desktop)#</span><span class="home-mobile">#encodeForHTML(homeOuting.mobile)#</span></p></div></article>
        </cfloop>
      </div>
      <a class="home-button" href="#homePlannerUrl#">Prepare Your Next Trip <span aria-hidden="true">→</span></a>
    </div>
  </section>

  <section class="fpw-home-guides" id="fpwHomeGuides" aria-labelledby="fpwHomeGuidesTitle">
    <div class="fpw-container">
      <div class="fpw-home-discovery-heading">
        <p class="fpw-home-discovery-eyebrow">Explore the Waterways</p>
        <h2 id="fpwHomeGuidesTitle">Plan Your Next Boating Adventure</h2>
        <p class="fpw-home-discovery-intro">Discover cruising destinations, detailed itineraries, route timing, fuel planning, and float plan guidance for popular waterways. Get inspired, plan with confidence, and make the most of your time on the water.</p>
      </div>
      <div class="fpw-home-guide-grid">
        <article class="fpw-home-guide-card" aria-labelledby="fpwHomeChesapeakeTitle">
          <img class="fpw-home-guide-photo" src="#landingBasePath#/assets/images/home/chesapeake-bay-guide.webp" width="739" height="419" alt="Illustrative scene of a lighthouse and sailboat at sunset" loading="lazy" decoding="async">
          <div class="fpw-home-guide-copy">
            <h3 id="fpwHomeChesapeakeTitle">Chesapeake Bay Cruising Guide</h3>
            <p>Explore destinations, illustrative itineraries, fuel estimates, and travel-time planning for a Chesapeake Bay cruise.</p>
            <a class="fpw-btn fpw-btn-primary" href="#landingBasePath#/boating-guides/chesapeake-bay/">Explore Chesapeake <span aria-hidden="true">&rarr;</span></a>
          </div>
        </article>
        <article class="fpw-home-guide-card" aria-labelledby="fpwHomeGreatLoopTitle">
          <img class="fpw-home-guide-photo" src="#landingBasePath#/assets/images/home/great-loop-guide.webp" width="732" height="419" alt="Illustrative scene of a cruising boat on a tree-lined waterway" loading="lazy" decoding="async">
          <div class="fpw-home-guide-copy">
            <h3 id="fpwHomeGreatLoopTitle">Great Loop Planning Guide</h3>
            <p>Plan Great Loop legs with mileage, locks, bridges, fuel, and timing references, then review your route in FPW.</p>
            <a class="fpw-btn fpw-btn-primary" href="#landingBasePath#/great-loop/trip-planning/">Explore the Great Loop <span aria-hidden="true">&rarr;</span></a>
          </div>
        </article>
        <article class="fpw-home-guide-card" aria-labelledby="fpwHomeBahamasTitle">
          <img class="fpw-home-guide-photo" src="#landingBasePath#/assets/images/boating-guides/cruising-guides/04-bahamas-card.jpg" width="479" height="206" alt="Cruising yacht in turquoise Bahamas waters" loading="lazy" decoding="async">
          <div class="fpw-home-guide-copy">
            <h3 id="fpwHomeBahamasTitle">Bahamas Cruising Guide</h3>
            <p>Plan Gulf Stream crossings, island stops, fuel, weather windows, and Bahamas cruising routes.</p>
            <a class="fpw-btn fpw-btn-primary" href="#landingBasePath#/boating-guides/bahamas/">Explore the Bahamas <span aria-hidden="true">&rarr;</span></a>
          </div>
        </article>
      </div>
    </div>
  </section>

  <section class="home-founder" id="origin-story" aria-labelledby="fpwOriginStoryTitle">
    <div class="home-frame">
      #fpwHomePicture("photos", "founder-dock", "A center-console boat tied up at a palm-lined dock.")#
      <div><p class="home-eyebrow">BUILT FROM EXPERIENCE</p>
        <h2 id="fpwOriginStoryTitle">Built by a boater who <br class="home-mobile">wanted someone to <br class="home-mobile">know the plan.</h2>
        <p>After more than 55 years on the water, <br class="home-mobile">Larry built FloatPlanWizard to make <br class="home-mobile">preparing <br class="home-desktop">and sharing a float plan part of <br class="home-mobile">an ordinary boating day.</p>
        <p class="home-signature">Larry W. · Founder &amp; solo boater</p>
      </div>
    </div>
  </section>

  <section class="home-pricing home-paper" id="fpwPricing" aria-labelledby="fpwPricingTitle">
    <div class="home-frame">
      <h2 id="fpwPricingTitle">Start free. Take your first Premium trip on us.</h2>
      <p class="home-pricing-intro">Free planning and Basic float-plan sending. Your first complete Premium trip is included.</p>
      <div class="home-price-list">
        <article><h3>Free</h3><p class="home-price">$0</p><p>Planning &amp; Basic sending</p>
          <a class="home-button" href="#homeCreateUrl#" data-fpw-track="homepage_pricing_cta_click" data-fpw-track-label="Start Free" data-fpw-track-plan="Free Membership" data-fpw-track-section="pricing">Start Free</a>
        </article>
        <article><h3>One Trip</h3><p class="home-price"><cfif len(homeTripAmount)>#encodeForHTML(homeTripAmount)#<cfelse>Unavailable</cfif></p>
          <p><span class="home-desktop">One complete Premium trip<br>No subscription</span><span class="home-mobile">One complete Premium trip.<br>No subscription.</span></p>
          <button class="home-button" type="button" data-pricing-checkout="one_trip" data-pricing-source="homepage" data-fpw-track="homepage_pricing_cta_click" data-fpw-track-label="Buy One Trip" data-fpw-track-plan="Buy One Trip" data-fpw-track-section="pricing"<cfif NOT homeTripAvailable> disabled aria-disabled="true"</cfif>>Buy One Trip</button>
        </article>
        <article><h3>Monthly</h3><p class="home-price">$9.99 <span>/ month</span></p><p>Premium for frequent outings</p>
          <button class="home-button" type="button" data-pricing-checkout="monthly" data-pricing-source="homepage" data-fpw-track="homepage_pricing_cta_click" data-fpw-track-label="Choose Monthly" data-fpw-track-plan="Premium Monthly" data-fpw-track-section="pricing">Choose Monthly</button>
        </article>
        <article class="home-annual"><h3>Annual</h3><span class="home-badge">Best value</span><p class="home-price">$89 <span>/ year</span></p><p>Premium throughout the year</p>
          <button class="home-button" type="button" data-pricing-checkout="yearly" data-pricing-source="homepage" data-fpw-track="homepage_pricing_cta_click" data-fpw-track-label="Choose Annual" data-fpw-track-plan="Premium Annual" data-fpw-track-section="pricing">Choose Annual</button>
        </article>
      </div>
      <p class="home-premium-note"><span class="home-desktop">Premium: private Trip Page · optional GPS tracking · Active Cruise · check-in monitoring · PDF/email</span><span class="home-mobile">Premium includes private Trip Page, optional GPS tracking, Active Cruise, check-in monitoring and PDF/email.</span></p>
    </div>
  </section>

  <section class="home-close" aria-labelledby="fpwFinalTitle">
    <div class="home-frame"><h2 id="fpwFinalTitle">Before you leave the dock, leave someone the plan.</h2>
      <a class="home-button" href="#homeCreateUrl#" data-fpw-track="homepage_final_cta_click" data-fpw-track-label="Create My Free Float Plan" data-fpw-track-section="final_cta">Create My Free Float Plan</a>
    </div>
  </section>
</main>
</cfoutput>
