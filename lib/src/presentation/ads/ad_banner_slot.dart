import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/ads/ad_service.dart';
import '../../domain/ads/ads_config.dart';
import '../app_scope.dart';
import 'ad_views.dart';

/// A banner under the screen's content, for `Scaffold.bottomNavigationBar`.
/// Keeps its room while ads are on, filled or not, so the screen above
/// never jumps when one comes or goes: from the first frame, before the
/// ads start. Takes none (but the bottom inset) once ads are removed or
/// off. One that did not fill is asked for again when the app comes back,
/// at most once a minute.
/// Before that it is asked for once more on its own, after a few seconds.
class AdBannerSlot extends StatefulWidget {
  const AdBannerSlot(this.placement, {super.key});

  final AdSpot placement;

  /// The widest banner to ask for: a wider one is also taller, and takes
  /// more of the content.
  static const maxWidth = 360.0;

  /// The room kept before a banner [width] wide fills: Google's adaptive
  /// banners keep the shape of a 320x50 one, never lower than 50.
  static double heightFor(double width) =>
      max(50, (min(width, maxWidth) * 50 / 320).roundToDouble());

  @override
  State<AdBannerSlot> createState() => _AdBannerSlotState();
}

class _AdBannerSlotState extends State<AdBannerSlot> {
  static const _retryInterval = Duration(minutes: 1);

  /// The wait before the one retry of a banner that did not fill.
  static const _retryDelay = Duration(seconds: 5);

  late final AdService _ads;
  late final AdViews _views;

  /// False when off in [AdsConfig]: no banner and no room for one.
  late final bool _shown;
  late final StreamSubscription<void> _changes;
  late final AppLifecycleListener _lifecycle;
  AdView? _banner;
  bool _loading = false;
  bool _disposed = false;
  DateTime? _lastNoFill;
  Timer? _retryTimer;

  /// The room across, up to [AdBannerSlot.maxWidth].
  double _width = 0;

  /// Ads can load here: the SDK is ready and the user did not remove ads.
  /// Rewarded ads stay on after Remove Ads; banners and native ads do not.
  bool get _on => _shown && !_ads.removed && _ads.status == AdStatus.ready;

  @override
  void initState() {
    super.initState();
    final scope = AppScope.read(context);
    _ads = scope.services.ads;
    _views = scope.adViews;
    _shown = scope.services.adsConfig.banner(widget.placement);
    _changes = _ads.changes.listen((_) => _statusChanged());
    _lifecycle = AppLifecycleListener(onResume: _retry);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final width = min(
      AdBannerSlot.maxWidth,
      MediaQuery.sizeOf(context).width -
          MediaQuery.paddingOf(context).horizontal,
    );
    if (width == _width) {
      return;
    }
    _width = width;
    // Split screen can leave less room than the banner takes.
    if ((_banner?.size.width ?? 0) > width) {
      _drop();
    }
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

  void _loadAgain() {
    switch (WidgetsBinding.instance.lifecycleState) {
      case AppLifecycleState.hidden ||
          AppLifecycleState.paused ||
          AppLifecycleState.detached:
        // No request in the background: [_retry] asks when the app is back.
        _lastNoFill = null;
      default:
        _load(again: true);
    }
  }

  /// [again] for the retry, which gets no retry of its own.
  void _load({bool again = false}) {
    if (_disposed || _loading || _banner != null || !_on) {
      return;
    }
    _retryTimer?.cancel();
    _loading = true;
    final width = _width;
    unawaited(
      _views.loadBanner(width.floor()).then((banner) {
        _loading = false;
        if (_disposed || !_on) {
          banner?.dispose();
          return;
        }
        if (banner != null && banner.size.width <= _width) {
          setState(() => _banner = banner);
          return;
        }
        banner?.dispose();
        if (width != _width) {
          _load();
        } else {
          _lastNoFill = clock.now();
          if (!again) {
            _retryTimer = Timer(_retryDelay, _loadAgain);
          }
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
    _retryTimer?.cancel();
    _drop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banner = _banner;
    final adsOn = _shown && _ads.enabled && !_ads.removed;
    if (banner == null && !adsOn) {
      return const SafeArea(top: false, child: SizedBox.shrink());
    }
    return SafeArea(
      top: false,
      child: SizedBox(
        height: max(AdBannerSlot.heightFor(_width), banner?.size.height ?? 0),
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
