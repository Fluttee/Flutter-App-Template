// The download page (app.html, the app's SHARE_URL). Loaded in <head>
// without defer, so a phone goes to its store before the page shows. Inside
// another app's browser (Facebook, Messenger, Zalo ...) it stays: a jump
// there with no tap can leave a blank page (iOS) or be blocked, so the page
// shows its buttons and a way out to the browser (site.js). Before launch
// (data-soon on <html>) it stays too.
// Sets data-os ('android', 'ios') and, inside an app, data-in-app with the
// app's name ('' when unknown) on <html>, for site.js and style.css.
'use strict';

(function () {
  // The same links as the buttons in app.html.
  var PLAY = 'https://play.google.com/store/apps/details?id=com.example.app';
  var APP_STORE = 'https://apps.apple.com/app/id0000000000';

  // The patterns of inapp-spy 5.0.10 (MIT), plus Zalo. Messenger before
  // Facebook: its agent names both.
  var APPS = [
    ['Messenger', /\bFB[\w_]+\/Messenger|Orca-Android|MessengerForiOS|MessengerLite/i],
    ['Instagram', /\bInstagram/i],
    ['Facebook', /\bFB[\w_]+\/|\bFacebook|\bFB_IAB\b|\bFBAN\b|\bFBAV\b/i],
    ['Zalo', /\bZalo/i],
    ['TikTok', /musical_ly|Bytedance|TikTok/i],
    ['Threads', /\bBarcelona/i],
    ['LINE', /\bLine\//i],
    ['WeChat', /\bMicroMessenger\//i],
    ['Snapchat', /Snapchat/i],
    ['LinkedIn', /LinkedInApp/i],
    ['X', /\bTwitter/i],
    ['WhatsApp', /\b(WAiOS|WA4A)\//i],
    ['Reddit', /\bReddit\//i],
  ];
  // Another app's web view: Safari, Chrome and the Google app on iPhone all
  // name Safari, Android's web view adds "wv".
  var WEB_VIEW = /\bWebView\b|(iPhone|iPod|iPad)(?!.*Safari\/)|Android.*\bwv\)/i;

  var agent = navigator.userAgent;
  var root = document.documentElement;
  var os = /Android/.test(agent)
    ? 'android'
    : // iPadOS asks for the desktop site: a Mac with touch is an iPad.
      /iPhone|iPad|iPod/.test(agent) ||
        (/Macintosh/.test(agent) && navigator.maxTouchPoints > 1)
      ? 'ios'
      : null;
  var app = inAppName();
  if (os) root.dataset.os = os;
  if (app !== null) {
    root.dataset.inApp = app;
    return;
  }
  if (root.hasAttribute('data-soon')) return;
  if (os === 'android') location.replace(withReferrer(PLAY));
  else if (os === 'ios') location.replace(APP_STORE);

  /** The app whose browser shows the page, '' for one not named, else null. */
  function inAppName() {
    for (var i = 0; i < APPS.length; i++) {
      if (APPS[i][1].test(agent)) return APPS[i][0];
    }
    return WEB_VIEW.test(agent) ? '' : null;
  }

  /** The link's utm_source (app_share, app_qr, web_qr) as Play's referrer. */
  function withReferrer(play) {
    var source = new URLSearchParams(location.search).get('utm_source');
    if (!source || !/^[a-z0-9_]{1,32}$/.test(source)) return play;
    return play + '&referrer=' + encodeURIComponent('utm_source=' + source);
  }
})();
