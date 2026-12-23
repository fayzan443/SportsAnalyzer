(function ($) {
  "use strict";

  var STORAGE_KEY = "ekkou-theme";

  function preferredTheme() {
    var saved = localStorage.getItem(STORAGE_KEY);
    if (saved === "light" || saved === "dark") return saved;
    return "dark";
  }

  function applyTheme(theme) {
    document.documentElement.setAttribute("data-bs-theme", theme);
    localStorage.setItem(STORAGE_KEY, theme);
    var label = theme === "dark" ? "Switch to light mode" : "Switch to dark mode";
    $("#themeToggle").attr("aria-label", label).attr("title", label);
  }

  function toggleTheme() {
    var current = document.documentElement.getAttribute("data-bs-theme") || "dark";
    applyTheme(current === "dark" ? "light" : "dark");
  }

  function navOffset() {
    return ($("#siteNav").outerHeight() || 0) + 6;
  }

  function scrollToHash(hash, animate) {
    if (!hash || hash === "#") return false;
    var $target = $(hash);
    if (!$target.length) return false;
    var top = $target.offset().top - navOffset();
    if (animate) {
      $("html, body").stop(true).animate({ scrollTop: top }, 380);
    } else {
      window.scrollTo(0, top);
    }
    return true;
  }

  function closeMobileNav() {
    var el = document.getElementById("navMenu");
    if (el && window.bootstrap) {
      var collapse = bootstrap.Collapse.getInstance(el);
      if (collapse) collapse.hide();
    }
  }

  $(function () {
    applyTheme(preferredTheme());
    $("#year").text(new Date().getFullYear());

    $("#themeToggle, #themeToggleFooter").on("click", function (e) {
      e.preventDefault();
      toggleTheme();
    });

    // Same-page anchors only (do not block links like terms.html / features.html)
    $('a[href^="#"]').on("click", function (e) {
      var id = $(this).attr("href");
      if (!id || id === "#" || id.indexOf("/") !== -1) return;
      if (!$(id).length) return;
      e.preventDefault();
      history.pushState(null, "", id);
      scrollToHash(id, true);
      closeMobileNav();
    });

    // Cross-page links with a hash (e.g. index.html#how) — scroll after load
    if (window.location.hash) {
      setTimeout(function () {
        scrollToHash(window.location.hash, false);
      }, 60);
    }

    var $nav = $("#siteNav");
    $(window).on("scroll", function () {
      $nav.toggleClass("scrolled", $(window).scrollTop() > 8);
    });
  });
})(jQuery);
