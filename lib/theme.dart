import 'package:material_ui/material_ui.dart';

/// ألوان هادئة: بدون ألوان صارخة أو تباين يتعب العين.
class Calm {
  static const bg = Color(0xFFF5F1E8);
  static const card = Color(0xFFFFFCF6);
  static const primary = Color(0xFF4F8A8B);
  static const primaryDark = Color(0xFF2F5D62);
  static const sky = Color(0xFFA7C7E7);
  static const sage = Color(0xFFB5CDA3);
  static const sand = Color(0xFFE9D8A6);
  static const peach = Color(0xFFF2C6A0);
  static const lavender = Color(0xFFC9BBDF);
  static const rose = Color(0xFFE8B4B8);
  static const good = Color(0xFF7FB77E);
  static const text = Color(0xFF33413E);
  static const muted = Color(0xFF7A8783);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Calm.primary,
    surface: Calm.bg,
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Cairo',
    fontFamilyFallback: const ['NotoEmoji'],
    colorScheme: scheme,
    scaffoldBackgroundColor: Calm.bg,
    textTheme: const TextTheme(
      displaySmall: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: Calm.text),
      headlineMedium: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Calm.text),
      titleLarge: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: Calm.text),
      titleMedium: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Calm.text),
      bodyLarge: TextStyle(fontSize: 20, color: Calm.text),
      bodyMedium: TextStyle(fontSize: 18, color: Calm.text),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 56),
        textStyle: const TextStyle(fontFamily: 'Cairo', fontFamilyFallback: ['NotoEmoji'], fontSize: 20, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 56),
        textStyle: const TextStyle(fontFamily: 'Cairo', fontFamilyFallback: ['NotoEmoji'], fontSize: 20, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    ),
  );
}
