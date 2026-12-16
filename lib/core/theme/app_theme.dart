import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_tokens.dart';

/// Material 3 themes for Sakina.
///
/// The palette is a deep emerald with a warm gold accent on ivory paper by
/// day, and on a green-black night sky in the dark. Material 3 derives every
/// role from [seed]; the roles people actually look at (surfaces, primary,
/// secondary, tertiary and their containers) are then pinned by hand, because
/// the derived tones came out grey-green in light mode and washed out in dark.
/// `test/theme_contrast_test.dart` checks each text/background pair against
/// WCAG AA, so a change here that hurts legibility fails CI.
///
/// Type: IBM Plex Sans Arabic for the interface, set once here rather than on
/// every `TextStyle`, with one type scale ([_textTheme]); Amiri for adhkar,
/// duas and ahadeth ([reading]); Amiri Quran for the Quran.
abstract final class AppTheme {
  static const Color seed = Color(0xFF1F6B57);

  static const String _fontFamily = 'Plex';

  /// Naskh for adhkar, duas and ahadeth.
  static const String readingFamily = 'Amiri';

  static ThemeData get light => _build(Brightness.light, SakinaColors.light);
  static ThemeData get dark => _build(Brightness.dark, SakinaColors.dark);

  static ThemeData _build(Brightness brightness, SakinaColors extras) {
    final scheme = schemeFor(brightness);

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: _fontFamily,
    );

    return base.copyWith(
      extensions: [extras],
      scaffoldBackgroundColor: scheme.surface,
      textTheme: _textTheme(base.textTheme),
      // One header style: every page title sits at the start, in the same
      // weight, on the page colour, as the tab headers do.
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 2,
        titleTextStyle: _textTheme(base.textTheme).titleLarge
            ?.copyWith(color: scheme.onSurface),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        backgroundColor: scheme.surfaceContainer,
        indicatorColor: scheme.secondaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => base.textTheme.labelMedium?.copyWith(
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w400,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.cardRadius),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        border: const OutlineInputBorder(
          borderRadius: AppRadius.pillRadius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: AppRadius.pillRadius,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.pillRadius,
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
      ),
      listTileTheme: const ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: AppRadius.cardRadius),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        space: 1,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.cardRadius),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    );
  }

  /// The colour scheme for [brightness]. Public so tests can check contrast.
  static ColorScheme schemeFor(Brightness brightness) {
    final derived = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    return brightness == Brightness.light
        ? derived.copyWith(
            primary: const Color(0xFF1F6B57),
            onPrimary: const Color(0xFFFFFFFF),
            primaryContainer: const Color(0xFFCDEBDF),
            onPrimaryContainer: const Color(0xFF07382B),
            secondary: const Color(0xFF4A6158),
            onSecondary: const Color(0xFFFFFFFF),
            secondaryContainer: const Color(0xFFDDE9E2),
            onSecondaryContainer: const Color(0xFF12271F),
            tertiary: const Color(0xFF835F1C),
            onTertiary: const Color(0xFFFFFFFF),
            tertiaryContainer: const Color(0xFFF7E4BD),
            onTertiaryContainer: const Color(0xFF392905),
            surface: const Color(0xFFFAF8F3),
            onSurface: const Color(0xFF1A1D1B),
            onSurfaceVariant: const Color(0xFF46504B),
            surfaceDim: const Color(0xFFDCDAD3),
            surfaceBright: const Color(0xFFFAF8F3),
            surfaceContainerLowest: const Color(0xFFFFFFFF),
            surfaceContainerLow: const Color(0xFFF3F1EA),
            surfaceContainer: const Color(0xFFEDEBE4),
            surfaceContainerHigh: const Color(0xFFE7E5DE),
            surfaceContainerHighest: const Color(0xFFE1DFD8),
            outline: const Color(0xFF747D78),
            outlineVariant: const Color(0xFFC8CDC8),
          )
        : derived.copyWith(
            primary: const Color(0xFF86D5B9),
            onPrimary: const Color(0xFF00382A),
            primaryContainer: const Color(0xFF145241),
            onPrimaryContainer: const Color(0xFFB8F0DA),
            secondary: const Color(0xFFB2CBBF),
            onSecondary: const Color(0xFF1E352C),
            secondaryContainer: const Color(0xFF314840),
            onSecondaryContainer: const Color(0xFFD2E8DD),
            tertiary: const Color(0xFFE3BE78),
            onTertiary: const Color(0xFF3F2D00),
            tertiaryContainer: const Color(0xFF5A4312),
            onTertiaryContainer: const Color(0xFFFFE0A8),
            surface: const Color(0xFF0E1412),
            onSurface: const Color(0xFFE2E8E4),
            onSurfaceVariant: const Color(0xFFBDC8C2),
            surfaceDim: const Color(0xFF0E1412),
            surfaceBright: const Color(0xFF333B37),
            surfaceContainerLowest: const Color(0xFF090E0C),
            surfaceContainerLow: const Color(0xFF151C19),
            surfaceContainer: const Color(0xFF19211E),
            surfaceContainerHigh: const Color(0xFF222B27),
            surfaceContainerHighest: const Color(0xFF2C3631),
            outline: const Color(0xFF88928D),
            outlineVariant: const Color(0xFF3E4843),
          );
  }

  /// One type scale for the whole app. Arabic needs generous line height or
  /// the vowel marks clip against the line above, so body text runs at 1.6.
  static TextTheme _textTheme(TextTheme base) {
    TextStyle? size(TextStyle? s, double px, FontWeight w, [double h = 1.35]) =>
        s?.copyWith(fontSize: px, fontWeight: w, height: h, letterSpacing: 0);
    return base.copyWith(
      displaySmall: size(base.displaySmall, 34, FontWeight.w700, 1.2),
      headlineMedium: size(base.headlineMedium, 26, FontWeight.w700, 1.25),
      headlineSmall: size(base.headlineSmall, 22, FontWeight.w700, 1.3),
      titleLarge: size(base.titleLarge, 19, FontWeight.w700),
      titleMedium: size(base.titleMedium, 16, FontWeight.w700),
      titleSmall: size(base.titleSmall, 14, FontWeight.w500),
      bodyLarge: size(base.bodyLarge, 16, FontWeight.w400, 1.6),
      bodyMedium: size(base.bodyMedium, 14, FontWeight.w400, 1.6),
      bodySmall: size(base.bodySmall, 12.5, FontWeight.w400, 1.5),
      labelLarge: size(base.labelLarge, 14, FontWeight.w500),
      labelMedium: size(base.labelMedium, 12, FontWeight.w500),
      labelSmall: size(base.labelSmall, 11, FontWeight.w500),
    );
  }

  /// Adhkar, duas and ahadeth: Amiri, large and airy.
  static TextStyle reading(BuildContext context, {double size = 19}) {
    return TextStyle(
      fontFamily: readingFamily,
      fontSize: size,
      height: 1.9,
      color: Theme.of(context).colorScheme.onSurface,
    );
  }

  /// The Quran verse style, sized by the user's font-scale setting.
  static TextStyle quranVerse(BuildContext context, double scale) {
    return TextStyle(
      fontFamily: 'AmiriQuran',
      fontSize: 18 * scale,
      height: 1.9,
      fontWeight: FontWeight.w500,
      color: Theme.of(context).extension<SakinaColors>()!.verseText,
    );
  }
}
