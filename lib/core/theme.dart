/// SodaPulse iOS — theme tokens (dark-first, glass surfaces).
library;

import 'package:flutter/material.dart';

/// Version-agnostic alpha helper (works on every Flutter 3.x).
Color fade(Color c, double a) => c.withOpacity(a.clamp(0.0, 1.0));

class SodaTheme {
  static const Color bg = Color(0xFF09090B);
  static const Color surface = Color(0xFF141418);
  static const Color surfaceHi = Color(0xFF1D1D23);
  static const Color accent = Color(0xFF7C5CFF);
  static const Color accent2 = Color(0xFF22D3EE);
  static const Color text = Color(0xFFF4F4F5);
  static const Color textDim = Color(0xFF9CA3AF);
  static const Color border = Color(0xFF27272A);

  static ThemeData dark() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(
        primary: accent,
        secondary: accent2,
        surface: surface,
        onSurface: text,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        foregroundColor: text,
      ),
      textTheme: base.textTheme.apply(bodyColor: text, displayColor: text),
      dividerColor: border,
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: border,
        thumbColor: text,
        overlayColor: fade(accent, 0.18),
        trackHeight: 3,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: fade(accent, 0.22),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 11, color: textDim),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHi,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        hintStyle: const TextStyle(color: textDim),
      ),
    );
  }

  static BoxDecoration glass({double radius = 20}) => BoxDecoration(
    color: fade(surface, 0.72),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: fade(Colors.white, 0.06)),
  );
}
