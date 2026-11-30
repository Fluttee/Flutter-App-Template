# Flutter App Template

A starting point for new Flutter apps (Android, iOS, web) with the common
parts already wired: config from `.env`, feature switches, splash and
start-up error screen, theme and language settings, gen-l10n (English,
Vietnamese), go_router, layer rules and tests. More features land phase by
phase: see `docs/BOILERPLATE_PLAN.md`.

## Start

```sh
flutter pub get
flutter run
```

Fill in `.env` with the public values you use (`.env.example` documents
the keys; `.env` is tracked and bundled). An empty value turns off the feature that needs it. Build with
`--dart-define=SAMPLE_DATA=true` to ignore `.env` and keep everything in
memory (store screenshots, demos).

## Firebase

Crash reports, analytics, performance traces and Remote Config run only
when Firebase's config files exist. Without them the app builds and runs
with those features off.

1. Create the Android and iOS apps in a Firebase project, with this app's
   ids.
2. Put `google-services.json` in `android/app/` and
   `GoogleService-Info.plist` in `ios/Runner/`, for example with
   `firebase apps:sdkconfig ANDROID <app id>` and
   `firebase apps:sdkconfig IOS <app id>`. No need to add the plist in
   Xcode: a build phase copies it into the app.
3. Both files are git-ignored. Commit them in the app's own repo if it
   should build in CI.

Crash reports, analytics and traces are sent only from release builds and
only while the user's "Share usage data" choice (`usageDataOnByDefault`)
is on. Remote Config is not covered by that switch: its fetch sends a
Firebase installation id and the app version on every build. Say so in
the privacy policy, or drop `Feature.remoteConfig`.

## Ads

AdMob runs on Android and iOS with Google's sample ids until `.env` has
the real ones (`ADMOB_*`). Debug and profile builds always show test ads.
Home asks for consent (Google's form, set up in AdMob under Privacy &
messaging), then on iOS for tracking, then starts the ads and shows a
banner. `AdNativeSlot` goes in a list; `showInterstitial` and
`showRewarded` are on `AppScope.of(context).services.ads`.

`.env` holds `KEY=value` lines only, with no comments: the iOS release
build reads it as Xcode build settings for the AdMob app id.

## Purchases

Pro runs through RevenueCat when the platform's public SDK key is in
`.env`. Settings shows a Pro row that opens the paywall, and ads stop
while Pro. Set up the products, an offering and the entitlement
(`REVENUECAT_ENTITLEMENT`, default `pro`) in RevenueCat first; the
paywall lists the current offering's packages with the store's prices.
Pro is saved on the device with its expiry, so it holds offline.

## Docs

- `AGENTS.md`: layers, commands, how to add a service or a feature switch
- `FEATURES.md`: each feature's config, packages and what to remove
- `docs/STATE_MANAGEMENT.md`: plugging in Bloc or Riverpod
- `docs/BOILERPLATE_PLAN.md`: plan and progress
