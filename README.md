# Flutter App Template

![Flutter App Template: the settings and account screens in light and dark](docs/banner/banner.png)

A starting point for Flutter apps on Android, iOS and web, with the parts
most store apps need already wired, each behind a switch. Keep what the app
uses, switch off the rest, and remove it before the first release
(`FEATURES.md`). Built from the shared parts of shipped apps.

## What's inside

| Area | Parts |
|---|---|
| Base | Layers checked by the analyzer (`import_rules`), `.env` config, feature switches, splash and start-up error screen with Try again, theme and language (English, Vietnamese), go_router, welcome pages, a Dev tools page in debug builds |
| Firebase | Crash reports, analytics and performance behind one "Share usage data" switch; Remote Config that can only switch features off; In-App Messaging; FCM push |
| Money | AdMob (banner, interstitial, rewarded, native) with Google's consent form and the iOS tracking prompt; RevenueCat Pro, Remove Ads and consumables |
| Accounts | Supabase: email code, Google and Apple sign-in, profile and photo, Delete account (Edge Function that also revokes Apple tokens), RLS tests |
| Growth | In-app (waits for a stale update) and forced update, review prompt, share sheet with a QR, daily reminder, app icon shortcuts, app links, feedback with device details, a No connection bar |
| Tools | `tool/new_app.sh` (rename once), `tool/release.sh`, store screenshots, icons and splash, a landing site with privacy and terms, skills for coding agents |

Every service has a version that does nothing or keeps data in memory, so
the app runs with an empty `.env` and the tests need no network.

## Requirements

- Flutter 3.50.1 (Dart 3.14) or newer, stable channel
- Xcode for iOS; the Android SDK, with the NDK for the release checks
- Only for the backend: the Supabase CLI, Deno (function tests) and
  Postgres (`tool/schema/check.sh`)

## Start a new app

Press **Use this template** on GitHub, then follow `docs/NEW_APP.md`:
`tool/new_app.sh` renames the ids once, then you keep only the features the
app uses.

To try the template itself:

```sh
flutter pub get
flutter run
```

Fill in `.env` with the public values you use (`.env.example` documents
the keys; `.env` is tracked and bundled). An empty value turns off the feature that needs it. Build with
`--dart-define=SAMPLE_DATA=true` to ignore `.env` and keep everything in
memory (store screenshots, demos). It starts past the welcome pages.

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

The Remote Config value `ads_config` (type JSON) picks which ads show where,
with no release. All of them are on by default; send only what changes, or:

```json
{
  "global_enabled": true,
  "banner": {"enabled": true, "placements": {"home": true}},
  "native": {"enabled": true, "placements": {}},
  "interstitial": {"enabled": true}
}
```

Each place with a slot is a value of `AdSpot`
(`lib/src/domain/ads/ads_config.dart`): a new slot gets its own there and in
this JSON. A phone fetches a new value at most every 12 hours and uses it from
the next launch.

`AdBannerSlot` keeps its room while ads are on, filled or not, so the
screen never jumps when a banner comes or goes. One that did not fill is
asked for once more after 5 seconds, then when the app comes back. Pro (or
Remove Ads) removes banners, native ads and interstitials. Rewarded ads stay and the SDK still
starts: a reward always needs the ad, or a paying user gets unlimited
rewards.

`.env` holds `KEY=value` lines only, with no comments: the iOS release
build reads it as Xcode build settings for the AdMob app id.

AdMob console steps (link Android and iOS to Firebase, one European
regulations message can serve every app, `landing/app-ads.txt`, test
devices): the `admob-ads-launch` skill.

## Purchases

Pro runs through RevenueCat when the platform's public SDK key is in
`.env`. Settings shows a Pro row that opens the paywall, and ads stop
while Pro. Set up the products, an offering and the entitlement
(`REVENUECAT_ENTITLEMENT`, default `pro`) in RevenueCat first; the
paywall lists the current offering's packages with the store's prices.
Pro is saved on the device with its expiry, so it holds offline.

A one-time Remove Ads is the same entitlement with one lifetime package in
the offering. It needs no `TERMS_URL` (no renewal): drop it from
`AppEnv._hasConfigFor` and the paywall.

Consumables (packs of coins or credits): put their packages in an offering
of their own, list them with `loadConsumables(offering)` and sell them with
`buyConsumable`. What a purchase gives comes only through
`deliverConsumables(productIds, deliver)`, set once in `createAppServices`:
`deliver` saves the reward and is called once per purchase, also at a later
start for one paid while the app was closed. A purchase is handed out only
on the install that started it, never from a restore or another device.
With no server, a reinstall loses what was bought. The handed out
purchases are kept in the `purchases.` store, which Reset settings keeps.

