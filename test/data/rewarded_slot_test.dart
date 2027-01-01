import 'dart:async';

import 'package:flutter_app_template/src/data/ads/rewarded_slot.dart';
import 'package:flutter_app_template/src/domain/ads/ad_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Ad implements RewardedHandle {
  _Ad([this.play]);

  /// What the ad does once shown. Null: watched, then closed.
  final void Function(_Ad ad)? play;

  late void Function() earned;
  late void Function() closed;
  late void Function() failed;
  bool shown = false;
  bool disposed = false;

  @override
  Future<void> show({
    required void Function() onEarned,
    required void Function() onDismissed,
    required void Function() onFailed,
  }) async {
    shown = true;
    earned = onEarned;
    closed = onDismissed;
    failed = onFailed;
    if (play case final play?) {
      play(this);
    } else {
      onEarned();
      onDismissed();
    }
  }

  @override
  void dispose() => disposed = true;
}

void main() {
  const limit = Duration(seconds: 15);

  /// A slot whose loads answer with [ads] in turn, then with none.
  (RewardedSlot, List<int>) slotOf(List<_Ad?> ads) {
    final loads = <int>[];
    final slot = RewardedSlot(() async {
      loads.add(loads.length);
      return loads.length <= ads.length ? ads[loads.length - 1] : null;
    });
    addTearDown(slot.stop);
    return (slot, loads);
  }

  testWidgets('shows the ad loaded before and loads the next', (t) async {
    final first = _Ad();
    final (slot, loads) = slotOf([first, _Ad()]);
    slot.start();
    await t.pump();
    expect(loads, hasLength(1));
    expect(await slot.show(limit: limit), RewardResult.earned);
    expect(first.disposed, isTrue);
    await t.pump();
    expect(loads, hasLength(2));
    slot.stop();
  });

  testWidgets('a reward just after the close still counts', (t) async {
    final ad = _Ad((ad) => ad.closed());
    final (slot, _) = slotOf([ad]);
    slot.start();
    RewardResult? result;
    unawaited(slot.show(limit: limit).then((r) => result = r));
    await t.pump(const Duration(milliseconds: 300));
    expect(result, isNull);
    expect(ad.disposed, isFalse);
    ad.earned();
    await t.pump();
    expect(result, RewardResult.earned);
    slot.stop();
    await t.pump(RewardedSlot.lateReward);
  });

  testWidgets('closed early: no reward', (t) async {
    final (slot, _) = slotOf([_Ad((ad) => ad.closed())]);
    slot.start();
    RewardResult? result;
    unawaited(slot.show(limit: limit).then((r) => result = r));
    await t.pump();
    await t.pump(RewardedSlot.lateReward);
    expect(result, RewardResult.notEarned);
    slot.stop();
  });

  testWidgets('one that fails to show is replaced by a fresh one', (t) async {
    final broken = _Ad((ad) => ad.failed());
    final (slot, _) = slotOf([broken, _Ad()]);
    slot.start();
    expect(await slot.show(limit: limit), RewardResult.earned);
    expect(broken.disposed, isTrue);
    slot.stop();
  });

  testWidgets('one that fails to show with no other: why is the show', (
    t,
  ) async {
    final (slot, _) = slotOf([_Ad((ad) => ad.failed())]);
    slot.start();
    expect(await slot.show(limit: limit), RewardResult.unavailable);
    expect(slot.missed, NoAdReason.showFailed);
    slot.stop();
  });

  testWidgets('two that fail to show: no ad', (t) async {
    final broken = [
      _Ad((ad) => ad.failed()),
      _Ad((ad) => throw StateError('show')),
    ];
    final spare = _Ad();
    final (slot, _) = slotOf([...broken, spare]);
    slot.start();
    expect(await slot.show(limit: limit), RewardResult.unavailable);
    expect(slot.missed, NoAdReason.showFailed);
    expect(broken.every((ad) => ad.disposed), isTrue);
    expect(spare.shown, isFalse);
    slot.stop();
    await t.pump();
  });

  testWidgets('a tap during a load that fails asks once more', (t) async {
    final offline = Completer<RewardedHandle?>();
    var loads = 0;
    final slot = RewardedSlot(
      () => loads++ == 0 ? offline.future : Future.value(_Ad()),
    )..start();
    RewardResult? result;
    unawaited(slot.show(limit: limit).then((r) => result = r));
    await t.pump(const Duration(seconds: 2));
    offline.complete(null);
    await t.pump();
    expect(result, RewardResult.earned);
    slot.stop();
  });

  testWidgets('a stop drops the loaded ad', (t) async {
    final ad = _Ad();
    final (slot, _) = slotOf([ad]);
    slot.start();
    await t.pump();
    slot.stop();
    expect(ad.disposed, isTrue);
    expect(await slot.show(limit: limit), RewardResult.unavailable);
    expect(slot.missed, NoAdReason.notReady);
    expect(ad.shown, isFalse);
  });

  testWidgets('asks again by itself after no fill, a few times', (t) async {
    final (slot, loads) = slotOf([]);
    slot.start();
    await t.pump();
    expect(loads, hasLength(1));
    for (final delay in RewardedSlot.retryDelays) {
      await t.pump(delay);
    }
    expect(loads, hasLength(4));
    await t.pump(const Duration(hours: 1));
    expect(loads, hasLength(4));
    slot.resumed();
    await t.pump();
    expect(loads, hasLength(5));
    slot.stop();
  });

  testWidgets('an ad too old is not shown', (t) async {
    final old = _Ad();
    final fresh = _Ad();
    final (slot, _) = slotOf([old, fresh]);
    slot.start();
    await t.pump();
    await t.pump(RewardedSlot.maxAge);
    expect(await slot.show(limit: limit), RewardResult.earned);
    expect(old.shown, isFalse);
    expect(old.disposed, isTrue);
    expect(fresh.shown, isTrue);
    slot.stop();
  });

  testWidgets('a slow ad ends the wait and serves the next tap', (t) async {
    final load = Completer<RewardedHandle?>();
    final slot = RewardedSlot(() => load.future)..start();
    RewardResult? result;
    unawaited(slot.show(limit: limit).then((r) => result = r));
    await t.pump(limit);
    expect(result, RewardResult.unavailable);
    expect(slot.missed, NoAdReason.timeout);
    final ad = _Ad();
    load.complete(ad);
    await t.pump();
    expect(await slot.show(limit: limit), RewardResult.earned);
    expect(ad.shown, isTrue);
    slot.stop();
  });

  testWidgets('an ad that comes after a stop is thrown away', (t) async {
    final load = Completer<RewardedHandle?>();
    final slot = RewardedSlot(() => load.future)
      ..start()
      ..stop();
    final ad = _Ad();
    load.complete(ad);
    await t.pump();
    expect(ad.disposed, isTrue);
    expect(await slot.show(limit: limit), RewardResult.unavailable);
  });
}
