import 'package:material_ui/material_ui.dart';

/// The colors Material's [ColorScheme] has no role for (its `error` covers
/// failures). Add the app's own here. Both read as text on the page.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({required this.success, required this.warning});

  static const light = AppColors(
    success: Color(0xFF237A4B),
    warning: Color(0xFFA35200),
  );

  static const dark = AppColors(
    success: Color(0xFF5CC48A),
    warning: Color(0xFFF0A04B),
  );

  /// Something worked.
  final Color success;

  /// Something needs a look, but nothing is lost.
  final Color warning;

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>()!;

  @override
  AppColors copyWith({Color? success, Color? warning}) => AppColors(
    success: success ?? this.success,
    warning: warning ?? this.warning,
  );

  @override
  AppColors lerp(AppColors? other, double t) => other == null
      ? this
      : AppColors(
          success: Color.lerp(success, other.success, t)!,
          warning: Color.lerp(warning, other.warning, t)!,
        );
}
