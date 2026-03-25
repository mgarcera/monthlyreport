(function () {
  function textFromHeading(heading) {
    var clone = heading.cloneNode(true);
    clone.querySelectorAll(".anchor-section").forEach(function (a) {
      a.remove();
    });
    var title = clone.textContent.replace(/\s+/g, " ").trim();
    return title.replace(/^Section\s+(\d+)\b/i, "$1");
  }

  function isReducedMotion() {
    return window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  }

  function safeReplaceState(hash) {
    try {
      history.replaceState(null, "", hash);
    } catch (e) {
      // Some mobile file-preview environments restrict History API.
    }
  }

  function initWeeklyNav() {
    var cfg = window.STAR_STAKEHOLDER_CONFIG || {};
    var reportLabel = typeof cfg.reportLabel === "string" && cfg.reportLabel.trim()
      ? cfg.reportLabel.trim()
      : "Weekly Report";
    var pdfFilename = typeof cfg.pdfFilename === "string" && cfg.pdfFilename.trim()
      ? cfg.pdfFilename.trim()
      : "star-weekly-report.pdf";
    var showPdfButton = cfg.showPdfButton !== false;
    var navAriaLabel = typeof cfg.navAriaLabel === "string" && cfg.navAriaLabel.trim()
      ? cfg.navAriaLabel.trim()
      : reportLabel + " navigation";

    var pageInner = document.querySelector(".book .book-body .page-wrapper .page-inner");
    var scrollRoot = document.querySelector(".book .book-body");
    var bodyInner = document.querySelector(".book .book-body .body-inner");
    if (!pageInner || !scrollRoot) return;

    var sections = Array.from(pageInner.querySelectorAll(".section.level1[id]"));
    if (!sections.length) return;

    var chapters = sections
      .map(function (section, index) {
        var heading = section.querySelector("h1");
        if (!heading) return null;
        return {
          id: section.id,
          title: textFromHeading(heading),
          section: section,
          index: index
        };
      })
      .filter(Boolean);

    if (!chapters.length) return;

    var sectionToggleById = new Map();

    var utility = document.createElement("div");
    utility.className = "weekly-utility-bar";
    utility.setAttribute("role", "navigation");
    utility.setAttribute("aria-label", navAriaLabel);

    var jumpWrap = document.createElement("label");
    jumpWrap.className = "weekly-jump-wrap";

    var jumpSelect = document.createElement("select");
    jumpSelect.className = "weekly-jump-select";
    jumpSelect.setAttribute("aria-label", "Jump to section");
    chapters.forEach(function (chapter) {
      var option = document.createElement("option");
      option.value = chapter.id;
      option.textContent = chapter.title;
      jumpSelect.appendChild(option);
    });
    jumpWrap.appendChild(jumpSelect);

    var mobileSectionBox = document.createElement("div");
    mobileSectionBox.className = "weekly-mobile-section-box";
    var mobileSectionList = document.createElement("div");
    mobileSectionList.className = "weekly-mobile-sections";
    mobileSectionBox.appendChild(mobileSectionList);

    var leftControls = document.createElement("div");
    leftControls.className = "weekly-left-controls";

    var rightControls = document.createElement("div");
    rightControls.className = "weekly-right-controls";
    rightControls.id = "weekly-mobile-panel";

    var pdfLink = document.createElement("a");
    pdfLink.className = "weekly-nav-btn weekly-pdf-btn";
    pdfLink.innerHTML = '<i class="fa fa-download" aria-hidden="true"></i><span> PDF</span>';
    pdfLink.href = "./" + pdfFilename;
    pdfLink.target = "_blank";
    pdfLink.rel = "noopener";
    pdfLink.setAttribute("aria-label", "Open PDF report");

    var reportCapsule = document.createElement("span");
    reportCapsule.className = "weekly-report-text";
    reportCapsule.textContent = reportLabel;

    var mobileMenuBtn = document.createElement("button");
    mobileMenuBtn.type = "button";
    mobileMenuBtn.className = "weekly-nav-btn weekly-mobile-toggle-btn";
    mobileMenuBtn.innerHTML = '<i class="fa fa-chevron-down" aria-hidden="true"></i>';
    mobileMenuBtn.setAttribute("aria-label", "Toggle report menu");
    mobileMenuBtn.setAttribute("aria-controls", "weekly-mobile-panel");
    mobileMenuBtn.setAttribute("aria-expanded", "false");

    leftControls.appendChild(reportCapsule);
    leftControls.appendChild(mobileMenuBtn);

    rightControls.appendChild(jumpWrap);
    rightControls.appendChild(mobileSectionBox);
    if (showPdfButton) {
      rightControls.appendChild(pdfLink);
    }

    utility.appendChild(leftControls);
    utility.appendChild(rightControls);

    var topFab = document.createElement("button");
    topFab.type = "button";
    topFab.className = "weekly-top-fab";
    topFab.innerHTML =
      '<svg class="weekly-top-fab__icon" viewBox="0 0 384 512" aria-hidden="true" focusable="false"><path d="M214.6 17.4c-12.5-12.5-32.8-12.5-45.3 0l-160 160c-12.5 12.5-12.5 32.8 0 45.3s32.8 12.5 45.3 0L160 117.3V480c0 17.7 14.3 32 32 32s32-14.3 32-32V117.3l105.4 105.4c12.5 12.5 32.8 12.5 45.3 0s12.5-32.8 0-45.3l-160-160z"></path></svg>';
    topFab.setAttribute("aria-label", "Back to top");
    topFab.hidden = true;

    var placeholder = document.createElement("div");
    placeholder.className = "weekly-utility-placeholder";
    var pageBlur = document.createElement("div");
    pageBlur.className = "weekly-scroll-blur-overlay";
    pageBlur.setAttribute("aria-hidden", "true");
    pageInner.insertBefore(pageBlur, pageInner.firstChild);
    pageInner.insertBefore(placeholder, pageInner.firstChild);
    pageInner.insertBefore(utility, placeholder.nextSibling);
    pageInner.appendChild(topFab);

    var BLUR_SCROLL_THRESHOLD = 16;
    var MOBILE_MENU_BREAKPOINT = 560;
    var HEADER_SECTION_GAP = 14;

    var mobileSectionButtons = chapters.map(function (chapter, index) {
      var btn = document.createElement("button");
      btn.type = "button";
      btn.className = "weekly-mobile-section-btn";
      btn.textContent = chapter.title;
      btn.setAttribute("aria-label", "Jump to " + chapter.title);
      btn.addEventListener("click", function () {
        scrollToChapter(index);
        if (isMobileLayout()) setMobileMenuOpen(false);
      });
      mobileSectionList.appendChild(btn);
      return btn;
    });

    function setSectionCollapsed(chapter, isCollapsed) {
      if (!chapter || !chapter.section) return;
      chapter.section.classList.toggle("weekly-collapsed", Boolean(isCollapsed));
      var toggle = sectionToggleById.get(chapter.id);
      if (toggle) {
        toggle.checked = !Boolean(isCollapsed);
        toggle.setAttribute(
          "aria-label",
          (isCollapsed ? "Expand " : "Collapse ") + chapter.title
        );
      }
    }

    chapters.forEach(function (chapter) {
      if (!chapter || !chapter.section) return;
      var heading = chapter.section.querySelector("h1");
      if (!heading) return;

      var toggleWrap = document.createElement("span");
      toggleWrap.className = "weekly-section-toggle";

      var toggleId = "weekly-collapse-" + chapter.id;
      var checkbox = document.createElement("input");
      checkbox.type = "checkbox";
      checkbox.id = toggleId;
      checkbox.className = "weekly-collapse-checkbox";
      checkbox.setAttribute("aria-label", "Collapse " + chapter.title);

      var slider = document.createElement("label");
      slider.className = "weekly-collapse-slider";
      slider.setAttribute("for", toggleId);
      slider.setAttribute("aria-hidden", "true");

      checkbox.addEventListener("change", function () {
        setSectionCollapsed(chapter, !checkbox.checked);
      });

      toggleWrap.appendChild(checkbox);
      toggleWrap.appendChild(slider);
      heading.appendChild(toggleWrap);
      sectionToggleById.set(chapter.id, checkbox);
      var defaultCollapsed = !/^\s*about\s*$/i.test(chapter.title || "");
      setSectionCollapsed(chapter, defaultCollapsed);
    });

    function updateFixedGeometry() {
      if (!utility.classList.contains("weekly-fixed")) return;
      var rect = placeholder.getBoundingClientRect();
      var groupLeft = rect.left + (rect.width - utility.offsetWidth) / 2;
      var clampedGroupLeft = Math.max(12, groupLeft);
      utility.style.left = clampedGroupLeft + "px";
    }

    function setFixed(isFixed) {
      if (isFixed) {
        placeholder.style.height = utility.offsetHeight + HEADER_SECTION_GAP + "px";
        placeholder.classList.add("active");
        utility.classList.add("weekly-fixed");
        updateFixedGeometry();
      } else {
        placeholder.classList.remove("active");
        placeholder.style.height = "0px";
        utility.classList.remove("weekly-fixed");
        utility.style.left = "";
      }
    }

    function scrollToChapter(index) {
      if (index < 0 || index >= chapters.length) return;
      setSectionCollapsed(chapters[index], false);
      setActive(index);
      chapters[index].section.scrollIntoView({
        behavior: isReducedMotion() ? "auto" : "smooth",
        block: "start"
      });
      safeReplaceState("#" + chapters[index].id);
    }

    var activeIndex = 0;
    function setActive(index) {
      if (index < 0 || index >= chapters.length) return;
      activeIndex = index;
      jumpSelect.value = chapters[index].id;
      mobileSectionButtons.forEach(function (btn, btnIndex) {
        btn.classList.toggle("active", btnIndex === activeIndex);
      });
    }

    function getCurrentIndexFromViewport() {
      var threshold = 120;
      var best = -1;
      for (var i = 0; i < chapters.length; i += 1) {
        var top = chapters[i].section.getBoundingClientRect().top;
        if (top <= threshold) best = i;
      }
      return best;
    }

    function computeActiveFromRects() {
      var current = getCurrentIndexFromViewport();
      setActive(current < 0 ? 0 : current);
    }

    function currentScrollTop() {
      var innerTop = bodyInner ? bodyInner.scrollTop : 0;
      return Math.max(scrollRoot.scrollTop || 0, innerTop || 0, window.scrollY || 0);
    }

    function scrollElementToTop(el, smooth) {
      if (!el) return;
      try {
        if (typeof el.scrollTo === "function") {
          el.scrollTo({ top: 0, behavior: smooth ? "smooth" : "auto" });
          return;
        }
      } catch (e) {
        // Fallback to direct assignment when smooth scrolling isn't supported.
      }
      if (typeof el.scrollTop === "number") {
        el.scrollTop = 0;
      }
    }

    function scrollAllToTop() {
      var smooth = !isReducedMotion();
      scrollElementToTop(scrollRoot, smooth);
      scrollElementToTop(bodyInner, smooth);
      scrollElementToTop(document.documentElement, smooth);
      scrollElementToTop(document.body, smooth);
      try {
        window.scrollTo({ top: 0, behavior: smooth ? "smooth" : "auto" });
      } catch (e) {
        window.scrollTo(0, 0);
      }
    }

    function updateScrollEffects(scrollTop) {
      pageBlur.classList.toggle("weekly-active", scrollTop > BLUR_SCROLL_THRESHOLD);
    }

    function isMobileLayout() {
      return window.matchMedia("(max-width: " + MOBILE_MENU_BREAKPOINT + "px)").matches;
    }

    function setMobileMenuOpen(isOpen) {
      var open = Boolean(isOpen && isMobileLayout());
      utility.classList.toggle("weekly-mobile-open", open);
      mobileMenuBtn.setAttribute("aria-expanded", open ? "true" : "false");
    }

    jumpSelect.addEventListener("change", function () {
      var index = chapters.findIndex(function (c) {
        return c.id === jumpSelect.value;
      });
      if (index >= 0) scrollToChapter(index);
      if (isMobileLayout()) setMobileMenuOpen(false);
    });

    if (showPdfButton) {
      pdfLink.addEventListener("click", function () {
        if (isMobileLayout()) setMobileMenuOpen(false);
      });
    }

    mobileMenuBtn.addEventListener("click", function () {
      setMobileMenuOpen(!utility.classList.contains("weekly-mobile-open"));
    });

    topFab.addEventListener("click", function () {
      scrollAllToTop();
      safeReplaceState("#");
    });

    var ticking = false;
    function onScroll() {
      if (ticking) return;
      ticking = true;
      window.requestAnimationFrame(function () {
        var scrollTop = currentScrollTop();
        setFixed(true);
        updateFixedGeometry();
        computeActiveFromRects();
        updateScrollEffects(scrollTop);
        topFab.hidden = scrollTop < 180;
        ticking = false;
      });
    }

    scrollRoot.addEventListener("scroll", onScroll, { passive: true });
    if (bodyInner && bodyInner !== scrollRoot) {
      bodyInner.addEventListener("scroll", onScroll, { passive: true });
    }
    window.addEventListener("scroll", onScroll, { passive: true });
    window.addEventListener("resize", function () {
      updateFixedGeometry();
      computeActiveFromRects();
      if (!isMobileLayout()) setMobileMenuOpen(false);
    });
    window.addEventListener("load", function () {
      updateFixedGeometry();
    });

    document.addEventListener("click", function (event) {
      if (!utility.classList.contains("weekly-mobile-open")) return;
      if (utility.contains(event.target)) return;
      setMobileMenuOpen(false);
    });

    var hash = window.location.hash.replace(/^#/, "");
    var hashIndex = chapters.findIndex(function (c) {
      return c.id === hash;
    });
    if (hashIndex >= 0) {
      setTimeout(function () {
        scrollToChapter(hashIndex);
      }, 0);
    }

    setActive(hashIndex >= 0 ? hashIndex : 0);
    setFixed(true);
    updateFixedGeometry();
    window.requestAnimationFrame(function () {
      updateFixedGeometry();
      setTimeout(updateFixedGeometry, 0);
    });
    computeActiveFromRects();
    var initialScrollTop = currentScrollTop();
    updateScrollEffects(initialScrollTop);
    topFab.hidden = initialScrollTop < 180;
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", initWeeklyNav);
  } else {
    initWeeklyNav();
  }
})();
