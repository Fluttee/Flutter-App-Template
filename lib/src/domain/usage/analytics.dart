import 'usage_collector.dart';

/// Counts screens and events. Names and values are fixed by the app, never
/// user content: they reach a third party.
abstract interface class Analytics implements UsageCollector {
  /// [name] is a route pattern such as `/settings`, never a location with
  /// ids. Never throws.
  Future<void> logScreen(String name);

  /// Never throws.
  Future<void> logEvent(String name, [Map<String, Object> params = const {}]);

  /// Whether the user has Pro now, to compare the two groups. Never throws.
  Future<void> setPro({required bool pro});

  /// This install's id in the analytics, or null when it has none (usage
  /// data not shared). Never throws.
  Future<String?> appInstanceId();
}

/// Counts nothing: Firebase off, desktop, tests.
class NoAnalytics implements Analytics {
  const NoAnalytics();

  @override
  Future<void> setEnabled({required bool enabled}) async {}

  @override
  Future<void> logScreen(String name) async {}

  @override
  Future<void> logEvent(
    String name, [
    Map<String, Object> params = const {},
  ]) async {}

  @override
  Future<void> setPro({required bool pro}) async {}

  @override
  Future<String?> appInstanceId() async => null;
}

/// Keeps what it is given, for tests.
class MemoryAnalytics implements Analytics {
  bool? enabled;
  bool? pro;

  /// What [appInstanceId] gives.
  String? instanceId;
  final screens = <String>[];
  final events = <({String name, Map<String, Object> params})>[];

  @override
  Future<void> setEnabled({required bool enabled}) async {
    this.enabled = enabled;
  }

  @override
  Future<void> logScreen(String name) async => screens.add(name);

  @override
  Future<void> logEvent(
    String name, [
    Map<String, Object> params = const {},
  ]) async => events.add((name: name, params: params));

  @override
  Future<void> setPro({required bool pro}) async => this.pro = pro;

  @override
  Future<String?> appInstanceId() async => instanceId;
}
