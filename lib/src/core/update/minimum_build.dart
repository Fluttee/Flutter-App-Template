/// The Remote Config int that holds the oldest build still allowed on this
/// platform. Builds number differently on each store, so each has its own.
/// Raise the iOS one only once a build with a higher version name is live:
/// the App Store compares version names, not builds.
String minimumBuildKey({required bool ios}) =>
    ios ? 'min_build_ios' : 'min_build_android';

/// Whether [build] is older than [minimum]. An unknown build (0) or a
/// missing or non-positive minimum never blocks.
bool isBelowMinimumBuild(int build, int? minimum) =>
    build > 0 && minimum != null && minimum > 0 && build < minimum;

/// Whether the app shows only the Update screen. On iOS it needs
/// [appStoreId]: when the lookup fails, Update has no page to open and the
/// user would be locked out.
bool mustUpdate({
  required int build,
  required int? minimum,
  required bool ios,
  required String appStoreId,
}) => (!ios || appStoreId.isNotEmpty) && isBelowMinimumBuild(build, minimum);
