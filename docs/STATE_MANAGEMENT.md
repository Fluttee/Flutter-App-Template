# State management

The template does not pick one. Services, repositories and config are plain
Dart in `AppServices` (`lib/src/domain/app_services.dart`), so Bloc and
Riverpod use them the same way. The template's own screens (Settings, Dev
tools) use `ChangeNotifier` with `ListenableBuilder` and keep working next to
either.

Before the first real screen, run the `flutter-state-management-choice` skill.
The usual outcome:

| App | Pick | Why |
|---|---|---|
| Offline, local data, few async flows | Bloc (Cubit) | Plain, explicit states; easy to test |
| Online, backend streams, many async reads | Riverpod 3 | Caching, refresh, dependent async values |

Both examples below use one small repository.

```dart
// lib/src/domain/notes/notes_repository.dart
abstract interface class NotesRepository {
  Future<List<String>> list();
  Future<void> add(String text);
}

class MemoryNotesRepository implements NotesRepository {
  final _notes = <String>[];

  @override
  Future<List<String>> list() async => List.unmodifiable(_notes);

  @override
  Future<void> add(String text) async => _notes.add(text);
}
```

Add `final NotesRepository notes;` to `AppServices` (and its constructor),
set it in `lib/src/app/create_app_services.dart`, and give `testServices()` in
`test/helpers/test_app.dart` a `MemoryNotesRepository` default.

## Bloc

`flutter pub add flutter_bloc`

Give the services to the tree in `lib/src/app/start_app.dart`:

```dart
return MultiRepositoryProvider(
  providers: [RepositoryProvider.value(value: services.notes)],
  child: App(services: services, settings: settings),
);
```

A Cubit and its screen. Keep the state class in the Cubit's file: the
analyzer skips files named `*_state.dart` (`analysis_options.yaml`).

```dart
// lib/src/presentation/features/notes/notes_cubit.dart
/// Null while loading.
class NotesCubit extends Cubit<List<String>?> {
  NotesCubit(this._notes) : super(null);

  final NotesRepository _notes;

  Future<void> load() async {
    final notes = await _notes.list();
    // The screen may have closed while it loaded.
    if (!isClosed) {
      emit(notes);
    }
  }

  Future<void> add(String text) async {
    await _notes.add(text);
    await load();
  }
}

// lib/src/presentation/features/notes/notes_screen.dart
class NotesScreen extends StatelessWidget {
  const NotesScreen({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (context) => NotesCubit(context.read<NotesRepository>())..load(),
    child: BlocBuilder<NotesCubit, List<String>?>(
      builder: (context, notes) => notes == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(children: [for (final note in notes) ListTile(title: Text(note))]),
    ),
  );
}
```

Test a Cubit with `MemoryNotesRepository`, a screen by wrapping it in
`RepositoryProvider.value`.

## Riverpod

`flutter pub add flutter_riverpod`

One provider for the services, overridden at start:

```dart
// lib/src/presentation/providers/service_providers.dart
final appServicesProvider = Provider<AppServices>(
  (ref) => throw UnimplementedError('Overridden in startApp'),
);

final notesRepositoryProvider = Provider<NotesRepository>(
  (ref) => ref.watch(appServicesProvider).notes,
);
```

`lib/src/app/start_app.dart`:

```dart
return ProviderScope(
  overrides: [appServicesProvider.overrideWithValue(services)],
  child: App(services: services, settings: settings),
);
```

A notifier and its screen:

```dart
// lib/src/presentation/features/notes/notes_providers.dart
class NotesNotifier extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() => ref.watch(notesRepositoryProvider).list();

  Future<void> add(String text) async {
    await ref.read(notesRepositoryProvider).add(text);
    // The screen may have closed while it saved.
    if (ref.mounted) {
      ref.invalidateSelf();
    }
  }
}

final notesProvider = AsyncNotifierProvider<NotesNotifier, List<String>>(
  NotesNotifier.new,
);

// lib/src/presentation/features/notes/notes_screen.dart
class NotesScreen extends ConsumerWidget {
  const NotesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(notesProvider).when(
        data: (notes) => ListView(children: [for (final note in notes) ListTile(title: Text(note))]),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
      );
}
```

Riverpod 3 retries a provider that throws: read the
`flutter-riverpod-3-gotchas` skill before relying on errors. Tests wrap the app or screen in a
`ProviderScope` that overrides `appServicesProvider` with `testServices()`
from `test/helpers/test_app.dart` (`pumpTestApp` adds none).

## Rules for both

- Screens never import `lib/src/data` or `lib/src/app` (`import_rules`).
- A Cubit or notifier gets repositories from the services, never makes an
  adapter itself, so tests and the sample data build can swap it.
