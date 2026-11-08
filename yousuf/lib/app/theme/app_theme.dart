import 'package:flutter/material.dart';

import 'app_colors.dart';

/// ثيم التطبيق: فاتح وداكن، مبني على ألوان الهوية وخطوطها الثلاثة.
class AppTheme {
  AppTheme._();

  /// خط الواجهة الأساسي.
  static const String uiFont = 'IBM Plex Sans Arabic';

  /// خط العناوين والآيات.
  static const String displayFont = 'Amiri';

  /// خط الاسم اللاتيني YOUSUF.
  static const String latinFont = 'Cinzel';

  static ThemeData get light => _theme(Brightness.light);

  static ThemeData get dark => _theme(Brightness.dark);

  static ThemeData _theme(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final colorScheme = isLight
        ? ColorScheme.light(
            primary: AppColors.deepTeal,
            onPrimary: Colors.white,
            secondary: AppColors.deepSand,
            onSecondary: Colors.white,
            surface: Colors.white,
            onSurface: AppColors.ink,
            onSurfaceVariant: AppColors.inkSoft,
            outline: AppColors.shadow,
            surfaceContainerHighest: AppColors.shadow,
          )
        : ColorScheme.dark(
            primary: AppColors.brandTeal,
            onPrimary: AppColors.darkBackground,
            secondary: AppColors.sand,
            onSecondary: AppColors.darkBackground,
            surface: AppColors.darkSurface,
            onSurface: AppColors.cream,
            onSurfaceVariant: AppColors.shadow,
            outline: AppColors.brandTeal,
            surfaceContainerHighest: AppColors.darkBackground,
          );

    final baseText = ThemeData(brightness: brightness).textTheme;

    return ThemeData(
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor:
          isLight ? AppColors.cream : AppColors.darkBackground,
      fontFamily: uiFont,
      textTheme: baseText.copyWith(
        displayLarge: baseText.displayLarge?.copyWith(fontFamily: displayFont),
        displayMedium:
            baseText.displayMedium?.copyWith(fontFamily: displayFont),
        displaySmall: baseText.displaySmall?.copyWith(fontFamily: displayFont),
        headlineLarge:
            baseText.headlineLarge?.copyWith(fontFamily: displayFont),
        headlineMedium:
            baseText.headlineMedium?.copyWith(fontFamily: displayFont),
        headlineSmall:
            baseText.headlineSmall?.copyWith(fontFamily: displayFont),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor:
            isLight ? AppColors.cream : AppColors.darkBackground,
        foregroundColor: isLight ? AppColors.ink : AppColors.cream,
        centerTitle: true,
        elevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isLight ? Colors.white : AppColors.darkSurface,
        indicatorColor:
            isLight ? AppColors.shadow : AppColors.darkBackground,
      ),
    );
  }
}
