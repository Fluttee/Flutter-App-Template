# Features

What each feature needs and what to remove when an app does not use it.

Switching a feature off at run time (out of `appFeatures`, an empty `.env`
value, or Remote Config) keeps its packages and native parts in the app. Before
the first store release, remove those of every feature the app does not use,
so the app is smaller and the store forms (Data safety, privacy labels) stay
true.

## Always on (core)

| Part | Packages | Native parts |
|---|---|---|
| `.env` config | flutter_dotenv | `androidResources.ignoreAssetsPattern` in `android/app/build.gradle.kts` keeps `.env` in the APK. Web: the host must serve `assets/.env` (Firebase Hosting ignores dotfiles by default), else every feature that needs it is off |
| Router | go_router | |
| Settings (theme, language) | shared_preferences | |
| Version in Settings | package_info_plus | |
| Links (feedback, privacy, terms) | url_launcher | none: the app calls `launchUrl` only, never `canLaunchUrl`, so no `<queries>` or `LSApplicationQueriesSchemes` |
| Languages | flutter_localizations, intl | iOS `CFBundleLocalizations` in `Info.plist` lists each language |
| Internet | | `INTERNET` permission in the main `AndroidManifest.xml` |

## Optional

| Feature | Switch | `.env` | Packages | Native parts | Remove |
|---|---|---|---|---|---|
| Send feedback | `Feature.feedback`. The app version, OS and device model go in the mail body, or in a form field | `FEEDBACK_URL` (mailto: or a form link). `FEEDBACK_DETAILS_FIELD` (a Google Form `entry.<number>`) for a form | url_launcher (core), device_info_plus | none | Leave `FEEDBACK_URL` empty, or drop it from `appFeatures`. Without it, remove device_info_plus, `lib/src/domain/feedback/`, `lib/src/data/feedback/` and `send_feedback.dart` |
| Share usage data (crash reports, analytics, performance) | `Feature.usageData`, default in `usageDataOnByDefault` | none: Firebase's config files (README) | firebase_core, firebase_analytics, firebase_crashlytics, firebase_performance | Off keys in `AndroidManifest.xml` and `Info.plist`; Gradle plugins `com.google.gms.google-services` and `com.google.firebase.crashlytics`; Xcode phases "Firebase Config" and "Crashlytics Symbols" | The packages, `lib/src/data/firebase/` adapters but the starter, the manifest and plist keys, the Crashlytics plugin and phase. An app with no ads but with Analytics removes the AD_ID permission Analytics merges in (`tools:node="remove"`). Store forms: Play Data safety (crash logs, diagnostics, app interactions, device ids) and the App Store privacy labels |
| Remote Config | `Feature.remoteConfig` | none: Firebase's config files | firebase_remote_config | none | The package and `firebase_remote_values.dart` |
| Ads | `Feature.ads`, gap in `interstitialGap` | `ADMOB_ANDROID_*`, `ADMOB_IOS_*` (app id and banner, interstitial, rewarded, native unit ids). Empty: Google's sample ids. Debug and profile builds always use the samples | google_mobile_ads (UMP comes with it) | Android: `com.google.android.gms.ads.APPLICATION_ID` and the native validator flag in `AndroidManifest.xml`, the `.env` reading, `adMobAppId` placeholders and `androidx.work:work-runtime` in `build.gradle.kts`. iOS: `GADApplicationIdentifier`, `GADNativeAdValidatorEnabled`, `NSUserTrackingUsageDescription` and `SKAdNetworkItems` in `Info.plist`, `GAD_APP_ID` and the `.env` include in `ios/Flutter/*.xcconfig`, the `app/att` channel in `AppDelegate.swift` | The package, `lib/src/data/ads/`, `lib/src/core/ads/`, `lib/src/presentation/ads/`, `lib/src/app/google_ad_views.dart`, the banner on Home, the Ads part of Dev tools, every native part listed. Store forms: Play "Contains ads", Data safety (device ids, app interactions), the advertising ID declaration; App Store privacy labels (identifiers, usage data used for third-party ads), and Age Rating "Advertising: Yes" |
| Purchases (Pro) | `Feature.purchases` | `REVENUECAT_ANDROID_KEY`, `REVENUECAT_IOS_KEY` (public SDK keys), `REVENUECAT_ENTITLEMENT` (default `pro`), plus `PRIVACY_URL` and `TERMS_URL` (the paywall must link them). A `test_` key runs in debug builds only | purchases_flutter (Swift Package Manager on iOS, minSdk 24) | none beyond the package: Play Billing comes with it | The package, `lib/src/data/purchases/`, the paywall (`features/pro/`, `AppRoutes.pro`), the Pro row in Settings, `removeAdsWhilePro`. Store forms: Play Data safety (purchase history), App Store privacy labels (purchases) |
| Accounts (sign-in, profile, delete) | `Feature.account` | `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`; for Google `GOOGLE_WEB_CLIENT_ID` and `GOOGLE_IOS_REVERSED_CLIENT_ID`; function secrets `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_BUNDLE_ID`, `APPLE_PRIVATE_KEY` revoke Apple tokens on delete. Empty: an in-memory fake in debug builds, off in release builds | supabase_flutter, google_sign_in, sign_in_with_apple, flutter_secure_storage (Keychain session on iOS and macOS), crypto (nonces), image_picker (photo) | iOS: `Runner.entitlements` (Sign in with Apple) and `CODE_SIGN_ENTITLEMENTS` in the project, `CFBundleURLTypes` with `$(GOOGLE_URL_SCHEME)` in `Info.plist`, `GOOGLE_URL_SCHEME` in `ios/Flutter/*.xcconfig`. Backend: `supabase/` and `tools/schema/` | The packages, `lib/src/domain/account/`, `lib/src/data/account/`, `features/account/`, the routes `signIn` and `account`, the Settings row, `assets/images/google_g.png`, the native parts listed, `supabase/` and `tools/schema/`. Without Google, drop google_sign_in and the URL scheme; without Apple, sign_in_with_apple and the entitlement. Store forms: Play Data safety (email, name, photos, user ids), the account deletion URL; App Store privacy labels (contact info, user content) |
| Share app | `Feature.shareApp` | `SHARE_URL`: the download page, which sends each platform to its store. It gets `utm_source=app_qr` from the QR and `app_share` from a copied or shared link | share_plus, pretty_qr_code | none | The packages, `lib/src/core/share/`, `features/share/`, the Settings row |
| Rating prompt and Rate app | `Feature.review` | `APP_STORE_ID` for the Rate app row on iOS (Android finds the Play page itself) | in_app_review | none | The package, `lib/src/domain/review/`, `lib/src/data/review/`, the Settings and Dev tools rows, the `reviewPrompter.moment()` calls |
| Updates (check, background download, forced update) | `Feature.update` | none: the stores find the app by its package name or bundle id. Remote Config `min_build_android`, `min_build_ios` | in_app_update_flutter (Play app-update library on Android, Swift Package on iOS 13+), url_launcher (core) for the Play page fallback | none | The package, `lib/src/core/update/`, `lib/src/domain/update/`, `lib/src/data/update/`, `features/update/`, the Settings row, the daily check in Home, the gate in `App`'s builder |
| Daily reminder | `Feature.reminders` | none | flutter_local_notifications, timezone, flutter_timezone | Android: `RECEIVE_BOOT_COMPLETED`, `SCHEDULE_EXACT_ALARM` and the two `com.dexterous` receivers in `AndroidManifest.xml`, `res/drawable/ic_notification.xml` with `res/raw/keep.xml`, core library desugaring and `compileSdk = 37` in `build.gradle.kts`. iOS: the `UNUserNotificationCenter` delegate in `AppDelegate.swift` | The packages, `lib/src/domain/reminders/`, `lib/src/data/reminders/`, `features/reminders/`, the Settings row, the restore in Home, the native parts listed (keep `lib/src/data/notifications/`, the icon, desugaring and the delegate if push stays). Store forms: Play's exact alarm declaration (`SCHEDULE_EXACT_ALARM`) |
| Push | `Feature.push`, routes a push may open in `linkRoutes` (`router/link_routes.dart`) | none in `.env`. Firebase's config files. Sending to users needs Supabase (accounts) and the function secrets `SEND_PUSH_SECRET`, `FCM_SERVICE_ACCOUNT` (README), never in `.env` | firebase_messaging, flutter_local_notifications (shown in the foreground on Android) | Android: `firebase_messaging_auto_init_enabled` and the `default_notification_icon` and `default_notification_channel_id` meta-data in `AndroidManifest.xml`, the icon. iOS: `aps-environment` in `Runner.entitlements`, `FirebaseMessagingAutoInitEnabled` in `Info.plist`, the APNs key in Firebase. Backend: the `push_tokens` migration and `supabase/functions/send-push` | The package, `lib/src/domain/push/`, `lib/src/data/push/`, `features/push/`, the Settings row, the push parts of Home and `startApp`, the native parts listed, the migration and the function. Store forms: Play Data safety (device ids for push), App Store privacy labels (device ID) |
| App icon shortcuts | `Feature.shortcuts`, the items in `app_shortcuts.dart` (type to route, Android titles and icons) | none | quick_actions | iOS: `UIApplicationShortcutItems` in `Info.plist` (SF Symbols) and the titles in `vi.lproj/InfoPlist.strings`. Android: `res/drawable/ic_shortcut_*.xml` and `res/raw/shortcuts_keep.xml` (the shrinker would drop the icons) | The package, `lib/src/domain/shortcuts/`, `lib/src/data/shortcuts/`, `app_shortcuts.dart`, the shortcut parts of Home, the native parts listed |
| App links | `Feature.appLinks`, links `https://<host>/open?screen=<name>` open a screen of `linkRoutes` | `APP_LINK_HOST` (a bare domain). The domain serves `landing/.well-known` with the app's signing key fingerprints and Team ID (`landing/README.md`) | app_links | Android: the `/open` intent filter and `flutter_deeplinking_enabled` in `AndroidManifest.xml`, the `appLinkHost` placeholder in `build.gradle.kts`. iOS: `com.apple.developer.associated-domains` in `Runner.entitlements` (a paid team), `APP_LINK_DOMAIN` in `ios/Flutter/*.xcconfig`, `FlutterDeepLinkingEnabled` in `Info.plist` | The package, `lib/src/core/links/`, `lib/src/domain/links/`, `lib/src/data/links/`, the link part of Home, the native parts listed, `landing/.well-known`, `landing/open.html` |
| In-app messages | `Feature.inAppMessages`. Campaigns in Firebase Console (Messaging, In-App) on the custom trigger `home_open`: shown on Home from the second start, once Home is on top, after the start prompts. Off while the user does not share usage data. Use only this trigger: an `app_launch` or `on_foreground` campaign can show before the app suppresses it | none: Firebase's config files | firebase_in_app_messaging | `firebase_inapp_messaging_auto_data_collection_enabled` in `AndroidManifest.xml`, `FirebaseInAppMessagingAutomaticDataCollectionEnabled` in `Info.plist` (nothing fetched until the app starts it) | The package, `lib/src/domain/messages/`, `lib/src/data/messages/`, the popup part of Home, the native keys. Store forms: Play Data safety (device ids), App Store privacy labels (device ID) |
| No connection bar | `Feature.connectionBar`. A bar above every screen while the device has no network (no check that a server answers) | none | connectivity_plus | none | The package, `lib/src/domain/network/`, `lib/src/data/network/`, `connection_bar.dart` and its part of `app.dart` |

Without any Firebase feature, also remove firebase_core, the Google
services Gradle plugin, the "Firebase Config" phase and
`firebase_starter.dart`.

### Remote Config keys

A launch uses the values the previous launch fetched (at most every 12
hours in release builds), so a change reaches most users on their second
launch.

| Key | Type | Effect |
|---|---|---|
| `off_<feature>` (Dev tools lists each one) | bool | true switches that feature off. It can never switch on a feature that is off in code or missing its config |
| `min_build_android`, `min_build_ios` | int | A build number below it shows only the Update screen. Positive values only. Raise the iOS one only once a build with a higher version name is live: the App Store compares version names. `off_update` lifts the gate. The iOS gate needs `APP_STORE_ID` |

Remote values may only tune or switch off what the reviewed build shows,
never turn on something hidden (skill `app-store-remote-config-review`).

Phase 5 (`docs/BOILERPLATE_PLAN.md`) adds reminders and push here.
