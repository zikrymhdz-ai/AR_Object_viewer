// ignore_for_file: deprecated_member_use
// Flutter 3.50 moved Material into package:material_ui, but
// ar_flutter_plugin_plus still depends on package:flutter/material.dart for
// its ARView and ScaffoldMessenger. Using the same library keeps the AR
// plugin's theme, snackbars and overlays fully compatible with this app.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Colour palette for the app. A deep ink background keeps attention on the
/// 3D objects while mint and amber provide clear accents for actions/status.
abstract final class AppColors {
  static const Color ink = Color(0xFF070B10);
  static const Color background = Color(0xFF0A0F15);
  static const Color surface = Color(0xFF101821);
  static const Color surfaceHigh = Color(0xFF17222E);
  static const Color surfaceHighest = Color(0xFF1E2C3A);
  static const Color outline = Color(0xFF2B3A49);
  static const Color outlineSoft = Color(0xFF1D2935);

  static const Color mint = Color(0xFF7CE7D8);
  static const Color mintStrong = Color(0xFF4FD1C0);
  static const Color mintDeep = Color(0xFF0E3A36);

  static const Color amber = Color(0xFFFFC36B);
  static const Color coral = Color(0xFFFF8D7A);

  static const Color text = Color(0xFFF4F7FA);
  static const Color textMuted = Color(0xFF9AA9B8);
  static const Color textFaint = Color(0xFF6C7C8C);
}

/// Material 3 dark theme used across the app.
abstract final class AppTheme {
  static const String displayFont = 'SpaceGrotesk';
  static const String bodyFont = 'Manrope';

  static ThemeData get dark {
    const scheme = ColorScheme.dark(
      primary: AppColors.mint,
      onPrimary: Color(0xFF04231F),
      primaryContainer: AppColors.mintDeep,
      onPrimaryContainer: Color(0xFFC9FFF8),
      secondary: AppColors.amber,
      onSecondary: Color(0xFF2C1B00),
      secondaryContainer: Color(0xFF42300F),
      onSecondaryContainer: Color(0xFFFFE3B8),
      tertiary: AppColors.coral,
      onTertiary: Color(0xFF3B0A02),
      error: Color(0xFFFFB4AB),
      onError: Color(0xFF690005),
      errorContainer: Color(0xFF5A1512),
      onErrorContainer: Color(0xFFFFDAD6),
      surface: AppColors.surface,
      onSurface: AppColors.text,
      surfaceContainerLowest: AppColors.background,
      surfaceContainerLow: AppColors.surface,
      surfaceContainer: AppColors.surfaceHigh,
      surfaceContainerHigh: AppColors.surfaceHighest,
      surfaceContainerHighest: Color(0xFF243443),
      onSurfaceVariant: AppColors.textMuted,
      outline: AppColors.outline,
      outlineVariant: AppColors.outlineSoft,
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: AppColors.text,
      onInverseSurface: AppColors.background,
      inversePrimary: AppColors.mintDeep,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      fontFamily: bodyFont,
    );

    final text = base.textTheme;

    return base.copyWith(
      textTheme: text.copyWith(
        displayLarge: const TextStyle(
          fontFamily: displayFont,
          fontSize: 42,
          fontWeight: FontWeight.w700,
          height: 1.06,
          letterSpacing: -1.5,
          color: AppColors.text,
        ),
        headlineLarge: const TextStyle(
          fontFamily: displayFont,
          fontSize: 34,
          fontWeight: FontWeight.w700,
          height: 1.1,
          letterSpacing: -1.0,
          color: AppColors.text,
        ),
        headlineMedium: const TextStyle(
          fontFamily: displayFont,
          fontSize: 30,
          fontWeight: FontWeight.w700,
          height: 1.12,
          letterSpacing: -0.7,
          color: AppColors.text,
        ),
        headlineSmall: const TextStyle(
          fontFamily: displayFont,
          fontSize: 24,
          fontWeight: FontWeight.w600,
          height: 1.18,
          letterSpacing: -0.4,
          color: AppColors.text,
        ),
        titleLarge: const TextStyle(
          fontFamily: displayFont,
          fontSize: 21,
          fontWeight: FontWeight.w600,
          height: 1.2,
          letterSpacing: -0.2,
          color: AppColors.text,
        ),
        titleMedium: const TextStyle(
          fontFamily: displayFont,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          height: 1.25,
          color: AppColors.text,
        ),
        titleSmall: const TextStyle(
          fontFamily: bodyFont,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          height: 1.3,
          color: AppColors.text,
        ),
        bodyLarge: const TextStyle(
          fontFamily: bodyFont,
          fontSize: 16,
          fontWeight: FontWeight.w500,
          height: 1.6,
          color: AppColors.text,
        ),
        bodyMedium: const TextStyle(
          fontFamily: bodyFont,
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
          height: 1.6,
          color: AppColors.text,
        ),
        bodySmall: const TextStyle(
          fontFamily: bodyFont,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          height: 1.5,
          color: AppColors.textMuted,
        ),
        labelLarge: const TextStyle(
          fontFamily: bodyFont,
          fontSize: 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
        labelMedium: const TextStyle(
          fontFamily: bodyFont,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
        labelSmall: const TextStyle(
          fontFamily: bodyFont,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: AppColors.text,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        hintStyle: const TextStyle(
          color: AppColors.textFaint,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
        prefixIconColor: AppColors.textMuted,
        suffixIconColor: AppColors.textMuted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 17,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: AppColors.outlineSoft),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: AppColors.mint, width: 1.4),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
        showDragHandle: false,
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.outlineSoft,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.mint,
          foregroundColor: const Color(0xFF04231F),
          minimumSize: const Size(0, 56),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          textStyle: const TextStyle(
            fontFamily: bodyFont,
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.1,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          elevation: 0,
          disabledBackgroundColor: AppColors.surfaceHighest,
          disabledForegroundColor: AppColors.textFaint,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.text,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          side: const BorderSide(color: AppColors.outline),
          textStyle: const TextStyle(
            fontFamily: bodyFont,
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.mint,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle: const TextStyle(
            fontFamily: bodyFont,
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceHighest,
        contentTextStyle: const TextStyle(
          fontFamily: bodyFont,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: AppColors.text,
        ),
        actionTextColor: AppColors.mint,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.mint,
        linearTrackColor: AppColors.surfaceHighest,
        circularTrackColor: AppColors.surfaceHighest,
      ),
    );
  }
}
