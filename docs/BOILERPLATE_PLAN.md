# Boilerplate plan

Goal: start a new Flutter app fast with most features already wired, then
switch off what the app does not use. Built from the shared parts of three
shipped apps (an offline Bloc app, two online Riverpod apps on Supabase).

## Decisions (2026-11-30)

| Topic | Decision |
|---|---|
| State management | Not fixed. Core is plain Dart. Pick Bloc or Riverpod per app with the `flutter-state-management-choice` skill before the first screen. |
| Turning features off | At run time only: Noop services. No removal script. `FEATURES.md` lists what to remove by hand before the first store submission. |
| Platforms | Android, iOS, web. Desktop later. |
| Feedback | A mail or Google Form link (`FEEDBACK_URL`). A built-in backend only when an app needs it. |
| Push | The app always registers the FCM token. Sending through a Supabase Edge Function only when Supabase is on. |
| Local storage | Key-value (shared_preferences) in the base. A database (Hive CE, sqflite, drift) per app. |
| Languages | English (template, fallback) and Vietnamese. |
| State examples | Docs plus one small example for Bloc and one for Riverpod. |

## Architecture

```text
lib/
  main.dart
  l10n/                    ARB files, generated code in l10n/generated/
  src/
    core/                  Plain Dart shared by every layer: env, feature flags
    domain/                Interfaces and Noop versions. No Flutter, no vendor SDK
    data/                  Vendor adapters (shared_preferences, Firebase, Supabase...)
    app/                   Wiring: the only place that imports data/
    presentation/          Widgets, screens, router, theme, l10n helpers
```

- Each service: `XService` interface and `NoX` in `domain/`, the real one in
  `data/`, chosen in `app/create_app_services.dart`.
- The `import_rules` analyzer plugin enforces the layers. Run `dart analyze`:
  `flutter analyze` skips plugins.
- A feature is on when all three agree:
  1. its default in `lib/src/core/features/app_features.dart`,
  2. its keys are set in `.env`,
  3. Remote Config has not switched it off (it can only switch off).

## Phases

Each phase builds, passes its tests and lands in small commits.

### Phase 0: skeleton and rules

- [x] Project skills from 1AppFlow in `.claude/skills/` and `tool/sync_skills.sh`
- [x] This plan
- [x] Layers, `import_rules`, `AGENTS.md`, `FEATURES.md`
- [x] `.env` loading, `SAMPLE_DATA` build, feature flags
- [x] `AppServices` wiring

### Phase 1: core app

- [x] Flutter splash, start-up error screen with Try again
- [x] Theme (light, dark, system), language (system, en, vi), saved in settings
- [x] gen-l10n with material_ui delegates
- [x] go_router: Home, Settings, Dev tools (debug and profile only)
- [x] Settings: theme, language, feedback link, privacy and terms links, version
- [x] Tap outside a text field hides the keyboard
- [x] Test helpers, widget and unit tests
- [x] `docs/STATE_MANAGEMENT.md` with the Bloc and Riverpod examples
- [x] Native splash and launcher icons (flutter_native_splash, flutter_launcher_icons,
      `tool/branding.sh`); Flutter's icon until an app has its own
- [x] Android navigation bar in the page color, no scrim (`systemBarsStyle`,
      `NormalTheme` in the four `values*` styles). Cold starts checked in
      light and dark on an Android 13 phone with 3 buttons (2026-11-30)
- [ ] Navigation bar still to check: Android 15+ with 3 buttons, gesture
      navigation, the share and account sheets on a device
- [x] Web colors (2026-12-14): the theme surface in `web/manifest.json` and
      a light and a dark `theme-color` in `web/index.html`, checked by
      `native_splash_test.dart`. `tool/branding.sh` keeps `manifest.json` as
      is, so a color change edits it by hand

### Phase 2: Firebase

- [x] `INTERNET` permission in the main Android manifest (the template had it
      in debug and profile only)
- [x] Firebase start only when its config files exist (Gradle plugins applied
      only then, the iOS plist copied by a build phase)
- [x] Analytics, Crashlytics, Performance behind one "Share usage data" switch
- [x] Remote Config: off-only switches per feature, last fetched values used at start
- [ ] Check on a device with a real Firebase project: reports and screens in
      the console, dSYM and mapping uploads

### Phase 3: ads and purchases

- [x] AdMob banner, interstitial, rewarded, native; UMP consent; ATT on iOS
- [x] Test ad ids by default, real ids from `.env` into manifest and xcconfig placeholders
- [x] RevenueCat paywall and entitlement, ads off while entitled
- [ ] Check on a device with a real AdMob app and RevenueCat project: the
      consent form, the ATT prompt, test ads, a sandbox purchase and restore.
      Seen in a shipped game built on the template (2026-12-15): real banner
      and native ads, gone once Remove Ads is bought. Left: the consent
      form, the ATT prompt, a real rewarded ad, restore
- [x] Vietnamese ATT prompt and display name: `vi.lproj/InfoPlist.strings`
      in the Runner target (the ATT text itself not seen on a device yet)
- [x] From the first app built on the template (2026-12-11): Pro keeps
      rewarded ads (a reward without the ad made rewards unlimited), the
      banner keeps its room so the screen does not jump, consumables with
      a per-install delivery log, a one-time Remove Ads documented