Product IDs: one per plan on both stores, starting with the app id
(`<bundle_id>.pro_monthly`, Play base plan `monthly-autorenew`), never a
bare `monthly` or `lifetime`. App Store product IDs are unique across the
whole developer account, not per app, and no ID can be renamed or reused
after deletion on either store. A clash with another app on the account
is refused at creation, and one with the account an app moves to blocks
the App Transfer for good. Play takes periods too (40 characters at most
for a subscription).

Remote Config cannot switch purchases off: people who paid would lose Pro
and Restore. To stop selling, remove the product in the store.

RevenueCat gets the Firebase Analytics app instance id at each start while
the user shares usage data, so a purchase leads to its usage. Do not turn on
RevenueCat's own Firebase integration for this: it logs purchases to
Analytics a second time.

It also gets the email of the signed-in account, to find who bought. Delete
Account removes our own data only: RevenueCat keeps the customer, with the
email and the purchases. The privacy page has to say so.

Store and RevenueCat setup (products, the Play service account, developer
notifications, license testers): the `revenuecat-iap-launch` skill.

## Accounts

Sign-in, profile (name and photo) and Delete account run on Supabase when
`SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` are in `.env`. Without them,
debug builds sign in on an in-memory fake (any code but `000000`) and
release builds have accounts off. Settings shows Sign in, then Account.

1. Create a Supabase project and put its URL and publishable key in `.env`.
2. Apply the schema: `supabase link --project-ref <ref>`, then
   `supabase db push` (`supabase/migrations`: profiles, the `avatars`
   bucket, `set_avatar`).
3. Deploy the function: `supabase functions deploy delete-account`.
4. Email code: the templates in `supabase/templates` carry the code, and
   `supabase config push` sends them with `otp_length = 6`. On the free
   plan, set up a custom SMTP first: the default sender keeps the stock
   templates, which have a link but no code.
5. Google, in Google Cloud (Auth Platform, Clients):

   | Client | Used for | Where it goes |
   |---|---|---|
   | Web | the id token's audience on every platform | `GOOGLE_WEB_CLIENT_ID`; Supabase, Auth, Google: Client ID and secret |
   | iOS | the sign-in sheet on iOS | `GOOGLE_IOS_REVERSED_CLIENT_ID` (iOS URL scheme); its id in Supabase's Authorized Client IDs |
   | Android | lets the app ask; package name and SHA-1 of each signing key (debug, upload, Play app signing) | nowhere in the app |

   Google is shown on Android and iOS only, and only with these set.
6. Apple (iOS): turn on Sign in with Apple for the App ID (the
   entitlement is in `ios/Runner/Runner.entitlements`), and in Supabase,
   Auth, Apple, add the bundle id to Client IDs. Apple is shown on iOS
   only, and always with Google there (App Store guideline 4.8).

Checks: `tool/schema/check.sh` loads the migrations into a throwaway
Postgres and runs the RLS tests in `tool/schema/rls_tests.sql` (needs
`initdb`, `pg_ctl` and `psql`, or `PG_BIN`). `deno test` in
`supabase/functions/delete-account` tests the function.

Delete account asks for a sign-in from the last 10 minutes: the app asks
the user to sign in again, then deletes. The function removes the photos,
then the user; the profile goes with it.

An Apple user on iOS first sees Apple's sheet: its fresh code lets the
function revoke the user's Apple tokens (App Store guideline 5.1.1(v)) and
counts as signing in again. Set these function secrets once:

```sh
supabase secrets set APPLE_TEAM_ID=<team id> APPLE_KEY_ID=<key id> \
  APPLE_BUNDLE_ID=<bundle id> APPLE_PRIVATE_KEY="$(cat AuthKey_<key id>.p8)"
```

The key is a Sign in with Apple key (Apple Developer, Keys) for the App ID;
never put it in `.env`. Without the secrets the account is still deleted
and the Apple ID keeps the app in its list. Keep manual identity linking
off (the default): the function trusts the Apple IDs linked to the user.

## Push

With Firebase set up, the app gets an FCM token on every start
(unless the user turned Notifications off), so the
Firebase console's campaigns reach it. Signed-in users' tokens are saved in
Supabase (`push_tokens`), and a sign-out removes the device's one. The app
asks to notify once, on its second start; Settings has a
Notifications switch: off deletes the device's token, here and in Supabase.

1. iOS: create an APNs key (.p8) in Apple Developer, Keys, and upload it
   in Firebase, Project settings, Cloud Messaging. Turn on Push
   Notifications for the App ID. `Runner.entitlements` has
   `aps-environment`; Xcode sets it to production when exporting for the
   App Store.
2. Apply the `push_tokens` migration (`supabase db push`).
3. Set the function's secrets and deploy it. Neither goes in `.env` or
   the app:

   ```sh
   supabase secrets set SEND_PUSH_SECRET="$(openssl rand -hex 32)"
   supabase secrets set FCM_SERVICE_ACCOUNT="$(cat service-account.json)"
   supabase functions deploy send-push
   ```

   The service account key comes from Firebase, Project settings, Service
   accounts. Delete the downloaded file once the secret is set.
