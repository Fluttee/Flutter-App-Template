import 'package:material_ui/material_ui.dart';

/// A loaded banner or native ad. `child` goes in the tree once, at `size`
/// for a banner. The slot disposes it after taking it out of the tree.
typedef AdView = ({Widget child, Size size, VoidCallback dispose});

/// The colors of Google's native ad template.
@immutable
class NativeAdColors {
  const NativeAdColors({
    required this.background,
    required this.text,
    required this.secondaryText,
    required this.accent,
    required this.onAccent,
  });

  /// From the app's color scheme: the card, its text, and the button.
  NativeAdColors.of(ColorScheme colors)
    : background = colors.surfaceContainerLow,
      text = colors.onSurface,
      secondaryText = colors.onSurfaceVariant,
      accent = colors.primary,
      onAccent = colors.onPrimary;

  final Color background;
  final Color text;
  final Color secondaryText;
  final Color accent;
  final Color onAccent;

  @override
  bool operator ==(Object other) =>
      other is NativeAdColors &&
      other.background == background &&
      other.text == text &&
      other.secondaryText == secondaryText &&
      other.accent == accent &&
      other.onAccent == onAccent;

  @override
  int get hashCode =>
      Object.hash(background, text, secondaryText, accent, onAccent);
}

/// Loads the ads that are widgets. Full-screen ads and consent are on
/// `AdService`; this is apart because the domain has no widgets.
abstract interface class AdViews {
  /// A banner at most [width] wide, or null while the ads are not ready or
  /// none fills. Never throws.
  Future<AdView?> loadBanner(int width);

  /// A native ad in Google's small template, or null as [loadBanner].
  Future<AdView?> loadNative(NativeAdColors colors, {double cornerRadius});
}

/// No banner or native ads: web, desktop, tests, and ads off.
class NoAdViews implements AdViews {
  const NoAdViews();

  @override
  Future<AdView?> loadBanner(int width) async => null;

  @override
  Future<AdView?> loadNative(
    NativeAdColors colors, {
    double cornerRadius = 0,
  }) async => null;
}