- [ ] Consumables still to check on devices: a purchase moved between two
      phones on one store account (sandbox), a pending payment on Play

### Phase 4: Supabase

- [x] Auth: email code, Google, Apple; session kept in the keychain
- [x] Profile and avatar, account deletion (Edge Function)
- [x] `supabase/` migrations, Edge Functions, RLS test harness
- [x] Fake repositories when Supabase keys are empty
- [ ] Check on a device with a real Supabase project: the code email,
      Google on Android and iOS, Apple on iOS, a photo upload, Delete
      account after the 10 minutes (asks to sign in again)
- [x] Delete account with Sign in with Apple: a fresh code from Apple's
      sheet, the function revokes the token (guideline 5.1.1(v), TN3194).
      Not tried against Apple with a real Apple ID yet
- [x] Android Auto Backup leaves out the session file
      (`res/xml/data_extraction_rules.xml`, `backup_rules.xml`): a new phone
      starts signed out, settings are restored

### Phase 5: growth and notifications

- [x] In-app update and force update
- [x] Store review prompt
- [x] Share app sheet
- [x] Local reminders (flutter_local_notifications)
- [x] FCM push: token always, `send-push` Edge Function when Supabase is on
- [ ] Check push on devices with a real Firebase project: the APNs key,
      a push in the foreground and background, a tap that opens its route.
      Seen in that game on an Android phone (2026-12-23, its own copy of the
      code): a push from the Firebase console, its tap opens the page with
      the app open, in the background and closed. Left: a real iPhone, and
      `send-push`
- [x] App icon shortcuts (quick_actions)
- [x] App links on the app's domain (app_links, `landing/.well-known`)
- [x] The app's own link scheme, on by default (2026-12-16): an App Store
      In-App Event needs a deep link, and an app without one had to ship a
      new version first. Checked on an iOS simulator (debug): cold, after the
      welcome pages, warm, an unknown page
- [x] Firebase In-App Messaging on Home's `home_open` trigger
- [x] Feedback with the app version, OS and device model
- [x] No connection bar (connectivity_plus)
- [x] Welcome pages on the first start
- [x] Checked on an Android 13 phone (2026-11-30, debug): the welcome
      pages, an app link cold (waits for the pages) and warm (domain
      approved by hand), the feedback mail with the device lines, the No
      connection bar going on and off
- [ ] Still to check: a link on the app's scheme on Android, an app link
      verified by the domain's files, the Vietnamese shortcut titles on iOS.
      Seen in that game on an Android phone, its own copy of the code: links
      on its scheme, cold and warm (2026-12-23), a real IAM campaign on
      `home_open` (2026-12-24)

### Phase 6: tooling

- [x] New app flow: GitHub template, then `tool/new_app.sh` (package_rename
      for the platforms; Apple ids in camelCase, since it does not check `_`)
- [x] Release script (`tool/release.sh`), Android upload key from
      `android/key.properties`
- [x] Store screenshot tool (`tool/screenshots.sh`); Android not run yet
- [x] Landing site skeleton (`landing/`): home, download page, privacy,
      terms, 404; design and legal text per app
- [x] From the first app built on the template (2026-12-11):
      `tool/new_app.sh` renames `package:` imports in `tool/` too, a Drop a
      feature checklist and App data in `AGENTS.md`, `AppEvents` with
      `docs/ANALYTICS.md`, a native splash test that allows one theme
- [ ] Desktop (later)

### Phase 7: public repo (2026-12-14)

From the apps built since the template (an offline Bloc app, two online
Riverpod apps, a game built on the template) and the skills repo:

- [x] MIT `LICENSE`, the skills' license next to the copied skills
- [x] No Apple team in the Xcode project: each app picks its own
- [x] One tool folder (`tool/schema`), `tool/coverage.sh`, no leftover
      code generator config
- [x] No CI: removed 2026-12-25, checks run on the Mac before a push
- [x] `AppColors` theme extension (success, warning): every shipped app wrote
      its own
- [x] README for people new to the template: what's inside, requirements,
      coding agents, license
- [x] Remote Config can no longer switch purchases off (payers lost Pro and
      Restore in a shipped app)
- [x] `ReviewPrompter` queues per store: a static queue hung later tests
- [x] Ads: consent withdrawn in the privacy options form stops the ads;
      the interstitial gap starts when one is shown
- [x] iOS: `ITSAppUsesNonExemptEncryption` false, `PrivacyInfo.xcprivacy`
      for what the app's own code sends
- [x] Landing: `wrangler.jsonc` for Cloudflare, `app-ads.txt` placeholder
- [x] `tool/release.sh android` checks 16 KB page alignment
- [x] README: fingerprints of Play's signing key after the first upload,
      the skills for AdMob and RevenueCat console steps
- [x] `review_prompt` event (2026-12-29): each good moment with its source
      and what held the ask back, to tune the counts. From the same game
- [ ] iOS privacy manifest: compare Xcode's privacy report of an archive
      with a real app's App Privacy answers
- [ ] Candidates, not built: a What's New sheet after an update (skill
      `flutter-whats-new-sheet`), `?from=app` on site links when the site
      has a donate link, a reviewer sign-in recipe for Play app access,
      "signed out because" notice with return to the screen after sign-in
