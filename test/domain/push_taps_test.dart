import 'package:flutter_app_template/src/domain/push/push_service.dart';
import 'package:flutter_app_template/src/domain/push/push_taps.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const quests = PushMessage(id: '1', data: {'route': 'quests'});
  const daily = PushMessage(id: '2', data: {'route': 'daily'});
  late PushTaps taps;
  late List<PushMessage> opened;

  void listen() {
    final subscription = taps.opened.listen(opened.add);
    addTearDown(subscription.cancel);
  }

  setUp(() {
    taps = PushTaps();
    opened = [];
  });

  test('a tap before a screen listens opens once it asks', () async {
    taps.add(quests);
    listen();
    // The plugin gives the same tap as the launch one too.
    expect(taps.first(quests), quests);
    expect(taps.first(quests), isNull);
    taps.add(quests);
    await pumpEventQueue();
    expect(opened, isEmpty);
  });

  test('a launch push opens once', () async {
    listen();
    expect(taps.first(quests), quests);
    taps.add(quests);
    await pumpEventQueue();
    expect(opened, isEmpty);
  });

  test('taps while the app runs come through', () async {
    listen();
    expect(taps.first(null), isNull);
    taps
      ..add(quests)
      ..add(daily);
    await pumpEventQueue();
    expect(opened, [quests, daily]);
    expect(taps.first(quests), isNull);
  });

  test('a tap between two screens waits for the next one', () async {
    final subscription = taps.opened.listen(opened.add);
    expect(taps.first(quests), quests);
    await subscription.cancel();
    taps.add(daily);
    listen();
    // The launch push is old news: the later tap wins, once.
    expect(taps.first(quests), daily);
    expect(taps.first(quests), isNull);
  });

  test('pushes without an id all open', () async {
    const message = PushMessage(data: {'route': 'quests'});
    listen();
    taps
      ..add(message)
      ..add(message);
    await pumpEventQueue();
    expect(opened, hasLength(2));
  });
}
