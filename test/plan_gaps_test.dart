import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/core/constants/prefs_keys.dart';
import 'package:sakina/core/services/hadeth_service.dart';
import 'package:sakina/core/services/mushaf_layout.dart';
import 'package:sakina/core/services/recent_suras.dart';
import 'package:sakina/core/services/shared_prefs_helper.dart';
import 'package:sakina/core/state/bookmarks_cubit.dart';
import 'package:sakina/core/state/quran_player_cubit.dart';
import 'package:sakina/core/state/radio_cubit.dart';
import 'package:sakina/core/state/settings_cubit.dart';
import 'package:sakina/core/state/verse_notes_cubit.dart';
import 'package:sakina/core/theme/app_theme.dart';
import 'package:sakina/l10n/gen/app_localizations.dart';
import 'package:sakina/models/hadeth_data_model.dart';
import 'package:sakina/modules/home/home_view.dart';
import 'package:sakina/modules/layout/hadeth/hadeth_details_view.dart';
import 'package:sakina/modules/layout/onboarding/on_boarding_screen.dart';
import 'package:sakina/modules/layout/quran/quran_view.dart';
import 'package:sakina/modules/layout/quran/widgets/continue_reading_tile.dart';
import 'package:sakina/modules/layout/quran/widgets/madani_mushaf.dart';
import 'package:sakina/modules/settings/settings_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The parts of the redesign plan added last: continue reading on the Quran
/// list, the reminders guide from Home and Settings, hadith reading, one
/// letter size per mushaf page and pinch to enlarge it.
Widget _host(Widget page) => MultiBlocProvider(
  providers: [
    BlocProvider<SettingsCubit>(create: (_) => SettingsCubit()..load()),
    BlocProvider<RadioCubit>(create: (_) => RadioCubit()),
    BlocProvider<BookmarksCubit>(create: (_) => BookmarksCubit()),
    BlocProvider<VerseNotesCubit>(create: (_) => VerseNotesCubit()),
    BlocProvider<QuranPlayerCubit>(
      create: (ctx) => QuranPlayerCubit(radio: ctx.read<RadioCubit>()),
    ),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('en'),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: page,
  ),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'recent-sura-index': ['17'],
    });
    await LocalStorageServices.init();
    RecentSuras.reload();
  });

  testWidgets('the Quran list opens on the sura last read', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_host(const QuranView()));
    await _settle(tester);
    expect(find.byType(ContinueReadingTile), findsOneWidget);
    // Above the tabs, so it is there whichever tab was open.
    final tile = tester.getTopLeft(find.byType(ContinueReadingTile));
    final tabs = tester.getTopLeft(find.byType(TabBar));
    expect(tile.dy, lessThan(tabs.dy));
  });

  testWidgets('the Quran list has no continue row before any reading', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageServices.init();
    RecentSuras.reload();
    _phone(tester);
    await tester.pumpWidget(_host(const QuranView()));
    await _settle(tester);
    expect(find.byType(ContinueReadingTile), findsNothing);
  });

  testWidgets('Home\'s reminders card opens the reminders guide', (
    tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(_host(const HomeView()));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('home-reminders-setup')));
    await _settle(tester);
    expect(find.byKey(RemindersGuideView.pageKey), findsOneWidget);
    expect(find.byType(SwitchListTile), findsWidgets);
  });

  testWidgets('Settings opens the same guide', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_host(const SettingsView()));
    await _settle(tester);
    final tile = find.byKey(const ValueKey('settings-reminders-guide'));
    await tester.scrollUntilVisible(
      tile,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(tile);
    await _settle(tester);
    await tester.tap(tile);
    await _settle(tester);
    expect(find.byKey(RemindersGuideView.pageKey), findsOneWidget);
  });

  group('hadith', () {
    final all = HadethService.parse(
      File('assets/hadeth/hadeth.json').readAsStringSync(),
    );
    Future<HadethDataModel> firstHadith(WidgetTester tester) async =>
        all.firstWhere((h) => h.collection == HadethCollection.nawawi);

    testWidgets('reads on to the next and back', (tester) async {
      final first = await firstHadith(tester);
      _phone(tester);
      await tester.pumpWidget(
        _host(HadethDetailsView(hadeth: first, siblings: all)),
      );
      await _settle(tester);
      expect(find.text(first.title), findsWidgets);
      await tester.scrollUntilVisible(
        find.byKey(HadethDetailsView.previousKey),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      final previous = tester.widget<OutlinedButton>(
        find.byKey(HadethDetailsView.previousKey),
      );
      expect(previous.onPressed, isNull, reason: 'the first has none before');

      await tester.ensureVisible(find.byKey(HadethDetailsView.nextKey));
      await tester.tap(find.byKey(HadethDetailsView.nextKey));
      await _settle(tester);
      expect(find.text(first.title), findsNothing);

      await tester.scrollUntilVisible(
        find.byKey(HadethDetailsView.previousKey),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byKey(HadethDetailsView.previousKey));
      await tester.tap(find.byKey(HadethDetailsView.previousKey));
      await _settle(tester);
      expect(find.text(first.title), findsWidgets);
    });

    testWidgets('keeps the text size the reader picks', (tester) async {
      final first = await firstHadith(tester);
      _phone(tester);
      SharedPreferences.setMockInitialValues({
        HadethDetailsView.fontScaleKey: 1.5,
      });
      await LocalStorageServices.init();
      await tester.pumpWidget(
        _host(HadethDetailsView(hadeth: first, siblings: all)),
      );
      await _settle(tester);
      final paragraph = tester.widget<Text>(
        find.text(first.content.first).first,
      );
      expect(paragraph.style!.fontSize, closeTo(19 * 1.5, 0.01));

      await tester.tap(find.byKey(HadethDetailsView.textSizeKey));
      await _settle(tester);
      expect(find.byType(Slider), findsOneWidget);
    });

    testWidgets('has its actions along the bottom', (tester) async {
      final first = await firstHadith(tester);
      _phone(tester);
      await tester.pumpWidget(
        _host(HadethDetailsView(hadeth: first, siblings: all)),
      );
      await _settle(tester);
      final fav = find.byKey(HadethDetailsView.favouriteKey);
      expect(fav, findsOneWidget);
      expect(
        tester.getCenter(fav).dy,
        greaterThan(tester.view.physicalSize.height / 2.625 - 120),
      );
    });
  });

  group('one letter size per mushaf page', () {
    double measure(String text, double size) => text.length * size * 0.5;

    test('a page whose lines fit keeps its size', () {
      expect(MushafSheet.fitSize(['a' * 40], 20, 400, measure), 20);
    });

    test('a line a little too long steps the whole page down', () {
      // 42 letters at 20 is 420 wide, 5% over 400.
      final size = MushafSheet.fitSize(['a' * 10, 'a' * 42], 20, 400, measure);
      expect(size, lessThan(20));
      expect(measure('a' * 42, size), lessThanOrEqualTo(400));
      expect((size * 4) % 1, 0, reason: "quarter-point steps");
    });

    test('a line far too long is left to shrink on its own', () {
      expect(MushafSheet.fitSize(['a' * 60], 20, 400, measure), 20);
    });
  });

  testWidgets('pinching the mushaf page enlarges the text and keeps it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({PrefsKeys.quranFontScale: 1.0});
    await LocalStorageServices.init();
    final layout = MushafLayout.parse(
      File('assets/quran/mushaf.json').readAsStringSync(),
    );
    late SettingsCubit cubit;
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => cubit = SettingsCubit()..load(),
        child: MaterialApp(
          home: Scaffold(body: MadaniMushaf(layout: layout, initialPage: 3)),
        ),
      ),
    );
    await tester.pump();

    final centre = tester.getCenter(find.byType(MadaniMushaf));
    final a = await tester.startGesture(centre - const Offset(40, 0));
    final b = await tester.startGesture(
      centre + const Offset(40, 0),
      pointer: 2,
    );
    await tester.pump();
    for (var i = 1; i <= 5; i++) {
      await a.moveTo(centre - Offset(40.0 + i * 8, 0));
      await b.moveTo(centre + Offset(40.0 + i * 8, 0));
      await tester.pump();
    }
    // Live while the fingers are down.
    expect(
      tester.widget<MushafSheet>(find.byType(MushafSheet).first).zoom,
      greaterThan(1.4),
    );
    await a.up();
    await b.up();
    await tester.pump();
    expect(cubit.state.quranFontScale, closeTo(2.0, 0.051));
    expect(tester.takeException(), isNull);
  });

  testWidgets('two fingers that rest on the page change no size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // A size under 100%, set on the text view.
    SharedPreferences.setMockInitialValues({PrefsKeys.quranFontScale: 0.8});
    await LocalStorageServices.init();
    final layout = MushafLayout.parse(
      File('assets/quran/mushaf.json').readAsStringSync(),
    );
    late SettingsCubit cubit;
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => cubit = SettingsCubit()..load(),
        child: MaterialApp(
          home: Scaffold(body: MadaniMushaf(layout: layout, initialPage: 3)),
        ),
      ),
    );
    await tester.pump();

    final centre = tester.getCenter(find.byType(MadaniMushaf));
    final a = await tester.startGesture(centre - const Offset(40, 0));
    final b = await tester.startGesture(
      centre + const Offset(40, 0),
      pointer: 2,
    );
    await tester.pump();
    await a.up();
    await b.up();
    await tester.pump();

    expect(cubit.state.quranFontScale, 0.8);
  });
}
