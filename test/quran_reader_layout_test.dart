import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/core/services/shared_prefs_helper.dart';
import 'package:sakina/core/state/bookmarks_cubit.dart';
import 'package:sakina/core/state/verse_notes_cubit.dart';
import 'package:sakina/core/state/quran_player_cubit.dart';
import 'package:sakina/core/state/radio_cubit.dart';
import 'package:sakina/core/state/settings_cubit.dart';
import 'package:sakina/core/theme/app_theme.dart';
import 'package:sakina/l10n/gen/app_localizations.dart';
import 'package:sakina/modules/layout/layout_view.dart';
import 'package:sakina/modules/layout/quran/quran_details_view.dart';
import 'package:sakina/core/constants/prefs_keys.dart';
import 'package:sakina/core/services/recent_suras.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sakina/modules/layout/quran/widgets/madani_mushaf.dart';
import 'package:sakina/modules/layout/quran/widgets/quran_player_bar.dart';
import 'package:sakina/modules/layout/quran/widgets/verse_sheet.dart';
import 'package:sakina/modules/layout/quran/widgets/reading_sheet.dart';

/// The reader in page view on a phone with Android's three-button bar (48 dp
/// at the bottom) and a 24 dp status bar.
Widget _app() {
  return MultiBlocProvider(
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
      home: const LayoutView(),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

/// Opens Al-Baqara in page view and waits for the mushaf to load.
Future<void> _openBaqara(
  WidgetTester tester, {
  required double bottomInset,
  Size size = const Size(360, 780),
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = FakeViewPadding(top: 24 * 3, bottom: bottomInset * 3);
  tester.view.viewPadding = FakeViewPadding(
    top: 24 * 3,
    bottom: bottomInset * 3,
  );
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app());
  await _settle(tester);
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Quran'),
    ),
  );
  await _settle(tester);
  await tester.tap(find.text('Al-Baqarah').first);
  for (var i = 0; i < 10 && find.byType(MadaniMushaf).evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await _settle(tester);
  }
  expect(find.byType(MadaniMushaf), findsOneWidget);
  // The tab bar folds away and the bars are measured.
  await _settle(tester);
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({PrefsKeys.readerGuideShown: true});
    await LocalStorageServices.init();
    RecentSuras.reload();
  });

  for (final (name, inset, size) in [
    ('three-button', 48.0, const Size(360, 780)),
    ('gesture', 16.0, const Size(360, 780)),
    ('three-button on a small phone', 48.0, const Size(320, 568)),
    ('gesture on a large phone', 24.0, const Size(412, 915)),
  ]) {
    testWidgets(
      'with $name navigation the bars sit clear of the system bars and the page',
      (tester) async {
        await _openBaqara(tester, bottomInset: inset, size: size);
        // The tab bar steps aside while a page is open.
        expect(find.byType(NavigationBar), findsNothing);

        final player = tester.getRect(find.byType(QuranPlayerBar));
        expect(player.bottom, lessThanOrEqualTo(size.height - inset));
        // The play button is whole on screen.
        final play = tester.getRect(find.byKey(QuranPlayerBar.playKey));
        expect(play.bottom, lessThanOrEqualTo(size.height - inset));

        // No line of the page is under a bar.
        final page = tester.getRect(find.byType(MushafSheet).first);
        final tafsir = tester.getRect(find.byKey(QuranDetailsView.tafsirKey));
        expect(page.top, greaterThanOrEqualTo(tafsir.bottom));
        expect(page.bottom, lessThanOrEqualTo(player.top));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('the Tafsir button opens the tafsir of the page', (tester) async {
    await _openBaqara(tester, bottomInset: 48);
    await tester.tap(find.byKey(QuranDetailsView.tafsirKey));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await _settle(tester);
    expect(find.byType(VerseSheet), findsOneWidget);
  });

  testWidgets(
    'the guide shows once on the first page and again from the menu',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await LocalStorageServices.init();
      await _openBaqara(tester, bottomInset: 48);
      expect(find.byKey(QuranDetailsView.guideKey), findsOneWidget);
      expect(
        find.text(
          'Touch and hold any verse to read its tafsir, translation and more.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Got it'));
      await _settle(tester);
      expect(find.byKey(QuranDetailsView.guideKey), findsNothing);

      // From the reading sheet.
      await tester.tap(find.byKey(QuranDetailsView.readingKey));
      await _settle(tester);
      await tester.tap(find.byKey(ReadingSheet.guideKey));
      await _settle(tester);
      expect(find.byKey(QuranDetailsView.guideKey), findsOneWidget);
    },
  );
}
