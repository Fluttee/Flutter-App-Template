import 'package:flutter_app_template/src/presentation/bootstrap/app_bootstrap.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('shows the app once it starts', (tester) async {
    await tester.pumpWidget(
      AppBootstrap(
        minimumSplashDuration: Duration.zero,
        bootstrap: () async => const MaterialApp(home: Text('started')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('started'), findsOneWidget);
    expect(find.byType(FlutterLogo), findsNothing);
  });

  testWidgets('keeps the splash for the minimum time, then fades it', (
    tester,
  ) async {
    await tester.pumpWidget(
      AppBootstrap(
        bootstrap: () async => const MaterialApp(home: Text('started')),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('started'), findsNothing);
    expect(find.byType(FlutterLogo), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('started'), findsOneWidget);
    expect(find.byType(FlutterLogo), findsNothing);
  });

  testWidgets('a failed start shows Try again, which starts again', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      AppBootstrap(
        minimumSplashDuration: Duration.zero,
        bootstrap: () async {
          calls++;
          if (calls == 1) {
            throw StateError('no config');
          }
          return const MaterialApp(home: Text('started'));
        },
      ),
    );
    await tester.pumpAndSettle();
    // Reported through FlutterError.reportError, which the test catches.
    expect(tester.takeException(), isA<StateError>());
    expect(find.text("Couldn't start"), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('started'), findsOneWidget);
  });
}
