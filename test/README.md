# Tests

```sh
flutter test                 # every test
flutter test test/domain     # one folder or file
tool/coverage.sh             # with an HTML report in coverage/html (needs lcov)
```

- `helpers/test_app.dart`: `pumpTestApp` and `testServices`, the app with
  in-memory services. Pass the one service a test is about.
- Folders follow `lib/src`: `core/`, `domain/`, `data/`, `app/`,
  `presentation/`.
- The Edge Functions have Deno tests: `deno test -A` in each
  `supabase/functions/<name>`. `tool/schema/check.sh` runs the RLS tests.
