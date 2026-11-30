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
| Send feedback | `Feature.feedback` | `FEEDBACK_URL` (mailto: or a form link) | url_launcher (core) | none | Leave `FEEDBACK_URL` empty, or drop it from `appFeatures` |
| Share usage data (crash reports, analytics, performance) | `Feature.usageData`, default in `usageDataOnByDefault` | none: Firebase's config files (README) | firebase_core, firebase_analytics, firebase_crashlytics, firebase_performance | Off keys in `AndroidManifest.xml` and `Info.plist`; Gradle plugins `com.google.gms.google-services` and `com.google.firebase.crashlytics`; Xcode phases "Firebase Config" and "Crashlytics Symbols" | The packages, `lib/src/data/firebase/` adapters but the starter, the manifest and plist keys, the Crashlytics plugin and phase. An app with no ads but with Analytics removes the AD_ID permission Analytics merges in (`tools:node="remove"`). Store forms: Play Data safety (crash logs, diagnostics, app interactions, device ids) and the App Store privacy labels |
| Remote Config | `Feature.remoteConfig` | none: Firebase's config files | firebase_remote_config | none | The package and `firebase_remote_values.dart` |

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

Remote values may only tune or switch off what the reviewed build shows,
never turn on something hidden (skill `app-store-remote-config-review`).

Phases 3 to 5 (`docs/BOILERPLATE_PLAN.md`) add ads, purchases, Supabase,
update, review, reminders and push here.
