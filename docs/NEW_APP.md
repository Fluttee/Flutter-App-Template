# New app from the template

## 1. Make the repo

On GitHub, open the template repo and press **Use this template**, or:

```sh
gh repo create <owner>/<repo> --private --template Fluttee/Flutter-App-Template --clone
```

## 2. Rename

```sh
tool/new_app.sh habit_log com.example "Habit Log"
```

| Part | Becomes |
|---|---|
| Android `applicationId`, `namespace`, `MainActivity` folder | `com.example.habit_log` |
| iOS and macOS bundle id (with `.RunnerTests`) | `com.example.habitLog`: Apple ids cannot hold `_` |
| Dart package (`pubspec.yaml`, `package:` imports) | `habit_log` |
| Link scheme (`app_link.dart`, `Info.plist`, `AndroidManifest.xml`) | `habitlog`, so `habitlog://open/settings` opens Settings |
| App name: Android label, iOS display name, web title, `appTitle` in the `.arb` files | `Habit Log` |
| macOS app name, iOS `CFBundleName`, Supabase `project_id` | `habit_log` |
| Landing: app name, Android and iOS ids, Cloudflare site name | `Habit Log`, the ids, `habit-log-site` |

- Platform files are changed by [package_rename](https://pub.dev/packages/package_rename), pinned in the script and run with `dart pub global`, so the app gets no extra dependency. The rest is plain `perl` in the script.
- It needs a clean git tree and runs once. At the end it lists any file that still holds a template id, and fails if there is one. A run that stops half way is undone with `git restore . && git clean -fd`.
- It refuses Dart, Java and Kotlin keywords as id parts, a Dart name that is already a dependency or that makes a link scheme the system uses (`maps`, `mailto`), and an app name with `" \ & < > { }` or a leading `@` or `?`.
- Pick the ids with care: Play and the App Store never let an app change them after the first upload.

Review `git diff`, then commit.

## 3. Make it yours

0. Write `docs/DESCRIPTION.md` (idea, scope, what never to build, phases with exit criteria) and `docs/TASKS.md` (this phase's tasks, what waits for the owner) before any screen.
1. Keep only the features the app uses in `lib/src/core/features/app_features.dart`, then remove what each one leaves behind (`AGENTS.md`, Drop a feature). The welcome pages (`onboarding`) and reminders are features too: a game often drops them. Keep the link scheme of `appLinks` in an app for the App Store, even with no domain: an In-App Event needs a deep link, and adding one after release takes a new version. Each screen a link may open goes in `linkRoutes` (`link_routes.dart`).
2. Fill `.env` with public values only (`.env.example` lists the keys). Set `FEEDBACK_URL` before the first release (`mailto:<address>?subject=<App>%20feedback`): while it is empty, Send feedback stays hidden with no warning.
3. Set up each service you kept: README sections Firebase, Ads, Purchases, Accounts and Push. Firebase apps must use the new ids. Ads: link the AdMob app to Firebase for Android and for iOS (AdMob, Settings, Linked services), or GA4 gets no ad revenue. iOS: pick your team in Xcode (Runner, Signing & Capabilities); the template has none.
4. Delete `docs/banner` (the README picture). Rewrite `README.md`, the title of `AGENTS.md`, the descriptions in `pubspec.yaml` and `web/index.html`, and the macOS copyright (`PRODUCT_COPYRIGHT` in `macos/Runner/Configs/AppInfo.xcconfig`).
5. Before the first real screen, pick state management (`docs/STATE_MANAGEMENT.md`).
6. App icon and splash: `assets/branding/README.md`, then `tool/branding.sh`. One theme on every device (no dark): drop `color_dark` from `flutter_native_splash.yaml`, the Android `*night*` folders and the dark `theme-color` in `web/index.html`; `native_splash_test.dart` then checks none is left.
7. List the app's analytics events in `AppEvents` and `docs/ANALYTICS.md`.
8. Landing site: `landing/README.md`, Fill in.
