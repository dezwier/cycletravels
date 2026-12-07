import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart';

import '../../theme/map_chrome_theme.dart';

class AppTheme {
  /// Muted sage used as the Material seed / primary / FAB / switch color.
  static const Color darkGreen = Color(0xFF5E8B73);

  /// Page behind cards. Slightly darker than the card face so white cards read.
  static const Color pageLight = Color(0xFFEEEEEE);
  static const Color pageDark = Color(0xFF121212);

  /// Same fill as the elevation / map cards.
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color cardDark = Color(0xFF1E1E1E);

  static const BorderRadius cardRadius = BorderRadius.all(Radius.circular(8));

  static Color cardFill(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? cardDark
        : cardLight;
  }

  static List<BoxShadow> cardShadows(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
        blurRadius: 8,
        spreadRadius: 0,
        offset: Offset.zero,
      ),
    ];
  }

  static CardThemeData _cardTheme(Color fill) {
    return CardThemeData(
      color: fill,
      elevation: 0,
      margin: EdgeInsets.zero,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: cardRadius),
    );
  }

  static SwitchThemeData get _switchTheme => SwitchThemeData(
    thumbColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.selected)) return darkGreen;
      return null;
    }),
    trackColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.selected)) {
        return darkGreen.withValues(alpha: 0.45);
      }
      return null;
    }),
  );

  /// Square pulses in the map and photo colours (lfd_ui PulsePlaceholder).
  static PulseTheme _pulseTheme(Brightness brightness) => PulseTheme(
    color: MapChromeTheme.imagePlaceholderFor(brightness),
    highlight: MapChromeTheme.imagePlaceholderPulseFor(brightness),
    mapColor: MapChromeTheme.mapLandFor(brightness),
    mapHighlight: MapChromeTheme.mapLandPulseFor(brightness),
    borderRadius: BorderRadius.zero,
  );

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      extensions: [_pulseTheme(Brightness.light)],
      colorScheme: ColorScheme.fromSeed(
        seedColor: darkGreen,
        brightness: Brightness.light,
      ).copyWith(surface: pageLight, surfaceTint: Colors.transparent),
      primaryColor: darkGreen,
      scaffoldBackgroundColor: pageLight,
      cardTheme: _cardTheme(cardLight),
      appBarTheme: const AppBarTheme(
        backgroundColor: pageLight,
        foregroundColor: Colors.black87,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: darkGreen,
          foregroundColor: Colors.white,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: darkGreen,
        foregroundColor: Colors.white,
      ),
      switchTheme: _switchTheme,
      inputDecorationTheme: InputDecorationTheme(
        focusedBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: darkGreen, width: 2),
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: pageLight,
        indicatorColor: darkGreen.withValues(alpha: 0.2),
        labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 12)),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? const IconThemeData(color: darkGreen)
              : null,
        ),
      ),
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      extensions: [_pulseTheme(Brightness.dark)],
      colorScheme: ColorScheme.fromSeed(
        seedColor: darkGreen,
        brightness: Brightness.dark,
      ).copyWith(surface: pageDark, surfaceTint: Colors.transparent),
      primaryColor: darkGreen,
      scaffoldBackgroundColor: pageDark,
      cardTheme: _cardTheme(cardDark),
      appBarTheme: const AppBarTheme(
        backgroundColor: pageDark,
        foregroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: darkGreen,
          foregroundColor: Colors.white,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: darkGreen,
        foregroundColor: Colors.white,
      ),
      switchTheme: _switchTheme,
      inputDecorationTheme: InputDecorationTheme(
        focusedBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: darkGreen, width: 2),
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: pageDark,
        indicatorColor: darkGreen.withValues(alpha: 0.3),
        labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 12)),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? const IconThemeData(color: darkGreen)
              : null,
        ),
      ),
    );
  }
}
