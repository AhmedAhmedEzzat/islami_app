import 'package:material_ui/material_ui.dart';
// intl also exports TextDirection, which shadows the Flutter one.
import 'package:intl/intl.dart' hide TextDirection;

/// How the app writes numbers, times and dates, in one place.
///
/// In Arabic every number is in Arabic-Indic digits (١٢:٣٠), as on the Mushaf
/// pages, so a screen never mixes the two kinds. Times follow the phone's
/// 24-hour setting.
abstract final class AppFormat {
  static bool isArabic(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'ar';

  static String _locale(BuildContext context) =>
      Localizations.localeOf(context).toLanguageTag();

  /// [text] with its digits written for the language: 12 → ١٢ in Arabic.
  static String digits(BuildContext context, String text) =>
      isArabic(context) ? arabicIndic(text) : text;

  /// Every 0-9 in [text] as ٠-٩.
  static String arabicIndic(String text) => text.replaceAllMapped(
    RegExp('[0-9]'),
    (m) => String.fromCharCode(0x0660 + m[0]!.codeUnitAt(0) - 0x30),
  );

  static String number(BuildContext context, num value) =>
      digits(context, '$value');

  /// The clock time, in 12 or 24 hours as the phone is set.
  static String time(BuildContext context, DateTime time) {
    final locale = _locale(context);
    final format = MediaQuery.alwaysUse24HourFormatOf(context)
        ? DateFormat.Hm(locale)
        : DateFormat.jm(locale);
    return digits(context, format.format(time));
  }

  /// "Wednesday, 16 December 2026".
  static String longDate(BuildContext context, DateTime day) =>
      digits(context, DateFormat.yMMMMEEEEd(_locale(context)).format(day));

  /// Any other date pattern, with the digits for the language.
  static String date(BuildContext context, DateFormat format, DateTime day) =>
      digits(context, format.format(day));
}
