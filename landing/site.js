// Store links on every page. Before launch (data-soon on <html>) they lead
// nowhere. The download page (data-redirect on <body>, the app's
// SHARE_URL) also sends a phone straight to its store.
(function () {
  var links = document.querySelectorAll('a[data-store]');
  if (document.documentElement.hasAttribute('data-soon')) {
    links.forEach(function (link) {
      link.removeAttribute('href');
    });
    return;
  }

  // The app shares this page with utm_source=app_share or app_qr: pass it
  // to Play as the install referrer.
  var source = new URLSearchParams(location.search).get('utm_source');
  var play = document.querySelector('a[data-store="play"]');
  if (play && source && /^[a-z0-9_]{1,32}$/.test(source)) {
    var url = new URL(play.href);
    url.searchParams.set('referrer', 'utm_source=' + source);
    play.href = url.toString();
  }

  if (!document.body.hasAttribute('data-redirect')) return;
  var ua = navigator.userAgent;
  // iPadOS reports itself as a Mac with touch.
  var ios = /iPhone|iPad|iPod/.test(ua) ||
    (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1);
  var target = /Android/.test(ua)
    ? play
    : ios
      ? document.querySelector('a[data-store="apple"]')
      : null;
  if (target && target.href) location.replace(target.href);
})();
