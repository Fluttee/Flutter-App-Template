# Landing site

Plain static files, no build step: a home page, the download page the app
shares, privacy, terms and a 404. The look is a placeholder: design each
app's page before launch (the `app-design-workflow` skill), and check SEO
with `landing-page-seo`.

| File | Served at | App setting (`.env`) |
|---|---|---|
| `index.html` | `/` | |
| `app.html` | `/app` | `SHARE_URL`: a phone goes straight to its store, and Play gets the link's `utm_source` as the install referrer |
| `privacy.html` | `/privacy` | `PRIVACY_URL` |
| `terms.html` | `/terms` | `TERMS_URL` |

## Fill in

`tool/new_app.sh` already put in the app name and the Android id. Replace the
rest in every file (`rg -n "App Name|example.com|com.example.app|id0000000000|todo" landing`):

- `App Name`, `example.com`, `email@example.com`
- `com.example.app` (the Android id) and `id0000000000` (`APP_STORE_ID`)
- Each `class="todo"` part, then delete the sections of features the app
  does not use (marked `Feature.x`)
- The year in the footer and `lastmod` in `sitemap.xml`

The privacy and terms pages are a starting point, not legal advice.

## Go live

1. While the store listings are not live, `data-soon` on `<html>` (in
   `index.html` and `app.html`) greys the store buttons and shows "Coming
   soon". Remove it on launch day.
2. Host on any static host that serves `/privacy` from `privacy.html` and
   `404.html` for unknown paths: Cloudflare Pages and GitHub Pages do both
   as is. Firebase Hosting needs `"cleanUrls": true`. Serve it at the root
   of its domain (not `user.github.io/repo/`): `404.html` links from `/`.
3. Open `/does-not-exist` and check it answers 404, not the home page.

Each page has a strict Content-Security-Policy in a `<meta>` tag: scripts
and styles only from the site itself, so no inline `<script>` or `style=""`.
