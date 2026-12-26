(() => {
  'use strict';
  const hosts = new Set(['youtube.com', 'www.youtube.com', 'm.youtube.com']);
  function isShorts(relative, base = 'https://m.youtube.com/') {
    try {
      const url = new URL(relative, base);
      if (url.protocol !== 'https:' || !hosts.has(url.hostname) || url.username || url.password || url.port) return false;
      return /^\/shorts(?:\/|$)/i.test(decodeURIComponent(url.pathname));
    } catch { return false; }
  }
  function isHome(relative, base = 'https://m.youtube.com/') {
    try {
      const url = new URL(relative, base);
      return hosts.has(url.hostname) && url.pathname === '/';
    } catch { return false; }
  }
  if (typeof module !== 'undefined' && module.exports) {
    module.exports = { isShorts, isHome };
    return;
  }
  if (!hosts.has(location.hostname) || location.protocol !== 'https:') return;
  const settings = window.__quietYouTube || { shorts: true, recommendations: true };
  if (!settings.shorts && !settings.recommendations) return;

  const css = [];
  if (settings.shorts) css.push(
    'ytm-reel-shelf-renderer, ytd-reel-shelf-renderer, ytm-shorts-lockup-view-model, ytd-shorts-lockup-view-model, yt-shorts-lockup-view-model, ytm-pivot-bar-item-renderer:has(a[href^="/shorts"]), ytd-guide-entry-renderer:has(a[href^="/shorts"]), ytd-mini-guide-entry-renderer:has(a[href^="/shorts"])'
  );
  if (settings.recommendations) css.push(
    'html[data-quiet-youtube-home] ytm-browse, html[data-quiet-youtube-home] ytd-browse[page-subtype="home"], html[data-quiet-youtube-home] ytd-rich-grid-renderer',
    'ytm-watch-next-secondary-results-renderer, ytd-watch-next-secondary-results-renderer, ytd-compact-autoplay-renderer, ytm-autoplay-renderer'
  );
  let style;
  function apply() {
    if (!document.documentElement) return;
    if (!style || !style.isConnected) {
      style = document.createElement('style');
      style.textContent = css.map(s => s + '{display:none!important}').join('\n') +
        '\n[data-quiet-youtube-short]{display:none!important}';
      (document.head || document.documentElement).appendChild(style);
    }
    document.documentElement.toggleAttribute('data-quiet-youtube-home', settings.recommendations && isHome(location.href));
    if (settings.shorts && isShorts(location.href)) {
      location.replace('https://m.youtube.com/');
      return;
    }
    if (!settings.shorts) return;
    for (const a of document.querySelectorAll('a[href]')) {
      if (!isShorts(a.getAttribute('href'), location.href)) continue;
      const item = a.closest('ytm-video-with-context-renderer, ytm-compact-video-renderer, ytm-rich-item-renderer, ytd-rich-item-renderer, ytd-video-renderer, ytd-grid-video-renderer, ytd-compact-video-renderer, ytm-pivot-bar-item-renderer, ytd-guide-entry-renderer, ytd-mini-guide-entry-renderer') || a;
      item.setAttribute('data-quiet-youtube-short', '');
    }
  }
  let queued = false;
  function schedule() {
    if (queued) return;
    queued = true;
    requestAnimationFrame(() => { queued = false; apply(); });
  }
  for (const name of ['pushState', 'replaceState']) {
    const old = history[name];
    history[name] = function (...args) { const result = old.apply(this, args); apply(); return result; };
  }
  addEventListener('popstate', apply);
  addEventListener('yt-navigate-finish', apply);
  document.addEventListener('click', event => {
    const a = event.target instanceof Element && event.target.closest('a[href]');
    if (settings.shorts && a && isShorts(a.getAttribute('href'), location.href)) {
      event.preventDefault(); event.stopImmediatePropagation();
    }
  }, true);
  new MutationObserver(schedule).observe(document, { childList: true, subtree: true, attributes: true, attributeFilter: ['href'] });
  document.addEventListener('DOMContentLoaded', apply, { once: true });
  apply();
})();
