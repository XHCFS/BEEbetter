import 'package:material_ui/material_ui.dart';

abstract final class BeeTheme {
  static const paper = Color(0xfffbf7ef);
  static const ink = Color(0xff2d1e3e);
  static const night = Color(0xff1b1325);
  static const honey = Color(0xfff2b33d);
  static const peach = Color(0xffffebc4);

  static ThemeData theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final fg = dark ? paper : ink;
    final bg = dark ? night : paper;
    final surface = dark ? const Color(0xff30243b) : const Color(0xfffffcf7);
    final scheme = ColorScheme.fromSeed(seedColor: ink, brightness: brightness)
        .copyWith(
          surface: bg,
          onSurface: fg,
          primary: dark ? honey : ink,
          onPrimary: dark ? ink : paper,
          primaryContainer: peach,
          onPrimaryContainer: ink,
          secondaryContainer: honey,
          onSecondaryContainer: ink,
          surfaceContainerLow: surface,
          surfaceContainer: surface,
          outlineVariant: dark
              ? const Color(0xff584867)
              : const Color(0xffded7cd),
        );
    return ThemeData(
      colorScheme: scheme,
      fontFamily: 'Noto Sans',
      scaffoldBackgroundColor: bg,
      appBarTheme: AppBarThemeData(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: bg,
        indicatorColor: honey,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? ink : fg,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          backgroundColor: honey,
          foregroundColor: ink,
          textStyle: const TextStyle(
            fontFamily: 'Noto Sans',
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }
}
