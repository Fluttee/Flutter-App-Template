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

## Optional

| Feature | Switch | `.env` | Packages | Native parts | Remove |
|---|---|---|---|---|---|
| Send feedback | `Feature.feedback` | `FEEDBACK_URL` (mailto: or a form link) | url_launcher (core) | none | Leave `FEEDBACK_URL` empty, or drop it from `appFeatures` |

Phases 2 to 5 (`docs/BOILERPLATE_PLAN.md`) add Firebase, ads, purchases,
Supabase, update, review, reminders and push here.
