(function () {
  var shell = document.querySelector("[data-fpw-nav]");
  if (!shell || shell.getAttribute("data-fpw-nav-bound") === "true") return;
  var config = document.currentScript.dataset;
  var placements = {
    mobile: [JSON.parse(config.fpwMobilePlacement)],
    home: JSON.parse(config.fpwHomePlacement),
    inner: [JSON.parse(config.fpwInnerPlacement)]
  };
  shell.setAttribute("data-fpw-nav-bound", "true");
  var menuButton = shell.querySelector("[data-fpw-mobile-toggle]");
  var closeButton = shell.querySelector("[data-fpw-mobile-close]");
  var backdrop = shell.querySelector("[data-fpw-mobile-backdrop]");
  var navMenu = shell.querySelector("[data-fpw-nav-menu]");
  var dropdowns = Array.prototype.slice.call(shell.querySelectorAll("[data-fpw-dropdown]"));
  var logoutLinks = shell.querySelectorAll("[data-fpw-member-logout]");
  var trackedNavLinks = shell.querySelectorAll("[data-fpw-nav-track]");
  var mobileQuery = window.matchMedia("(max-width: 1040px)");
  var previousBodyOverflow = "";
  var bodyLocked = false;
  var inertElements = [];
  var measureFrame = 0;

  function isMobileNav() { return mobileQuery.matches; }
  function dropdownPanel(dropdown) { return dropdown.querySelector(".fpw-dropdown-menu"); }
  function measureMenu(dropdown) {
    var panel = dropdownPanel(dropdown);
    if (!panel || panel.hidden || isMobileNav()) return;
    panel.style.setProperty("--fpw-menu-shift", "0px");
    var bounds = panel.getBoundingClientRect();
    var shift = Math.max(0, 16 - bounds.left) - Math.max(0, bounds.right - document.documentElement.clientWidth + 16);
    panel.style.setProperty("--fpw-menu-shift", shift + "px");
    var toggleBounds = dropdown.querySelector("[data-fpw-dropdown-toggle]").getBoundingClientRect();
    panel.style.setProperty("--fpw-pointer-left", Math.max(18, Math.min(bounds.width - 18, toggleBounds.left + toggleBounds.width / 2 - bounds.left - shift)) + "px");
    var scroll = panel.querySelector(".fpw-menu-scroll");
    var style = window.getComputedStyle(panel);
    var edges = parseFloat(style.paddingTop) + parseFloat(style.paddingBottom) + 2;
    if (scroll) scroll.style.maxHeight = Math.max(80, document.documentElement.clientHeight - bounds.top - edges - 16) + "px";
  }
  function scheduleMeasurements() {
    if (measureFrame) return;
    measureFrame = window.requestAnimationFrame(function () {
      measureFrame = 0;
      dropdowns.forEach(measureMenu);
      document.documentElement.style.setProperty("--fpw-header-height", Math.ceil(shell.getBoundingClientRect().height) + "px");
    });
  }
  function setDropdownOpen(dropdown, isOpen) {
    var toggle = dropdown.querySelector("[data-fpw-dropdown-toggle]");
    var panel = dropdownPanel(dropdown);
    if (!toggle || !panel) return;
    dropdown.classList.toggle("is-open", isOpen);
    toggle.setAttribute("aria-expanded", isOpen ? "true" : "false");
    panel.hidden = !isOpen;
    if (!isOpen) {
      var scroll = panel.querySelector(".fpw-menu-scroll");
      if (scroll) scroll.style.maxHeight = "";
      panel.style.removeProperty("--fpw-menu-shift");
    } else measureMenu(dropdown);
  }
  function closeDropdowns(except) {
    dropdowns.forEach(function (dropdown) { if (dropdown !== except) setDropdownOpen(dropdown, false); });
  }
  function setBackgroundInert(isOpen) {
    if (!isOpen) {
      inertElements.forEach(function (item) { item.element.inert = item.inert; });
      inertElements = [];
      return;
    }
    // Inert sibling branches up to body, including the header outside the modal drawer.
    var branch = navMenu;
    while (branch && branch !== document.body) {
      Array.prototype.forEach.call(branch.parentElement.children, function (element) {
        if (element === branch || element === backdrop || /^(SCRIPT|STYLE|LINK)$/.test(element.tagName)) return;
        inertElements.push({ element: element, inert: element.inert });
        element.inert = true;
      });
      branch = branch.parentElement;
    }
  }
  function setMenuOpen(isOpen, restoreFocus) {
    isOpen = !!isOpen && isMobileNav();
    var wasOpen = shell.classList.contains("is-menu-open");
    shell.classList.toggle("is-menu-open", isOpen);
    menuButton.setAttribute("aria-expanded", isOpen ? "true" : "false");
    menuButton.setAttribute("aria-label", isOpen ? "Close menu" : "Open menu");
    backdrop.hidden = !isOpen;
    if (isOpen && !wasOpen) {
      previousBodyOverflow = document.body.style.overflow;
      bodyLocked = true;
      document.body.style.overflow = "hidden";
      document.body.classList.add("fpw-nav-open");
      navMenu.setAttribute("role", "dialog");
      navMenu.setAttribute("aria-modal", "true");
      navMenu.setAttribute("aria-label", "Site navigation");
      navMenu.removeAttribute("aria-hidden");
      closeButton.focus();
      setBackgroundInert(true);
    } else if (!isOpen) {
      setBackgroundInert(false);
      if (bodyLocked) {
        document.body.style.overflow = previousBodyOverflow;
        document.body.classList.remove("fpw-nav-open");
        bodyLocked = false;
      }
      navMenu.removeAttribute("role");
      navMenu.removeAttribute("aria-modal");
      navMenu.removeAttribute("aria-label");
      if (isMobileNav()) navMenu.setAttribute("aria-hidden", "true");
      else navMenu.removeAttribute("aria-hidden");
      closeDropdowns();
      if (wasOpen && restoreFocus !== false) {
        var returnTarget = isMobileNav() ? menuButton : shell.querySelector(".fpw-brand");
        if (returnTarget) returnTarget.focus({ preventScroll: true });
      }
    }
  }
  function redirectAfterLogout() {
    if (window.AppAuth && typeof window.AppAuth.redirectToLogin === "function") {
      window.AppAuth.redirectToLogin();
    } else {
      window.location.href = config.fpwBase + "/index.cfm";
    }
  }

  function postLogout() {
    if (window.Api && typeof window.Api.logout === "function") {
      return window.Api.logout();
    }
    if (window.fetch) {
      return window.fetch(config.fpwBase + "/api/v1/auth.cfc?method=handle", {
        method: "POST",
        headers: {
          "Content-Type": "application/json"
        },
        credentials: "same-origin",
        body: JSON.stringify({ action: "logout" })
      });
    }
    return Promise.reject(new Error("Logout endpoint is not available."));
  }

  function runLogout(event) {
    event.preventDefault();
    setMenuOpen(false);
    postLogout()
      .catch(function (err) {
        console.error("Logout failed:", err);
      })
      .finally(redirectAfterLogout);
  }

  function trackPublicNavClick(link) {
    var eventName = link ? link.getAttribute("data-fpw-nav-track") : "";
    if (!eventName) {
      return;
    }

    try {
      var fields = {
        source_page: window.location.pathname || "",
        nav_location: link.getAttribute("data-fpw-nav-track-location") || "",
        menu_group: link.getAttribute("data-fpw-nav-track-menu-group") || "",
        label: link.getAttribute("data-fpw-nav-track-label") || "",
        destination_key: link.getAttribute("data-fpw-nav-track-destination-key") || "",
        auth_state: link.getAttribute("data-fpw-nav-track-auth-state") || ""
      };

      if (window.FPWAnalytics && typeof window.FPWAnalytics.track === "function") {
        window.FPWAnalytics.track(eventName, fields);
      } else if (typeof window.gtag === "function") {
        window.gtag("event", eventName, fields);
      } else if (Array.isArray(window.dataLayer)) {
        fields.event = eventName;
        window.dataLayer.push(fields);
      }
    } catch (error) {}
  }


  menuButton.addEventListener("click", function () { setMenuOpen(!shell.classList.contains("is-menu-open")); });
  closeButton.addEventListener("click", function () { setMenuOpen(false); });
  backdrop.addEventListener("click", function () { setMenuOpen(false); });
  dropdowns.forEach(function (dropdown) {
    var toggle = dropdown.querySelector("[data-fpw-dropdown-toggle]");
    var panel = dropdownPanel(dropdown);
    toggle.addEventListener("click", function (event) {
      event.preventDefault();
      var opening = !dropdown.classList.contains("is-open");
      closeDropdowns(dropdown);
      setDropdownOpen(dropdown, opening);
    });
    dropdown.addEventListener("keydown", function (event) {
      var items = Array.prototype.slice.call(panel.querySelectorAll("a[href], button:not([disabled])"));
      var index = items.indexOf(document.activeElement);
      var next = -1;
      if (event.key === "ArrowDown") next = (index + 1) % items.length;
      if (event.key === "ArrowUp") next = index <= 0 ? items.length - 1 : index - 1;
      if (event.key === "Home") next = 0;
      if (event.key === "End") next = items.length - 1;
      if (next < 0 || !items.length) return;
      event.preventDefault();
      closeDropdowns(dropdown);
      setDropdownOpen(dropdown, true);
      items[next].focus();
    });
    dropdown.addEventListener("focusout", function () {
      window.setTimeout(function () {
        if (!isMobileNav() && !dropdown.contains(document.activeElement)) setDropdownOpen(dropdown, false);
      }, 0);
    });
  });
  Array.prototype.forEach.call(navMenu.querySelectorAll("a"), function (link) {
    link.addEventListener("click", function () {
      if (isMobileNav()) setMenuOpen(false);
      else closeDropdowns();
    });
  });
  Array.prototype.forEach.call(logoutLinks, function (link) { link.addEventListener("click", runLogout); });
  Array.prototype.forEach.call(trackedNavLinks, function (link) {
    link.addEventListener("click", function () { trackPublicNavClick(link); });
  });
  document.addEventListener("click", function (event) {
    if (!shell.contains(event.target)) {
      if (shell.classList.contains("is-menu-open")) setMenuOpen(false);
      else closeDropdowns();
    } else if (!event.target.closest("[data-fpw-dropdown]")) closeDropdowns();
  });
  document.addEventListener("keydown", function (event) {
    if (event.key === "Escape") {
      if (shell.classList.contains("is-menu-open")) {
        event.preventDefault(); setMenuOpen(false); return;
      }
      var open = dropdowns.filter(function (dropdown) { return dropdown.classList.contains("is-open"); })[0];
      if (open) {
        event.preventDefault(); setDropdownOpen(open, false);
        open.querySelector("[data-fpw-dropdown-toggle]").focus();
      }
    }
    if (event.key === "Tab" && shell.classList.contains("is-menu-open")) {
      var focusable = Array.prototype.slice.call(navMenu.querySelectorAll('a[href], button:not([disabled]), [tabindex="0"]')).filter(function (element) { return element.getClientRects().length && !element.closest("[hidden]"); });
      var first = focusable[0]; var last = focusable[focusable.length - 1];
      if (event.shiftKey && (document.activeElement === first || !navMenu.contains(document.activeElement))) { event.preventDefault(); last.focus(); }
      else if (!event.shiftKey && (document.activeElement === last || !navMenu.contains(document.activeElement))) { event.preventDefault(); first.focus(); }
    }
  });
  function updateCompactHeader() {
    // Hysteresis avoids toggling as the sticky header changes height near the threshold.
    var compact = shell.classList.contains("is-compact");
    var next = compact ? window.scrollY > 40 : window.scrollY > 120;
    // Keep modal scroll locks stable without interrupting native anchor scrolling.
    if (document.querySelector("dialog[open]") || shell.classList.contains("is-menu-open")) return;
    if (compact !== next) shell.classList.toggle("is-compact", next);
    scheduleMeasurements();
  }
  function syncActionOrder() {
    var actions = {
      pricing: shell.querySelector(".fpw-pricing-link"),
      signup: shell.querySelector(".fpw-nav-actions > .fpw-cta-primary"),
      login: shell.querySelector(".fpw-login-link")
    };
    if (!actions.pricing || !actions.signup) return;
    // The server defines each move as [action, sibling it precedes].
    var moves = placements.inner;
    if (isMobileNav()) moves = placements.mobile;
    else if (shell.querySelector(".fpw-home-wordmark")) moves = placements.home;
    moves.forEach(function (pair) {
      var action = actions[pair[0]];
      var sibling = actions[pair[1]];
      if (action && sibling) sibling.parentElement.insertBefore(action, sibling);
    });
  }
  function handleBreakpoint() { setMenuOpen(false); syncActionOrder(); scheduleMeasurements(); }
  if (mobileQuery.addEventListener) mobileQuery.addEventListener("change", handleBreakpoint);
  else mobileQuery.addListener(handleBreakpoint);
  window.addEventListener("resize", scheduleMeasurements);
  window.addEventListener("scroll", updateCompactHeader, { passive: true });
  if (window.ResizeObserver) new ResizeObserver(scheduleMeasurements).observe(shell);
  syncActionOrder();
  setMenuOpen(false, false);
  updateCompactHeader();
})();
