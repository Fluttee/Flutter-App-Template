// Store links on every page. Before launch (data-soon on <html>) they lead
// nowhere. On the download page (data-redirect on <body>, the app's
// SHARE_URL), a phone in its own browser already went to its store
// (get-app.js); a computer, or a phone inside another app's browser, sees
// the buttons here.
(function () {
  var links = document.querySelectorAll('a[data-store]');
  var root = document.documentElement;
  if (root.hasAttribute('data-soon')) {
    links.forEach(function (link) {
      link.removeAttribute('href');
    });
    return;
  }

  // The app shares this page with utm_source=app_share or app_qr, and its
  // QR gives web_qr: pass it to Play as the install referrer.
  var source = new URLSearchParams(location.search).get('utm_source');
  var play = document.querySelector('a[data-store="play"]');
  if (play && source && /^[a-z0-9_]{1,32}$/.test(source)) {
    var url = new URL(play.href);
    url.searchParams.set('referrer', 'utm_source=' + source);
    play.href = url.toString();
  }

  if (!document.body.hasAttribute('data-redirect')) return;
  // The visitor's store first.
  var store = { android: 'play', ios: 'apple' }[root.dataset.os];
  var mine = store && document.querySelector('a[data-store="' + store + '"]');
  if (mine) {
    mine.parentNode.insertBefore(mine, mine.parentNode.firstChild);
    links.forEach(function (link) {
      if (link !== mine) link.classList.add('secondary');
    });
  }
  if ('inApp' in root.dataset) inAppHelp(root.dataset.os, root.dataset.inApp);

  /**
   * Inside another app's browser: the store buttons stay, and a box offers
   * to copy the link or, on Android, to open it in Chrome. On Android the
   * Play button becomes an intent link, which the app hands to Android on a
   * tap, where the https one may open Play's web page inside the app.
   */
  function inAppHelp(os, app) {
    if (os === 'android' && play) {
      var playUrl = new URL(play.href);
      play.href = 'intent://details' + playUrl.search +
        '#Intent;scheme=market;package=com.android.vending;S.browser_fallback_url=' +
        encodeURIComponent(playUrl.href) + ';end';
      var chrome = document.getElementById('open-chrome');
      chrome.href = 'intent://' + location.host + location.pathname + location.search +
        '#Intent;scheme=https;package=com.android.chrome;S.browser_fallback_url=' +
        encodeURIComponent(location.href) + ';end';
      chrome.hidden = false;
    }
    document.getElementById('in-app-title').textContent = app
      ? 'Opened in ' + app
      : 'Opened in an app';
    var field = document.getElementById('page-link');
    field.value = location.href;
    var copy = document.getElementById('copy-link');
    copy.addEventListener('click', function () {
      var copied = navigator.clipboard
        ? navigator.clipboard.writeText(field.value)
        : Promise.reject(new Error('No clipboard'));
      copied.then(
        function () {
          copy.textContent = 'Copied';
        },
        function () {
          field.focus();
          // select() alone selects nothing in a read-only field on iOS.
          field.setSelectionRange(0, field.value.length);
          copy.textContent = 'Select the link to copy it';
        }
      );
    });
    document.getElementById('in-app').hidden = false;
  }
})();
