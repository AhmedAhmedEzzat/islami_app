import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/core/constants/constants.dart';
import 'package:sakina/core/constants/prefs_keys.dart';
import 'package:sakina/core/services/quran_meta.dart';
import 'package:sakina/core/services/quran_service.dart';
import 'package:sakina/core/services/radio_picks.dart';
import 'package:sakina/core/services/reader_prefs.dart';
import 'package:sakina/core/services/shared_prefs_helper.dart';
import 'package:sakina/core/services/tafsir_service.dart';
import 'package:sakina/core/state/radio_cubit.dart';
import 'package:sakina/core/state/radio_state.dart';
import 'package:sakina/core/state/settings_cubit.dart';
import 'package:sakina/core/theme/app_theme.dart';
import 'package:sakina/l10n/gen/app_localizations.dart';
import 'package:sakina/models/radio_channel.dart';
import 'package:sakina/modules/layout/quran/widgets/mushaf_page.dart';
import 'package:sakina/modules/layout/quran/widgets/reading_sheet.dart';
import 'package:sakina/modules/layout/radio/radio_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The last of the redesign plan: the radio's now-playing card and starred
/// stations, the text view as one scroll with printed-page markers and a
/// tafsir under each verse, and the text size slider kept for that view.
Widget _app(Widget page, {RadioCubit? radio, SettingsCubit? settings}) =>
    MultiBlocProvider(
      providers: [
        BlocProvider<SettingsCubit>(
          create: (_) => settings ?? (SettingsCubit()..load()),
        ),
        BlocProvider<RadioCubit>(create: (_) => radio ?? RadioCubit()),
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
        home: Scaffold(body: page),
      ),
    );

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
}

