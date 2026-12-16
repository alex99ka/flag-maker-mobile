import 'package:flutter/material.dart';

/// The only place colours are written. Screens use Theme.of(context) or
/// [AppTokens]; test/theme_test.dart fails on any colour not listed here.
/// The palette approved on the design canvas (16.12.2026). The canvas uses
/// Heebo; the app keeps the bundled Rubik (offline, already licensed).
abstract final class AppTokens {
  static const seed = Color(0xFFD92D3F); // the flag red

  /// The dark header bar, in both themes.
  static const header = Color(0xFF141A24);
  static const onHeader = Color(0xFFE8EBF0);

  /// Bambu green, for the action that hands work to Bambu/the CRM.
  static const bambu = Color(0xFF00AE42);

  static const lightBg = Color(0xFFEEF0F4);
  static const lightCard = Color(0xFFFFFFFF);
  static const lightInk = Color(0xFF111827);
  static const lightMuted = Color(0xFF4B5563);

  static const darkBg = Color(0xFF0F141C);
  static const darkCard = Color(0xFF1A212D);
  static const darkInk = Color(0xFFE8EBF0);
  static const darkMuted = Color(0xFF9AA3B2);

  static const danger = Color(0xFFB42318);
  static const dangerDark = Color(0xFFF97066);

  /// Skeleton placeholders.
  static const skeletonLight = Color(0xFFDDE1E8);
  static const skeletonDark = Color(0xFF252D3A);

  static const all = <Color>[
    seed, header, onHeader, bambu, lightBg, lightCard, lightInk, lightMuted, darkBg, darkCard, darkInk,
    darkMuted, danger, dangerDark, skeletonLight, skeletonDark,
  ];
}

ThemeData appTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppTokens.seed,
    brightness: brightness,
  ).copyWith(
    primary: AppTokens.seed,
    surface: dark ? AppTokens.darkCard : AppTokens.lightCard,
    onSurface: dark ? AppTokens.darkInk : AppTokens.lightInk,
    onSurfaceVariant: dark ? AppTokens.darkMuted : AppTokens.lightMuted,
    error: dark ? AppTokens.dangerDark : AppTokens.danger,
  );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Rubik',
    scaffoldBackgroundColor: dark ? AppTokens.darkBg : AppTokens.lightBg,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppTokens.header,
      foregroundColor: AppTokens.onHeader,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      color: dark ? AppTokens.darkCard : AppTokens.lightCard,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

Color skeletonColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? AppTokens.skeletonDark
        : AppTokens.skeletonLight;
