import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sakina/core/services/reader_prefs.dart';
import 'package:sakina/core/services/shared_prefs_helper.dart';
import 'package:sakina/core/state/settings_cubit.dart';
import 'package:sakina/core/state/settings_state.dart';
import 'package:sakina/core/theme/app_theme.dart';
import 'package:sakina/l10n/gen/app_localizations.dart';
import 'package:sakina/modules/layout/quran/widgets/reading_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SettingsCubit cubit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageServices.init();
    cubit = SettingsCubit()..load();
  });

  tearDown(() => cubit.close());

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('en'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: ReadingSheet(cubit: cubit)),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'the sheet offers every paper colour, brightness and night after Isha',
    (tester) async {
      await pump(tester);
      for (final paper in MushafPaper.values) {
        expect(find.byKey(ReadingSheet.paperKey(paper)), findsOneWidget);
      }
      expect(find.byKey(ReadingSheet.brightnessKey), findsOneWidget);
      expect(find.byKey(ReadingSheet.nightAfterIshaKey), findsOneWidget);
    },
  );

  testWidgets('tapping a paper colour changes the page paper', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(ReadingSheet.paperKey(MushafPaper.sepia)));
    await tester.pump();
    expect(cubit.state.mushafPaper, MushafPaper.sepia);
  });

  testWidgets('night after Isha is off until it is switched on', (
    tester,
  ) async {
    await pump(tester);
    expect(ReaderPrefs.autoNight, isFalse);
    await tester.tap(find.byKey(ReadingSheet.nightAfterIshaKey));
    await tester.pump();
    expect(ReaderPrefs.autoNight, isTrue);
  });

  testWidgets('the brightness slider dims the page but never below its floor', (
    tester,
  ) async {
    await pump(tester);
    expect(ReaderPrefs.brightness, 1.0);
    await tester.drag(
      find.byKey(ReadingSheet.brightnessKey),
      const Offset(-2000, 0),
    );
    await tester.pump();
    expect(ReaderPrefs.brightness, ReaderPrefs.minBrightness);
  });
}
