# Flutter App Template: agent and developer guide

A starting point for new Flutter apps (Android, iOS, web; desktop later) with
common features already wired. An app keeps what it uses and switches the
rest off. Plan and progress: `docs/BOILERPLATE_PLAN.md`.

## Commands

```sh
flutter pub get                 # also writes lib/l10n/generated (generate: true)
dart analyze                    # not `flutter analyze`: it skips the import_rules plugin
flutter test
tool/coverage.sh                # tests with an HTML coverage report (lcov)
tool/schema/check.sh            # migrations and RLS tests on a local Postgres
flutter run                     # reads .env
flutter run --dart-define=SAMPLE_DATA=true   # ignores .env, everything in memory
tool/sync_skills.sh             # refresh .claude/skills from 1AppFlow
tool/branding.sh                # icons and native splash from assets/branding
tool/new_app.sh habit_log com.example "Habit Log"   # once, in a new app (docs/NEW_APP.md)
```

No CI (the owner's choice): run `dart analyze` and `flutter test` before a push,
plus `tool/schema/check.sh` and `deno test -A` in each function's folder after a
change under `supabase/`.

## Layers

```text
lib/src/core/          Plain Dart for every layer: env (AppEnv), feature flags
lib/src/domain/        Interfaces, Noop and in-memory versions, AppServices. No Flutter, no vendor SDK
lib/src/data/          Adapters on vendor SDKs and plugins (shared_preferences, Firebase, Supabase...)
lib/src/app/           Wiring: picks each adapter. The only place that imports data/
lib/src/presentation/  Widgets, screens, router, theme, l10n helpers
```

`analysis_options.yaml` enforces these with the `import_rules` plugin, as
errors. Flutter plugins that only hand off to the system (url_launcher,
share_plus) may be used from presentation; services with an account, a
backend or tracking (Firebase, ads, purchases, Supabase) may not. After editing its rules, restart the analysis server.

Avoid folder names `l10n/` and `generated/` in `lib/src`: the analyzer (and so
`import_rules`) skips them as generated code.

## Add a service

1. `lib/src/domain/<area>/x_service.dart`: `abstract interface class XService`
   plus `NoX` (does nothing) or `MemoryX` (for tests and sample data).
2. `lib/src/data/<area>/<vendor>_x_service.dart`: the real one. Add the vendor
   package to the vendor list in `analysis_options.yaml`.
3. A field on `AppServices`, set in `lib/src/app/create_app_services.dart`:
   the real one only when its feature is on, else `NoX`.
4. Screens read it with `AppScope.of(context).services.x`.

## Add a feature switch

1. A value in `Feature` (`lib/src/core/features/feature.dart`).
2. Add it to `appFeatures` (`app_features.dart`) when the template uses it by default.
3. Its `.env` keys: in `AppEnv`, `AppEnv._hasConfigFor`, `.env.example`.
   A feature that runs on Firebase sets `needsFirebase: true`.
4. A row in `FEATURES.md`: packages, native parts and what to remove.

A feature runs only when it is in `appFeatures`, its `.env` values are set (and
Firebase started, if it needs it), and Remote Config did not switch it off
(`off_<feature>`). Remote Config can only switch off, and never purchases.

Ads switch off one by one too, with the Remote Config JSON `ads_config`
(`AdsConfig`, README, Ads). A new ad slot: a value of its own in `AdSpot`, passed
to the slot, and a line in that JSON.

## Drop a feature

Off in `appFeatures` is enough to try an app. Before the first store
submission, remove what it leaves behind, one commit per feature:

1. Its row in `FEATURES.md`: packages, `lib/src` folders, native parts,
   store forms. Then delete the row.
2. `Feature` and `appFeatures`; its keys in `AppEnv`, `_hasConfigFor`,
   `.env` and `.env.example`; a `configuredFeatures` parameter, if any.
3. Its field on `AppServices`, its wiring in `create_app_services.dart`
   and `start_app.dart`, its parts of Home, Settings and the router
   (`link_routes.dart` too).
4. Tests: its own files, then `test/helpers/test_app.dart`,
   `test/core/feature_flags_test.dart`, `test/app/create_app_services_test.dart`.
5. Its vendor packages in `analysis_options.yaml`, its strings in both
   `.arb` files, its README section and its mentions in `AGENTS.md`,
   `docs/NEW_APP.md`, `landing/privacy.html` and `landing/terms.html`.
6. `flutter pub get`, then build iOS once: `GeneratedPluginRegistrant` and
   `Package.resolved` change with it. Commit those too.
7. `dart analyze` and `flutter test`; `rg` the feature's name for leftovers.

## App data

Settings live in `SharedPreferencesSettingsStore` (keys `settings.`), which
Reset settings clears. Data that must outlive a reset (saved work, purchases
handed out) goes in a store of its own:
`SharedPreferencesSettingsStore.prefixed('<area>.')`. Android Auto Backup
keeps it too (check it with `adb shell bmgr backupnow <package>`, then a
reinstall). On iOS, deleting the app deletes it.

## Analytics events

Every event the app logs goes through `AppEvents`
(`lib/src/domain/usage/app_events.dart`) and is listed in
`docs/ANALYTICS.md`, in the same change.

## State management

Not fixed by the template. Before the first real screen, run the
`flutter-state-management-choice` skill (Bloc for offline apps, Riverpod for
online ones is the usual outcome). The template's own screens use
`ChangeNotifier` and `ListenableBuilder`. See `docs/STATE_MANAGEMENT.md`.

## UI text

- Every string in `lib/l10n/app_en.arb` (template) and `app_vi.arb`. Dev tools
  stay in English.
- Short: titles 1 to 4 words, a message one sentence. Say what happens and
  what to do, not how it works inside.
- Sample email anywhere: `email@example.com`.

## Config and secrets

`.env` is bundled into the app and tracked, so it holds public client values
only (URLs, publishable keys, ad unit ids). Never a secret, a service role key
or a signing key. Signing files and `google-services.json` stay out of git.

## Skills

`.claude/skills` holds skills copied from
[indie-app-skills](https://github.com/sown-oss/indie-app-skills) (local folder
`1AppFlow`, listed in `SKILLS.txt`). Skills for this repo only go next to them,
not in the list.