4. Send from a server or a cron job, never from the app:

   ```sh
   curl -X POST "$SUPABASE_URL/functions/v1/send-push" \
     -H "Authorization: Bearer $SEND_PUSH_SECRET" \
     -H 'Content-Type: application/json' \
     -d '{"user_ids": ["<uuid>"], "title": "Hi", "body": "News", "route": "/settings"}'
   ```

   It answers `{"sent", "failed", "removed"}`; tokens FCM reports gone are
   deleted. `route` opens that screen on a tap when it is in `pushRoutes`.

`deno test -A` in `supabase/functions/send-push` tests the function.

## Release

Once per app:

1. Android upload key, kept out of git (Play App Signing holds the app key,
   so a lost upload key can be reset in Play Console):

   ```sh
   keytool -genkey -v -keystore ~/keys/<app>-upload.jks -keyalg RSA \
     -keysize 2048 -validity 10000 -alias upload
   ```

   Then `android/key.properties` (git-ignored):

   ```properties
   storePassword=<password>
   keyPassword=<password>
   keyAlias=upload
   storeFile=/Users/<you>/keys/<app>-upload.jks
   ```

2. iOS: in Xcode, Runner, Signing & Capabilities, pick your team with
   automatic signing (the template has none set), and sign in to that
   team's Apple ID in Xcode's settings. Create the app in App Store
   Connect with the bundle id.
3. Export compliance: `ios/Runner/Info.plist` sets
   `ITSAppUsesNonExemptEncryption` to false, right while the app only uses
   the system's HTTPS and Keychain. Encryption of its own needs true and
   Apple's questions answered.
4. Privacy manifest: `ios/Runner/PrivacyInfo.xcprivacy` lists what the
   app's own code sends (accounts, usage data). Drop the entries of the
   features you removed, then match App Privacy in App Store Connect with
   Xcode's privacy report (Archive, Generate Privacy Report).

Each release, raise the build number after `+` in `pubspec.yaml`, commit,
then:

```sh
tool/release.sh android          # upload the .aab in Play Console
tool/release.sh ios --upload     # to TestFlight
```

Both run `dart analyze` and `flutter test` first. The Android one also
checks that the native libraries fit 16 KB memory pages, as Play requires
(it needs the NDK). Run the iOS upload in your own terminal: an agent's
sandbox cannot reach the Keychain that holds the Xcode sign-in.

After the first Play upload, Play signs the app with its own key, so its
fingerprints must go where your upload key's did. In Play Console, Test
and release, App integrity, App signing, copy the key's:

1. SHA-1: into the Firebase Android app (Project settings) and into a
   Google Cloud Android client for Google sign-in (Accounts, step 5).
2. SHA-256: into `landing/.well-known/assetlinks.json` for app links,
   then deploy the site.

Without them, Google sign-in and app links work in your own builds but not
in the one from Play.

## Store screenshots

```sh
flutter devices                  # pick a simulator or phone
tool/screenshots.sh <device id>
```

It runs `integration_test/screenshots_test.dart` on the sample data build
and saves each screen in `_shots`, in every app language, as
`screenshots/<platform>/<language>/<name>.png`. Edit `_shots` for the app's
screens, run once per store size, and commit the images with the test.
The status bar area stays empty: the shot holds the Flutter view only.
Android is not checked yet.

## Icons and splash

`tool/branding.sh` makes the launcher icons and the native splash screens
from `assets/branding` (Flutter's icon for now). See
`assets/branding/README.md`.

## Landing site

`landing/` holds the home page, the download page for `SHARE_URL`, and the
privacy and terms pages for `PRIVACY_URL` and `TERMS_URL`. See
`landing/README.md`.

## Docs

- `docs/NEW_APP.md`: start a new app from this template (rename, then trim)
- `AGENTS.md`: layers, commands, how to add a service or a feature switch
- `FEATURES.md`: each feature's config, packages and what to remove
- `docs/STATE_MANAGEMENT.md`: plugging in Bloc or Riverpod
- `docs/ANALYTICS.md`: the app's analytics events and their params
- `docs/BOILERPLATE_PLAN.md`: plan and progress, with what is not yet
  tried on a device with real accounts
- `test/README.md`: running the tests and coverage

## Coding agents

`AGENTS.md` (read by Claude Code through `CLAUDE.md`) holds the rules an
agent needs. `.claude/skills` holds skills copied from
[indie-app-skills](https://github.com/sown-oss/indie-app-skills) (MIT,
`.claude/skills/LICENSE`): the store, ads, purchases and Supabase steps
behind each feature.

## License

MIT, see `LICENSE`.
