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

## Docs

- `AGENTS.md`: layers, commands, how to add a service or a feature switch
- `FEATURES.md`: each feature's config, packages and what to remove
- `docs/STATE_MANAGEMENT.md`: plugging in Bloc or Riverpod
- `docs/BOILERPLATE_PLAN.md`: plan and progress
