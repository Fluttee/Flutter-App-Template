import '../data/ads/google_ads.dart';
import '../domain/ads/ad_service.dart';
import '../presentation/ads/ad_views.dart';

/// The banner and native ads of [GoogleAds], for the slots in presentation.
class GoogleAdViews implements AdViews {
  const GoogleAdViews(this._ads);

  final GoogleAds _ads;

  @override
  Future<AdView?> loadBanner(int width) => _ads.loadBanner(width);

  @override
  Future<AdView?> loadNative(
    NativeAdColors colors, {
    double cornerRadius = 0,
  }) => _ads.loadNative(
    background: colors.background,
    text: colors.text,
    secondaryText: colors.secondaryText,
    accent: colors.accent,
    onAccent: colors.onAccent,
    cornerRadius: cornerRadius,
  );
}

/// The [AdViews] for [ads]: none unless they are Google's.
AdViews adViewsFor(AdService ads) =>
    ads is GoogleAds ? GoogleAdViews(ads) : const NoAdViews();
