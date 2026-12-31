# Landing site

Plain static files, no build step: a home page, the download page the app
shares, privacy, terms and a 404. The look is a placeholder: design each
app's page before launch (the `app-design-workflow` skill), and check SEO
with `landing-page-seo`.

| File | Served at | App setting (`.env`) |
|---|---|---|
| `index.html` | `/` | |
| `app.html` | `/app` | `SHARE_URL`: a phone goes straight to its store (`get-app.js`), with the link's source (`store-links.js`, below). Inside another app's browser (Facebook, Messenger, Zalo ...) it shows the buttons and a box to copy the link or open Chrome instead, since a jump there can leave a blank page. A computer sees a QR (`qr-app.svg`) |
| `privacy.html` | `/privacy` | `PRIVACY_URL` |
| `terms.html` | `/terms` | `TERMS_URL` |
| `open.html` | `/open` | `APP_LINK_HOST`: links that open the app; without the app, this page sends to `/app` |
| `.well-known/assetlinks.json`, `.well-known/apple-app-site-association` | the same | `APP_LINK_HOST`: Android and iOS check these before they open links in the app |
| `app-ads.txt` | the same | AdMob reads it on the website of the store listing; without it, ads can be limited (`Feature.ads`) |
| `wrangler.jsonc`, `.assetsignore` | not served | the Cloudflare deploy |

## Fill in

`tool/new_app.sh` already put in the app name and the Android id. Replace the
rest in every file (`rg -n "App Name|example.com|com.example.app|id0000000000|pub-0000000000000000|todo" landing`):

- `App Name`, `example.com`, `email@example.com`
- `com.example.app` (the Android id) and `id0000000000` (`APP_STORE_ID`)
- Each `class="todo"` part, then delete the sections of features the app
  does not use (marked `Feature.x`)
- The year in the footer and `lastmod` in `sitemap.xml`
- `pub-0000000000000000` in `app-ads.txt`: the publisher id (AdMob,
  Settings), or delete the file in an app without ads
- Links on the domain (`APP_LINK_HOST`), or delete `open.html` and
  `.well-known` (the app's own scheme needs no site):
  - `assetlinks.json`: the SHA-256 of every key that signs an installed
    build (upload key, debug keystores, Play App Signing's key from Play
    Console, App integrity). `keytool -list -v -keystore <file>` shows one.
  - `apple-app-site-association`: `TEAMID` (Apple Developer, Membership).
    `tool/new_app.sh` put in the iOS bundle id.

The privacy and terms pages are a starting point, not legal advice.

## Where installs come from

`store-links.js` puts the link that brought the visitor on the store buttons
and on the jump `/app` makes. Post any page with `?utm_source=<channel>`, and
`&utm_content=<post>` to tell posts apart; `utm_medium` and `utm_campaign`
work too. Letters, digits, `-`, `_` and `.` only, or the value is dropped;
the source is at most 32 characters, the others 40. The values stay for the
browser session.

- Google Play gets all of them in `referrer`: Play Console's acquisition
  report, and Firebase's first user source
- The App Store gets `ct=<source>-<content>`, cut at Apple's 30 characters:
  App Analytics, Campaigns, a day later and from 5 first-time downloads. It
  needs `APPLE_PROVIDER_TOKEN`: make a campaign link in App Store Connect (the app,
  Analytics, Acquisition, Campaigns, `+`) and copy the number after `pt=`
- `web_home` (the home page with no UTM values) and `web_qr` are the site's
  own, and never replace the visitor's source

## Go live

1. While the store listings are not live, `data-soon` on `<html>` (in
   `index.html` and `app.html`) greys the store buttons and shows "Coming
   soon". Remove it on launch day, and make the QR beside the store buttons
   on the home and download pages (shown to visitors on a computer, hidden
   while `data-soon` is set) in this folder:

   ```sh
   npx -y qrcode@1.5.4 -t svg -e M -q 2 -d 1b1c1f -l ffffff \
     -o qr-app.svg "https://<your site>/app?utm_source=web_qr"
   ```

   Then check `index.html` and `app.html` on a computer show it, at
   148px, a multiple of its 37 modules; a longer URL makes more modules, so
   set the size to the next multiple of the count.

   App banners on phones, the same day (the `web-app-install-banner` skill):

   - [ ] App Store live: add
     `<meta name="apple-itunes-app" content="app-id=<APP_STORE_ID>">` after
     the viewport tag of every page but `open.html`. Safari on an iPhone or
     iPad then shows Apple's own banner. Not before: the id must be live.
   - [ ] Any store live: an install bar for Android and the other iPhone
     browsers, which show no banner of their own, in the app's own color. It
     is new UI, so mock it up first.
2. Host on any static host that serves `/privacy` from `privacy.html` and
   `404.html` for unknown paths. Cloudflare: `npx wrangler@4 deploy` in this
   folder, with the domain in `wrangler.jsonc` (`routes`); it reads
   `_headers` too. GitHub Pages also works as is. Firebase Hosting needs
   `"cleanUrls": true`. Serve it at the root of its domain (not
   `user.github.io/repo/`): `404.html` links from `/`.
3. Open `/does-not-exist` and check it answers 404, not the home page.
4. With app links: `/.well-known/apple-app-site-association` must answer
   200 with no redirect, as `application/json`. `_headers` sets that type
   on Cloudflare Pages; on another host, set it there (GitHub Pages cannot:
   `.nojekyll` only lets it serve the `.well-known` folder). On Android,
   check with
   `adb shell pm get-app-links <package>` (`verified`).

Each page has a strict Content-Security-Policy in a `<meta>` tag: scripts
and styles only from the site itself, so no inline `<script>` or `style=""`.
The one exception is `static.cloudflareinsights.com`, for Cloudflare Web
Analytics: Cloudflare adds its script to each page by itself, and it posts to
`/cdn-cgi/rum` on the site (`connect-src 'self'`). `open.html` leaves at once,
so it does not allow the script. It uses no cookies and
shows visits, pages, referrers and countries, but no UTM values: Cloudflare
dashboard, Analytics, Web analytics. On another host, take it out of the
policies and of `privacy.html`.
