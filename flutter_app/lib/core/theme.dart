import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'utils.dart';

class AppColors {
  static const plum = Color(0xFF3B1F36);
  static const wine = Color(0xFF8E3B5A);
  static const roseGold = Color(0xFFC98B7A);
  static const gold = Color(0xFFD4A85F);
  static const teal = Color(0xFF3F7C85);
  static const cream = Color(0xFFFBF6F1);
  static const ink = Color(0xFF2A1A27);
  static const nightBg = Color(0xFF1B1420);
  static const nightSurface = Color(0xFF271C2B);

  static const hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3B1F36), Color(0xFF6E2C4E), Color(0xFFB0626F)],
  );
}

class AppTheme {
  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final dark = b == Brightness.dark;
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.wine, brightness: b).copyWith(
      primary: dark ? const Color(0xFFE5A3B9) : AppColors.wine,
      onPrimary: dark ? AppColors.plum : Colors.white,
      secondary: dark ? AppColors.gold : AppColors.roseGold,
      surface: dark ? AppColors.nightSurface : Colors.white,
      onSurface: dark ? const Color(0xFFF4EAF0) : AppColors.ink,
    );
    final base = ThemeData(brightness: b, colorScheme: scheme, useMaterial3: true);
    final body = GoogleFonts.nunitoTextTheme(base.textTheme).apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );
    TextStyle serif(TextStyle? s) =>
        GoogleFonts.playfairDisplay(textStyle: s, fontWeight: FontWeight.w700, color: scheme.onSurface);
    final text = body.copyWith(
      displaySmall: serif(body.displaySmall),
      headlineLarge: serif(body.headlineLarge),
      headlineMedium: serif(body.headlineMedium),
      headlineSmall: serif(body.headlineSmall),
      titleLarge: serif(body.titleLarge),
    );
    final bg = dark ? AppColors.nightBg : AppColors.cream;
    return base.copyWith(
      scaffoldBackgroundColor: bg,
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: scheme.onSurface,
        titleTextStyle: serif(text.titleLarge),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: dark ? AppColors.nightSurface : Colors.white,
        indicatorColor: scheme.primary.fade(0.18),
        labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? AppColors.nightSurface : Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: scheme.onSurface.fade(0.12))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: scheme.primary, width: 1.6)),
        errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: scheme.error)),
        focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: scheme.error, width: 1.6)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: BorderSide(color: scheme.onSurface.fade(0.12)),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
      }),
    );
  }
}