List<String> _sura(int n) =>
    QuranService.parseVerses(File('assets/quran/ar/$n.txt').readAsStringSync());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageServices.init();
  });

  group('radio', () {
    test('starred stations first, then the last played, then the rest', () {
      const names = ['a', 'b', 'c', 'd', 'e'];
      expect(RadioPicks.order(names, const [], null), [0, 1, 2, 3, 4]);
      expect(RadioPicks.order(names, const ['d', 'b'], 'e'), [1, 3, 4, 0, 2]);
      // A starred station that was also played last is not listed twice.
      expect(RadioPicks.order(names, const ['c'], 'c'), [2, 0, 1, 3, 4]);
    });

    testWidgets('a starred station moves to the top of the list', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(_app(const RadioView()));
      await tester.pump();
      final third = RadioChannel.channels[2].name;

      final star = find.descendant(
        of: find.byKey(const ValueKey('radio-station-2')),
        matching: find.byTooltip('Add to favourites'),
      );
      await tester.tap(star);
      await tester.pump();

      expect(RadioPicks.favourites(), [third]);
      final top = tester.getTopLeft(
        find.byKey(const ValueKey('radio-station-2')),
      );
      final first = tester.getTopLeft(
        find.byKey(const ValueKey('radio-station-0')),
      );
      expect(top.dy, lessThan(first.dy));
    });

    testWidgets('the station played last opens at the top next time', (
      tester,
    ) async {
      _phone(tester);
      await RadioPicks.rememberPlayed(RadioChannel.channels[4].name);
      await tester.pumpWidget(_app(const RadioView()));
      await tester.pump();

      final played = tester.getTopLeft(
        find.byKey(const ValueKey('radio-station-4')),
      );
      final first = tester.getTopLeft(
        find.byKey(const ValueKey('radio-station-0')),
      );
      expect(played.dy, lessThan(first.dy));
    });

    testWidgets('the station on air shows large above the list', (
      tester,
    ) async {
      _phone(tester);
      final radio = RadioCubit();
      await tester.pumpWidget(_app(const RadioView(), radio: radio));
      await tester.pump();
      expect(find.byKey(RadioView.nowPlayingKey), findsNothing);

      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      radio.emit(const RadioState(currentIndex: 1, isPlaying: true));
      await tester.pump();
      await tester.pump();

      final card = find.byKey(RadioView.nowPlayingKey);
      expect(card, findsOneWidget);
      expect(
        find.descendant(
          of: card,
          matching: find.text(RadioChannel.channels[1].name),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.byTooltip('Sleep timer')),
        findsOneWidget,
      );
    });
  });

  group('text view', () {
    final baqarah = Constants.suraDataLists[1];
    late QuranMeta meta;

    setUpAll(() {
      meta = QuranMeta.parse(File('assets/quran/meta.json').readAsStringSync());
      QuranMeta.debugInstance = meta;
    });
    tearDownAll(() => QuranMeta.debugInstance = null);

    Future<void> pumpText(
      WidgetTester tester, {
      int? initialAyah,
      bool showTafsir = false,
      ValueChanged<int>? onPage,
      int? highlight,
      double fontScale = 1,
      Tafsir tafsir = Tafsir.muyassar,
    }) async {
      _phone(tester);
      await tester.pumpWidget(
        _app(
          MushafPage(
            sura: baqarah,
            verses: _sura(2),
            fontScale: fontScale,
            initialAyah: initialAyah,
            showTafsir: showTafsir,
            tafsir: tafsir,
            onPrintedPage: onPage,
            highlightVerse: highlight,
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('marks where each printed page starts', (tester) async {
      await pumpText(tester);
      expect(find.byKey(MushafPage.pageMarkerKey(2)), findsOneWidget);
      expect(find.text('Page 2 · Juz 1 · Hizb 1'), findsOneWidget);
    });

    testWidgets('opens at a verse asked for, on its printed page', (
      tester,
    ) async {
      final page = meta.pageOf(const VerseRef(2, 100));
      await pumpText(tester, initialAyah: 100);

      final marker = find.byKey(MushafPage.pageMarkerKey(page));
      expect(marker, findsOneWidget);
      // At the top of the screen, not scrolled to from the sura's start.
      expect(tester.getTopLeft(marker).dy, lessThan(100));
    });

    testWidgets('scrolling keeps the place as sura, verse and page', (
      tester,
    ) async {
      final pages = <int>[];
      await pumpText(tester, onPage: pages.add);

      await tester.dragUntilVisible(
        find.byKey(MushafPage.pageMarkerKey(4)),
        find.byType(CustomScrollView),
        const Offset(0, -300),
      );
      // Bring that marker to the top of the screen and stop there.
      final y = tester.getTopLeft(find.byKey(MushafPage.pageMarkerKey(4))).dy;
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      position.jumpTo(position.pixels + y - 5);
      await tester.pump();

      expect(pages.last, 4);
      final first = LocalStorageServices.getInt(PrefsKeys.suraPosition('2'))!;
      expect(meta.pageOf(VerseRef(2, first + 1)), 4);
    });

    testWidgets('shows a short tafsir under each verse when asked', (
      tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('tafsir');
      addTearDown(() => dir.deleteSync(recursive: true));
      final text = List.generate(286, (i) => 'tafsir of verse ${i + 1}');
      File('${dir.path}/ar.muyassar-2.json')
          .writeAsStringSync('[${text.map((t) => '"$t"').join(',')}]');
      TafsirService.configure(dir: dir);
      // Read once for real, so the screen finds it already in memory.
      await tester.runAsync(() => TafsirService.forSura(Tafsir.muyassar, 2));

      await pumpText(tester, showTafsir: true);
      await tester.pump();

      expect(
        find.descendant(
          of: find.byKey(MushafPage.tafsirKey(1)),
          matching: find.text('tafsir of verse 1'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows Al-Sa\'di once, after the last verse it explains', (
      tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('tafsir');
      addTearDown(() => dir.deleteSync(recursive: true));
      // Verses 1-3 explained together, then 4-5, then one verse at a time.
      final text = [
        for (var i = 1; i <= 286; i++)
          i <= 3 ? 'verses 1-3' : (i <= 5 ? 'verses 4-5' : 'verse $i'),
      ];
      File('${dir.path}/saadi-2.json').writeAsStringSync(jsonEncode(text));
      TafsirService.configure(dir: dir);
      await tester.runAsync(() => TafsirService.forSura(Tafsir.saadi, 2));

      await pumpText(tester, showTafsir: true, tafsir: Tafsir.saadi);
      await tester.pump();

      Finder under(int ayah, String t) => find.descendant(
        of: find.byKey(MushafPage.tafsirKey(ayah)),
        matching: find.text(t),
      );
      expect(under(1, 'verses 1-3'), findsNothing);
      expect(under(2, 'verses 1-3'), findsNothing);
      expect(under(3, 'verses 1-3'), findsOneWidget);
      expect(under(4, 'verses 4-5'), findsNothing);
      expect(under(5, 'verses 4-5'), findsOneWidget);
    });
  });

  group('text view during recitation', () {
    late Directory tafsirDir;

    setUpAll(() async {
      QuranMeta.debugInstance = QuranMeta.parse(
        File('assets/quran/meta.json').readAsStringSync(),
      );
      // A tafsir line under every verse, loaded here rather than left over
      // from an earlier test, so the verses stand as far apart as on a phone.
      tafsirDir = Directory.systemTemp.createTempSync('tafsir');
      File('${tafsirDir.path}/ar.muyassar-2.json').writeAsStringSync(
        jsonEncode(List.generate(286, (i) => 'tafsir of verse ${i + 1}')),
      );
      TafsirService.configure(dir: tafsirDir);
      await TafsirService.forSura(Tafsir.muyassar, 2);
    });
    tearDownAll(() {
      QuranMeta.debugInstance = null;
      tafsirDir.deleteSync(recursive: true);
    });

    Widget text({int? highlight, bool tafsir = false}) => _app(
      MushafPage(
        sura: Constants.suraDataLists[1],
        verses: _sura(2),
        fontScale: 2,
        showTafsir: tafsir,
        highlightVerse: highlight,
      ),
    );

    bool onScreen(WidgetTester tester, Finder f) {
      final r = tester.getRect(f);
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      return r.top >= 0 && r.top < screen.height;
    }

    testWidgets('goes to a verse recited on a later page', (tester) async {
      _phone(tester);
      await tester.pumpWidget(text());
      await tester.pump();
      final page = QuranMeta.instance!.pageOf(const VerseRef(2, 60));
      expect(find.byKey(MushafPage.pageMarkerKey(page)), findsNothing);

      await tester.pumpWidget(text(highlight: 59));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      final marker = find.byKey(MushafPage.pageMarkerKey(page));
      expect(marker, findsOneWidget);
      expect(onScreen(tester, marker), isTrue);
    });

    testWidgets('keeps the verse itself in view, not only its page', (
      tester,
    ) async {
      _phone(tester);
      // Verses on their own, each with its tafsir under it, make page 2
      // several screens long at this size.
      await tester.pumpWidget(text(tafsir: true));
      await tester.pump();
      final fifth = find.byKey(MushafPage.tafsirKey(5));
      expect(onScreen(tester, fifth), isFalse);

      await tester.pumpWidget(text(highlight: 4, tafsir: true));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(onScreen(tester, fifth), isTrue);
    });
  });

  group('reading sheet', () {
    Future<SettingsCubit> openSheet(
      WidgetTester tester, {
      required bool mushaf,
    }) async {
      _phone(tester);
      final cubit = SettingsCubit()..load();
      await cubit.setMushafView(mushaf);
      await tester.pumpWidget(
        _app(
          SingleChildScrollView(child: ReadingSheet(cubit: cubit)),
          settings: cubit,
        ),
      );
      await tester.pump();
      return cubit;
    }

    testWidgets('the page view is sized by pinching, not a slider', (
      tester,
    ) async {
      await openSheet(tester, mushaf: true);
      expect(find.byKey(ReadingSheet.textSizeKey), findsNothing);
      expect(find.byKey(ReadingSheet.textTafsirKey), findsNothing);
      expect(find.textContaining('Pinch the page'), findsOneWidget);
    });

    testWidgets('the text view keeps the size when the finger lifts', (
      tester,
    ) async {
      final cubit = await openSheet(tester, mushaf: false);
      final before = cubit.state.quranFontScale;

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(ReadingSheet.textSizeKey)),
      );
      await gesture.moveBy(const Offset(120, 0));
      await tester.pump();
      expect(cubit.state.quranFontScale, before, reason: 'not saved mid-drag');

      await gesture.up();
      await tester.pump();
      expect(cubit.state.quranFontScale, greaterThan(before));
    });

    testWidgets('the text view can show a tafsir under each verse', (
      tester,
    ) async {
      await openSheet(tester, mushaf: false);
      expect(ReaderPrefs.textTafsir, isFalse);

      await tester.tap(find.byKey(ReadingSheet.textTafsirKey));
      await tester.pump();

      expect(ReaderPrefs.textTafsir, isTrue);
    });
  });
}
