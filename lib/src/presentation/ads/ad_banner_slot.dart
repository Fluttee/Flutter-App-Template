import 'dart:async';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/ads/ad_service.dart';
import '../app_scope.dart';
import 'ad_views.dart';

/// A banner under the screen's content, for `Scaffold.bottomNavigationBar`.
/// Takes no room until one fills, and goes away while ads are off (Pro, or
/// consent withdrawn). One that did not fill is asked for again when the
/// app comes back, at most once a minute.
class AdBannerSlot extends StatefulWidget {
  const AdBannerSlot({super.key});

  @override
  State<AdBannerSlot> createState() => _AdBannerSlotState();
}

class _AdBannerSlotState extends State<AdBannerSlot> {
  static const _retryInterval = Duration(minutes: 1);

  late final AdService _ads;
  late final AdViews _views;
  late final StreamSubscription<void> _changes;
  late final AppLifecycleListener _lifecycle;
  AdView? _banner;
  bool _loading = false;
  bool _disposed = false;
  DateTime? _lastNoFill;

  @override
  void initState() {
    super.initState();
    final scope = AppScope.read(context);
    _ads = scope.services.ads;
    _views = scope.adViews;
    _changes = _ads.changes.listen((_) => _statusChanged());
    _lifecycle = AppLifecycleListener(onResume: _retry);
    _load();
  }

  void _statusChanged() {
    if (_ads.status == AdStatus.ready) {
      _load();
    } else if (_banner != null) {
      setState(_drop);
    }
  }

  void _retry() {
    final last = _lastNoFill;
    if (last == null || clock.now().difference(last) >= _retryInterval) {
      _load();
    }
  }

  void _load() {
    if (_disposed ||
        _loading ||
        _banner != null ||
        _ads.status != AdStatus.ready) {
      return;
    }
    _loading = true;
    unawaited(
      _views.loadBanner().then((banner) {
        _loading = false;
        if (_disposed || _ads.status != AdStatus.ready) {
          banner?.dispose();
          return;
        }
        if (banner == null) {
          _lastNoFill = clock.now();
        } else {
          setState(() => _banner = banner);
        }
      }),
    );
  }

  /// Out of the tree first, then disposed: the platform view goes before
  /// the ad behind it.
  void _drop() {
    final banner = _banner;
    _banner = null;
    if (banner != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => banner.dispose());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_changes.cancel());
    _lifecycle.dispose();
    _drop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banner = _banner;
    if (banner == null) {
      return const SizedBox.shrink();
    }
    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: SizedBox.fromSize(size: banner.size, child: banner.child),
      ),
    );
  }
}
