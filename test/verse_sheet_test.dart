import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sakina/core/constants/constants.dart';
import 'package:sakina/core/constants/prefs_keys.dart';
import 'package:sakina/core/services/shared_prefs_helper.dart';
import 'package:sakina/core/services/tafsir_service.dart';
import 'package:sakina/core/state/bookmarks_cubit.dart';
import 'package:sakina/core/state/quran_player_cubit.dart';
import 'package:sakina/core/state/radio_cubit.dart';
import 'package:sakina/core/state/settings_cubit.dart';
import 'package:sakina/core/state/verse_notes_cubit.dart';
import 'package:sakina/core/theme/app_theme.dart';
import 'package:sakina/l10n/gen/app_localizations.dart';
import 'package:sakina/modules/layout/quran/widgets/verse_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A tafsir response whose verse N reads "`edition` N", so a test can tell
/// which tafsir and which verse the sheet shows.
http.Response _tafsir(http.Request request) {
  final edition = request.url.pathSegments.last;
  return http.Response.bytes(
    utf8.encode(
      jsonEncode({
        'code': 200,
        'data': {
          'ayahs': [
            for (var i = 1; i <= 286; i++) {'text': '$edition $i'},
          ],
        },
      }),
    ),
    200,
  );
}

void main() {
  late Directory dir;
  final baqara = Constants.suraDataLists[1];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageServices.init();
    dir = Directory.systemTemp.createTempSync('verse-sheet');
    TafsirService.configure(
      dir: dir,
      client: MockClient((r) async => _tafsir(r)),
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> pump(WidgetTester tester, {int ayah = 5}) async {
    tester.view.physicalSize = const Size(360 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiBlocProvider(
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
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: VerseSheet(sura: baqara, ayah: ayah, text: 'verse $ayah'),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  String tafsirShown(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(VerseSheet.tafsirTextKey)).data!;

  testWidgets('the tafsir is the first thing under the verse', (tester) async {
    await pump(tester);
    expect(tafsirShown(tester), 'ar.muyassar 5');
    final tafsirTop = tester
        .getTopLeft(find.byKey(VerseSheet.tafsirPickerKey))
        .dy;
    final translationTop = tester.getTopLeft(find.text('Translation').first).dy;
    expect(tafsirTop, lessThan(translationTop));
  });

  testWidgets('next and previous read on through the sura in the same sheet', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byKey(VerseSheet.nextKey));
    await settle(tester);
    expect(tafsirShown(tester), 'ar.muyassar 6');
    await tester.tap(find.byKey(VerseSheet.previousKey));
    await settle(tester);
    await tester.tap(find.byKey(VerseSheet.previousKey));
    await settle(tester);
    expect(tafsirShown(tester), 'ar.muyassar 4');
  });

  testWidgets('there is no previous verse before the first', (tester) async {
    await pump(tester, ayah: 1);
    final previous = tester.widget<OutlinedButton>(
      find.byKey(VerseSheet.previousKey),
    );
    expect(previous.onPressed, isNull);
  });

  testWidgets('the tafsir chosen is the one the next verse opens with', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Al-Jalalayn'));
    await settle(tester);
    expect(tafsirShown(tester), 'ar.jalalayn 5');
    expect(
      LocalStorageServices.getString(PrefsKeys.lastTafsir),
      Tafsir.jalalayn.name,
    );

    // A new sheet, as for the next verse held on the page.
    await tester.pumpWidget(const SizedBox());
    await pump(tester, ayah: 7);
    expect(tafsirShown(tester), 'ar.jalalayn 7');
  });
}

/// Lets the file and asset reads behind the sheet finish, then draws.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}
