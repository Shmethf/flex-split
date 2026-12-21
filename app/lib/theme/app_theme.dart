import 'package:material_ui/material_ui.dart';

class AppTheme {
  static const List<Color> profilePalette = [
    Color(0xFF38BDF8),
    Color(0xFF34D399),
    Color(0xFFF59E0B),
    Color(0xFFA78BFA),
    Color(0xFFF472B6),
    Color(0xFFFB7185),
  ];

  static Color profileColorForIndex(int index) {
    return profilePalette[index.abs() % profilePalette.length];
  }

  static ThemeData dark() {
    const seed = Color(0xFF0EA5E9);
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: seed,
        brightness: Brightness.dark,
        surface: const Color(0xFF0F172A),
      ),
      scaffoldBackgroundColor: const Color(0xFF0B1120),
      cardTheme: CardThemeData(
        color: const Color(0xFF1E293B),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFF334155)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0F172A),
        surfaceTintColor: Colors.transparent,
      ),
    );
  }
}
