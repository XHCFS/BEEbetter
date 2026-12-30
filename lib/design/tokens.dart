import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'touch.dart';

/// Grouped surfaces on a quiet grey page, ink for actions, honey only where something is alive:
/// streaks, progress and today's cell. Type follows the iOS scale, set in Inter.
abstract final class BeeTheme {
  static const ink = Color(0xff1c1c1e);
  static const paper = Color(0xfff2f2f7);
  static const night = Color(0xff000000);
  static const nightCard = Color(0xff1c1c1e);
  static const honey = Color(0xfff5a524);
  // honey dark enough to read as text on white
  static const honeyText = Color(0xffd98a00);
  static const honeySoft = Color(0xfffff1d6);
  static const green = Color(0xff34c759);

  static const radius = 16.0;
  static const gap = 16.0;

  static ThemeData theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final fg = dark ? const Color(0xfff2f2f7) : ink;
    final soft = dark ? const Color(0xff98989f) : const Color(0xff6e6e73);
    final card = dark ? nightCard : Colors.white;
    final fill = dark ? const Color(0xff2c2c2e) : const Color(0xffe9e9eb);
    final line = dark ? const Color(0xff38383a) : const Color(0xffe5e5ea);
    final accent = dark ? honey : honeyText;
    final scheme = ColorScheme.fromSeed(seedColor: honey, brightness: brightness).copyWith(
      surface: dark ? night : paper,
      onSurface: fg,
      onSurfaceVariant: soft,
      primary: fg,
      onPrimary: dark ? ink : Colors.white,
      primaryContainer: dark ? const Color(0xff3a2c10) : honeySoft,
      onPrimaryContainer: fg,
      secondary: accent,
      onSecondary: Colors.white,
      secondaryContainer: fill,
      onSecondaryContainer: fg,
      tertiary: honey,
      surfaceContainerLowest: card,
      surfaceContainerLow: card,
      surfaceContainer: card,
      surfaceContainerHigh: fill,
      surfaceContainerHighest: fill,
      outline: line,
      outlineVariant: line,
    );
    const family = 'Inter';
    const fallback = ['Noto Sans'];
    TextStyle t(double size, FontWeight w, double spacing, {double height = 1.25, Color? color}) => TextStyle(
          fontFamily: family,
          fontFamilyFallback: fallback,
          fontSize: size,
          fontWeight: w,
          height: height,
          letterSpacing: spacing,
          color: color ?? fg,
        );
    final text = TextTheme(
      displaySmall: t(34, FontWeight.w700, -0.9, height: 1.12),
      headlineLarge: t(34, FontWeight.w700, -0.9, height: 1.12),
      headlineMedium: t(28, FontWeight.w700, -0.7, height: 1.15),
      headlineSmall: t(22, FontWeight.w600, -0.5, height: 1.25),
      titleLarge: t(20, FontWeight.w600, -0.4),
      titleMedium: t(17, FontWeight.w600, -0.3),
      titleSmall: t(15, FontWeight.w600, -0.2),
      bodyLarge: t(17, FontWeight.w400, -0.3, height: 1.45),
      bodyMedium: t(15, FontWeight.w400, -0.2, height: 1.4),
      bodySmall: t(13, FontWeight.w400, -0.05, color: soft),
      labelLarge: t(17, FontWeight.w600, -0.3),
      labelMedium: t(13, FontWeight.w500, -0.05),
      labelSmall: t(12, FontWeight.w500, 0, color: soft),
    );
    const capsule = StadiumBorder();
    return ThemeData(
      colorScheme: scheme,
      fontFamily: family,
      fontFamilyFallback: fallback,
      textTheme: text,
      scaffoldBackgroundColor: scheme.surface,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: _Page()}),
      splashFactory: const Touch(),
      splashColor: fg.withAlpha(20),
      highlightColor: Colors.transparent,
      appBarTheme: AppBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: text.titleMedium,
        foregroundColor: fg,
        actionsIconTheme: IconThemeData(color: accent, size: 24),
        iconTheme: IconThemeData(color: accent, size: 24),
      ),
      iconTheme: IconThemeData(color: fg, size: 22),
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) => const Icon(CupertinoIcons.back, size: 28),
        closeButtonIconBuilder: (_) => const Icon(CupertinoIcons.xmark, size: 22),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card.withAlpha(dark ? 200 : 215),
        elevation: 0,
        height: 58,
        indicatorColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => t(10.5, FontWeight.w500, 0.1, color: s.contains(WidgetState.selected) ? accent : soft),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? accent : soft, size: 25),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 50),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          backgroundColor: fg,
          foregroundColor: dark ? ink : Colors.white,
          disabledBackgroundColor: fill,
          shape: capsule,
          elevation: 0,
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 50),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          foregroundColor: fg,
          backgroundColor: fill,
          side: BorderSide.none,
          shape: capsule,
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          shape: capsule,
          textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w500),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: accent)),
      chipTheme: ChipThemeData(
        backgroundColor: fill,
        selectedColor: fg,
        secondaryLabelStyle: text.labelMedium?.copyWith(color: dark ? ink : Colors.white),
        side: BorderSide.none,
        shape: capsule,
        labelStyle: text.labelMedium,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        showCheckmark: false,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: fill,
          selectedBackgroundColor: card,
          selectedForegroundColor: fg,
          foregroundColor: fg,
          side: BorderSide.none,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          textStyle: text.labelMedium,
          visualDensity: VisualDensity.compact,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: honey,
        inactiveTrackColor: fill,
        thumbColor: Colors.white,
        overlayColor: honey.withValues(alpha: .12),
        activeTickMarkColor: Colors.transparent,
        inactiveTickMarkColor: Colors.transparent,
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? green : fill),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const CircleBorder(),
        side: BorderSide(color: soft, width: 1.5),
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : Colors.transparent),
        checkColor: const WidgetStatePropertyAll(Colors.white),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : soft),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: honey,
        linearTrackColor: fill,
        borderRadius: BorderRadius.circular(100),
        linearMinHeight: 4,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: card,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: text.bodyLarge?.copyWith(color: soft),
        // an underline border keeps a floating label inside the field instead of cutting through its edge
        border: UnderlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: honey,
        selectionColor: honey.withAlpha(70),
        selectionHandleColor: honey,
      ),
      listTileTheme: ListTileThemeData(
        titleTextStyle: text.bodyLarge?.copyWith(height: 1.25),
        subtitleTextStyle: text.bodySmall,
        iconColor: soft,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 11,
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 0.5, space: 0.5, indent: 16),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xff2c2c2e) : ink,
        contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: dark ? nightCard : paper,
        showDragHandle: true,
        dragHandleColor: soft.withAlpha(90),
        dragHandleSize: const Size(36, 5),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: dark ? const Color(0xff2c2c2e) : card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

/// Android's own page change, back gesture included, in about half the time.
class _Page extends PredictiveBackPageTransitionsBuilder {
  const _Page();
  @override
  Duration get transitionDuration => Motion.page;
}
