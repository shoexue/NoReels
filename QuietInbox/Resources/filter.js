/* Quiet Inbox: local, user-directed filtering. No message or credential collection. */
(function () {
  "use strict";
  function classify(value, policy, base, features = []) {
    let url;
    try { url = new URL(value, base); } catch { return "restricted"; }
    if (url.protocol !== "https:" || !policy.hosts.includes(url.hostname) ||
        url.username || url.password || (url.port && url.port !== "443")) return "restricted";
    if (url.pathname.includes("%") || url.pathname.includes("\\")) return "restricted";
    const matches = p => url.pathname === p || url.pathname.startsWith(p + "/");
    if (policy.messagePrefixes.some(matches)) return "messaging";
    if (policy.authPrefixes.some(matches)) return "authentication";
    const allowed = new Set(features);
    if (url.pathname === "/") return "content"; // Home shell is always navigable.
    for (const [feature, prefixes] of Object.entries(policy.featureRoutes || {})) {
      if (allowed.has(feature) && prefixes.some(matches)) return "content";
    }
    if (allowed.has("reels") && /^\/[A-Za-z0-9._]{1,30}\/reels?\/[^/]+\/?$/.test(url.pathname)) return "content";
    if (allowed.has("profiles") && /^\/[A-Za-z0-9._]{1,30}\/?$/.test(url.pathname)) {
      const name = url.pathname.replace(/^\/|\/$/g, "").toLowerCase();
      if (!(policy.reservedProfiles || []).includes(name) && name !== "." && name !== "..") return "content";
    }
    return "restricted";
  }
  function isMedia(value, policy, base) {
    try {
      const u = new URL(value, base);
      if (u.protocol !== "https:" || !policy.hosts.includes(u.hostname)) return false;
      return policy.mediaPrefixes.some(p => u.pathname === p || u.pathname.startsWith(p + "/")) ||
        /^\/[^/]+\/reels?\//.test(u.pathname);
    } catch { return false; }
  }
  // Recognize individual tab labels without disabling the entire navigation row.
  function navigationFeature(label) {
    const normalized = String(label || "").toLowerCase().trim().replace(/\s+/g, " ");
    if (/^(home|home page)$/.test(normalized)) return "home";
    if (/^(direct|direct messages|messages|messaging|inbox)$/.test(normalized)) return "messages";
    if (/^(search|explore|search and explore|search & explore|search or explore)$/.test(normalized)) return "explore";
    if (/^(reels|reel)$/.test(normalized)) return "reels";
    if (/^(profile|your profile|profile picture)$/.test(normalized)) return "profiles";
    if (/^(stories|story tray)$/.test(normalized)) return "stories";
    return null;
  }
  function navigationAllowed(label, features = []) {
    const feature = navigationFeature(label);
    return feature === null || feature === "home" || feature === "messages" || features.includes(feature);
  }
  // A navigation update must happen before checking the resulting URL. Suppressing
  // history writes can leave Instagram displaying Home while its URL says Direct.
  function afterHistory(original, check) {
    return function (...args) {
      const result = original.apply(this, args);
      check();
      return result;
    };
  }
  if (typeof module !== "undefined" && module.exports) {
    module.exports = { classify, isMedia, afterHistory, navigationFeature, navigationAllowed };
    return;
  }
  const policy = window.__quietInboxPolicy;
  delete window.__quietInboxPolicy;
  const features = Array.isArray(window.__quietInboxFeatures) ? window.__quietInboxFeatures : [];
  delete window.__quietInboxFeatures;
  const enabled = new Set(features);
  const decide = (url, base) => classify(url, policy, base, features);
  const isContent = url => ["messaging", "content"].includes(decide(url));
  if (!policy || !policy.hosts.includes(location.hostname) || location.protocol !== "https:") return;

  const hiddenAttr = "data-quiet-inbox-hidden";
  const restrictedAttr = "data-quiet-inbox-restricted";
  const styleId = "quiet-inbox-styles";
  let lastURL = "";
  let scheduled = false;
  let redirecting = false;

  function installStyle() {
    const root = document.documentElement;
    if (!root || document.getElementById(styleId)) return;
    const style = document.createElement("style");
    style.id = styleId;
    style.textContent =
      "[" + hiddenAttr + '="true"] { display:none !important; } ' +
      "html[" + restrictedAttr + "] body { visibility:hidden !important; }" +
      // Apply known feed shapes at document start, then refine dynamically.
      "html[data-quiet-home][data-quiet-no-posts] main article," +
      "html[data-quiet-home][data-quiet-no-posts] [role=main] article," +
      "html[data-quiet-home][data-quiet-no-posts] main [role=feed]," +
      "html[data-quiet-home][data-quiet-no-posts] [role=main] [role=feed] { display:none !important; }" +
      'html[data-quiet-home][data-quiet-no-stories] [aria-label="Story tray"],' +
      'html[data-quiet-home][data-quiet-no-stories] [aria-label="Stories"] { display:none !important; }';
    root.appendChild(style);
  }
  function checkRoute() {
    const current = location.href;
    const decision = decide(current);
    const root = document.documentElement;
    installStyle();
    if (root) {
      root.toggleAttribute(restrictedAttr, decision === "restricted");
      root.toggleAttribute("data-quiet-home", location.pathname === "/" && decision === "content");
      root.toggleAttribute("data-quiet-no-posts", !enabled.has("homePosts"));
      root.toggleAttribute("data-quiet-no-stories", !enabled.has("stories"));
    }
    if (decision === "restricted") {
      if (!redirecting) {
        redirecting = true;
        location.replace(policy.home);
      }
      return;
    }
    if (current !== lastURL) {
      lastURL = current;
      scheduleScan();
    }
  }
  function hide(element) {
    if (element && element.getAttribute(hiddenAttr) !== "true") element.setAttribute(hiddenAttr, "true");
  }
  function inBottomBar(element) {
    const r = element.getBoundingClientRect();
    return r.height > 0 && r.width > 0 && r.height <= 100 &&
      r.bottom >= innerHeight - 100 && r.top >= innerHeight - 135;
  }
  function isNavigation(element) {
    return Boolean(element.closest("nav, [role=navigation]")) || inBottomBar(element);
  }
  function hideBottomNav() {
    // Do not hide the parent row: Home and Messages always remain available.
    for (const link of document.querySelectorAll("a[href]")) {
      const href = link.getAttribute("href");
      if (decide(href, location.href) === "restricted" &&
          (isNavigation(link) || isMedia(href, policy, location.href))) hide(link);
    }
    // Some tab items are buttons rather than links; hide only a blocked item,
    // not all neighboring tabs, and avoid conversation search/composer buttons.
    for (const control of document.querySelectorAll('a[aria-label], button[aria-label], [role="button"][aria-label], svg[aria-label], [role="tab"][aria-label]')) {
      const label = control.getAttribute("aria-label");
      if (navigationAllowed(label, features)) continue;
      const target = control.closest('a, button, [role="button"], [role="tab"]') || control;
      if (isNavigation(target)) hide(target);
    }
  }
  function containsNavigation(element) {
    if (element.querySelector("nav, [role=navigation], header, [role=banner]")) return true;
    return Array.from(element.querySelectorAll("a[href], button[aria-label], [role=button][aria-label], [role=tab]"))
      .some(control => inBottomBar(control));
  }
  function scan() {
    scheduled = false;
    installStyle();
    // React/SPA transitions can reuse DOM nodes. Clear old decisions before
    // recomputing in the same frame so an enabled tab never stays hidden.
    for (const element of document.querySelectorAll("[" + hiddenAttr + "]")) element.removeAttribute(hiddenAttr);
    if (!isContent(location.href)) return;
    hideBottomNav();
    if (/^\/direct\/inbox\/?$/.test(location.pathname)) {
      for (const article of document.querySelectorAll("article")) {
        if (!containsNavigation(article)) hide(article);
      }
    }
    if (location.pathname === "/") {
      if (!enabled.has("homePosts")) {
        for (const article of document.querySelectorAll("article, main [role=feed], [role=main] [role=feed]")) {
          if (!containsNavigation(article)) hide(article);
        }
      }
      if (!enabled.has("stories")) {
        for (const tray of document.querySelectorAll('[aria-label="Stories"], [aria-label="Story tray"], a[href^="/stories/"]')) {
          const target = tray.closest('a[href]') || tray;
          if (!containsNavigation(target)) hide(target);
        }
      }
      // Both home content categories are blocked: keep the Home shell and
      // navigation, and hide the main content region if it is separate.
      if (!enabled.has("homePosts") && !enabled.has("stories")) {
        for (const main of document.querySelectorAll("main, [role=main]")) {
          if (!containsNavigation(main)) hide(main);
        }
      }
    }
  }
  function scheduleScan() {
    if (scheduled) return;
    scheduled = true;
    requestAnimationFrame(scan);
  }
  for (const method of ["pushState", "replaceState"]) {
    try { history[method] = afterHistory(history[method], checkRoute); } catch {}
  }
  addEventListener("popstate", checkRoute);
  addEventListener("hashchange", checkRoute);
  document.addEventListener("click", event => {
    if (!isContent(location.href)) return;
    const link = event.target instanceof Element ? event.target.closest("a[href]") : null;
    if (link && decide(link.getAttribute("href"), location.href) === "restricted") {
      event.preventDefault();
      event.stopImmediatePropagation();
    }
  }, true);
  new MutationObserver(() => { checkRoute(); scheduleScan(); }).observe(document, {
    subtree: true, childList: true, attributes: true, attributeFilter: ["href", "aria-label", "aria-current"]
  });
  document.addEventListener("DOMContentLoaded", () => { checkRoute(); scheduleScan(); }, { once: true });
  setInterval(checkRoute, 350);
  checkRoute();
  scheduleScan();
})();
