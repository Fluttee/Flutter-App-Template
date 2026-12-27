import 'dart:async';

import 'package:flutter_app_template/src/domain/purchases/one_store_call.dart';
import 'package:flutter_app_template/src/domain/purchases/purchase_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a second call waits for the first and starts nothing', () async {
    final calls = OneStoreCall();
    final answer = Completer<PurchaseResult>();
    var started = 0;
    var secondDone = false;
    Future<PurchaseResult> buy() {
      started++;
      return answer.future;
    }

    final first = calls.run(buy);
    final second = calls.run(buy)
      ..whenComplete(() => secondDone = true).ignore();
    await pumpEventQueue();
    expect(started, 1);
    expect(secondDone, isFalse);

    answer.complete(PurchaseResult.purchased);
    expect(await first, PurchaseResult.purchased);
    expect(await second, PurchaseResult.cancelled);
    expect(started, 1);
  });

  test('the next call runs once the first is over, failed or not', () async {
    final calls = OneStoreCall();
    await expectLater(
      calls.run(() async => throw StateError('store')),
      throwsStateError,
    );
    expect(
      await calls.run(() async => PurchaseResult.restored),
      PurchaseResult.restored,
    );
  });
}
