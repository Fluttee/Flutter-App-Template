import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_app_template/src/data/network/plugin_connection.dart';
import 'package:flutter_app_template/src/domain/network/connection_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  test('online unless every network is none', () {
    expect(isOnlineOf([ConnectivityResult.none]), isFalse);
    expect(isOnlineOf([ConnectivityResult.wifi]), isTrue);
    expect(
      isOnlineOf([ConnectivityResult.none, ConnectivityResult.mobile]),
      isTrue,
    );
    expect(isOnlineOf([]), isTrue);
  });

  testWidgets('the bar shows while offline', (tester) async {
    final connection = MemoryConnection();
    await pumpTestApp(tester, services: testServices(connection: connection));
    expect(find.text('No connection'), findsNothing);

    connection.set(online: false);
    await tester.pumpAndSettle();
    expect(find.text('No connection'), findsOneWidget);
    // Home is still there, under the bar.
    expect(find.text('Ready to build'), findsOneWidget);

    connection.set(online: true);
    await tester.pumpAndSettle();
    expect(find.text('No connection'), findsNothing);
  });
}
