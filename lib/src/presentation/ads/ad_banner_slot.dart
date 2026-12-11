import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/ads/ad_service.dart';
import '../app_scope.dart';
import 'ad_views.dart';

/// A banner under the screen's content, for `Scaffold.bottomNavigationBar`.
/// Keeps its room while ads are on, filled or not, so the screen above
/// never jumps when one comes or goes: from the first frame, before the
/// ads start. Takes none (but the bottom inset) once ads are removed or
/// off. One that did not fill is asked for again when the app comes back,
/// at most once a minute.
class AdBannerSlot extends StatefulWidget {
  const AdBannerSlot({super.key});

  /// A standard banner's height, kept before one fills.
  static const height = 50.0;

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

  /// Ads can load here: the SDK is ready and the user did not remove ads.
  /// Rewarded ads stay on after Remove Ads; banners and native ads do not.
  bool get _on => !_ads.removed && _ads.status == AdStatus.ready;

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
    if (_on) {
      _load();
    }
    // Room kept or given back, and a banner dropped once ads stop.
    setState(() {
      if (!_on) {
        _drop();
      }
    });
  }

  void _retry() {
    final last = _lastNoFill;
    if (last == null || clock.now().difference(last) >= _retryInterval) {
      _load();
    }
  }

  void _load() {
    if (_disposed || _loading || _banner != null || !_on) {
      return;
    }
    _loading = true;
    unawaited(
      _views.loadBanner().then((banner) {
        _loading = false;
        if (_disposed || !_on) {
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
    final adsOn = _ads.enabled && !_ads.removed;
    if (banner == null && !adsOn) {
      return const SafeArea(top: false, child: SizedBox.shrink());
    }
    return SafeArea(
      top: false,
      child: SizedBox(
        height: max(AdBannerSlot.height, banner?.size.height ?? 0),
        child: banner == null
            ? null
            : Center(
                child: SizedBox.fromSize(
                  size: banner.size,
                  child: banner.child,
                ),
              ),
      ),
    );
  }
}
