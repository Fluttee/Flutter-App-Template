import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/ads/ad_service.dart';
import '../../domain/ads/ads_config.dart';
import '../app_scope.dart';
import '../theme/app_theme.dart';
import 'ad_views.dart';

/// A native ad in a card, for a place in a list. Its height is kept while
/// it loads, so the rows below do not move under a finger, and it folds
/// away when none fills.
///
/// Kept alive as the list scrolls: scrolled away and back, it would ask
/// for a new ad each time. Native ads do not refresh themselves, so one
/// loaded over [expireAfter] ago is replaced when the app comes back, the
/// old one shown until the new one is there. So is one in the old colors
/// after the theme changes.
class AdNativeSlot extends StatefulWidget {
  const AdNativeSlot({
    this.placement,
    this.onNoFill,
    this.expireAfter = const Duration(hours: 1),
    this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    super.key,
  });

  /// Its switch in [AdsConfig]. None only in Dev tools.
  final AdSpot? placement;

  /// Called once none fills, so the list can close the gap.
  final VoidCallback? onNoFill;

  /// Google may not count a view of an ad loaded about an hour before.
  final Duration expireAfter;

  final EdgeInsetsGeometry margin;

  static const radius = 12.0;

  @override
  State<AdNativeSlot> createState() => _AdNativeSlotState();
}

class _AdNativeSlotState extends State<AdNativeSlot>
    with AutomaticKeepAliveClientMixin {
  late final AdService _ads;

  /// Ads can load here: the SDK is ready and the user did not remove ads.
  /// Rewarded ads stay on after Remove Ads; banners and native ads do not.
  bool get _on => _shown && !_ads.removed && _ads.status == AdStatus.ready;

  late final AdViews _views;

  /// False when off in [AdsConfig].
  late final bool _shown;
  late final StreamSubscription<void> _changes;
  late final AppLifecycleListener _lifecycle;
  AdView? _ad;
  DateTime? _loadedAt;

  /// The colors of the ad shown or loading.
  NativeAdColors? _colors;
  bool _loading = false;
  bool _noFill = false;
  bool _disposed = false;

  /// Bumped when the ad is dropped: a load started before it is stale.
  int _generation = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final scope = AppScope.read(context);
    _ads = scope.services.ads;
    _views = scope.adViews;
    final placement = widget.placement;
    _shown = placement == null || scope.services.adsConfig.native(placement);
    _changes = _ads.changes.listen((_) => _statusChanged());
    _lifecycle = AppLifecycleListener(onResume: _resumed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // An ad in other colors is replaced, one loading in them is dropped
    // for a new one.
    final colors = _colorsOf(context);
    final recolor = _colors != null && colors != _colors;
    _colors = colors;
    if (recolor && (_ad != null || _loading)) {
      _generation++;
      _loading = false;
      _load(replace: true);
    } else {
      _load();
    }
  }

  void _statusChanged() {
    if (_on) {
      _load();
    } else {
      setState(_drop);
    }
  }

  void _resumed() {
    final loadedAt = _loadedAt;
    if (_ad != null &&
        loadedAt != null &&
        clock.now().difference(loadedAt) >= widget.expireAfter) {
      _load(replace: true);
    }
  }

  void _load({bool replace = false}) {
    final colors = _colors;
    if (_disposed ||
        colors == null ||
        _loading ||
        (_ad != null && !replace) ||
        (_noFill && !replace) ||
        !_on) {
      return;
    }
    _loading = true;
    final generation = _generation;
    unawaited(
      _views.loadNative(colors, cornerRadius: AdNativeSlot.radius).then((ad) {
        if (_disposed || generation != _generation) {
          ad?.dispose();
          return;
        }
        _loading = false;
        if (ad == null) {
          // A replacement that did not fill keeps the old ad.
          if (_ad == null) {
            setState(() => _noFill = true);
            widget.onNoFill?.call();
          }
          return;
        }
        final old = _ad;
        setState(() {
          _ad = ad;
          _loadedAt = clock.now();
        });
        _disposeAfterFrame(old);
      }),
    );
  }

  void _drop() {
    _generation++;
    _loading = false;
    _noFill = false;
    _loadedAt = null;
    final old = _ad;
    _ad = null;
    _disposeAfterFrame(old);
  }

  /// Out of the tree first, then disposed: the platform view goes before
  /// the ad behind it.
  void _disposeAfterFrame(AdView? ad) {
    if (ad != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => ad.dispose());
    }
  }

  /// The theme's colors once a change of theme ends: they move frame by
  /// frame while it fades, and each step would load a new ad. Brightness
  /// flips once, half way.
  NativeAdColors _colorsOf(BuildContext context) =>
      NativeAdColors.of(appTheme(Theme.of(context).brightness).colorScheme);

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
    super.build(context);
    final ad = _ad;
    final colors = _colors;
    if (!_on || (ad == null && _noFill) || colors == null) {
      return const SizedBox.shrink();
    }
    final border = Theme.of(context).colorScheme.outlineVariant;
    return Padding(
      padding: widget.margin,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = _templateWidth(constraints.maxWidth);
          final height = _templateHeight(width);
          if (ad == null) {
            return SizedBox(height: height);
          }
          return Center(
            child: Container(
              key: const Key('native-ad'),
              width: width,
              height: height,
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: BorderRadius.circular(AdNativeSlot.radius),
              ),
              // Over the template, which keeps its full size.
              foregroundDecoration: BoxDecoration(
                border: Border.all(color: border),
                borderRadius: BorderRadius.circular(AdNativeSlot.radius),
              ),
              clipBehavior: Clip.antiAlias,
              child: ad.child,
            ),
          );
        },
      ),
    );
  }
}

/// Google's small template. Android draws a 4:1 row, and Google asks for
/// at least 90 tall. iOS stacks its labels and button at fixed sizes, about
/// 103 tall whatever the width, and its square image takes up to a quarter
/// of the width: wider, the image is cropped, which the native ads policy
/// forbids, so iOS stays at 410 at most.
double _templateWidth(double width) =>
    defaultTargetPlatform == TargetPlatform.iOS ? math.min(width, 410) : width;

double _templateHeight(double width) =>
    defaultTargetPlatform == TargetPlatform.iOS ? 103 : math.max(90, width / 4);
