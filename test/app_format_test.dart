import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sakina/core/utils/app_format.dart';
import 'package:sakina/core/widgets/beads_icon.dart';

Future<BuildContext> _context(
  WidgetTester tester,
  Locale locale, {
  bool use24h = false,
}) async {
  late BuildContext captured;
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(alwaysUse24HourFormat: use24h),
      child: Localizations(
        locale: locale,
        delegates: GlobalMaterialLocalizations.delegates,
        child: Builder(
          builder: (context) {
            captured = context;
            return const SizedBox();
          },
        ),
      ),
    ),
  );
  return captured;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('ar');
  });

  final at = DateTime(2026, 12, 16, 15, 7);

  test('Arabic-Indic digits replace every Latin digit', () {
    expect(AppFormat.arabicIndic('12:30 - 2026'), '١٢:٣٠ - ٢٠٢٦');
  });

  testWidgets('Arabic times and dates use Arabic-Indic digits', (tester) async {
    final context = await _context(tester, const Locale('ar'));
    final time = AppFormat.time(context, at);
    expect(time, contains('٣:٠٧'));
    expect(time, isNot(contains(RegExp('[0-9]'))));
    expect(AppFormat.longDate(context, at), contains('٢٠٢٦'));
    expect(AppFormat.number(context, 33), '٣٣');
  });

  testWidgets('English keeps Latin digits and follows the 24-hour setting', (
    tester,
  ) async {
    var context = await _context(tester, const Locale('en'));
    expect(AppFormat.time(context, at), contains('3:07'));
    context = await _context(tester, const Locale('en'), use24h: true);
    expect(AppFormat.time(context, at), '15:07');
  });

  testWidgets('the beads icon paints at the icon size', (tester) async {
    await tester.pumpWidget(
      const Center(
        child: IconTheme(
          data: IconThemeData(size: 30, color: Color(0xFF1F6B57)),
          child: BeadsIcon(filled: true),
        ),
      ),
    );
    expect(tester.getSize(find.byType(BeadsIcon)), const Size(30, 30));
  });
}
