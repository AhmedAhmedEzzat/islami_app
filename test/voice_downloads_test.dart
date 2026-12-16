import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sakina/core/constants/muezzins.dart';
import 'package:sakina/core/constants/prefs_keys.dart';
import 'package:sakina/core/services/notification_refresh.dart';
import 'package:sakina/core/services/shared_prefs_helper.dart';
import 'package:sakina/core/services/voice_downloads.dart';
import 'package:sakina/core/state/settings_cubit.dart';
import 'package:sakina/l10n/gen/app_localizations.dart';
import 'package:sakina/modules/settings/muezzin_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('sakina/sounds');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final released = <String>[];
  final imported = <String>[];
  late Directory cache;
  var shortBody = false;

  final doha = Muezzins.downloadById('dl_doha')!;
  final asim = Muezzins.downloadById('dl_asim_javed')!;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageServices.init();
    released.clear();
    imported.clear();
    shortBody = false;
    cache = Directory.systemTemp.createTempSync('voices');
    messenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'canPickFile' => true,
        'exists' => true,
        'release' => released.add((call.arguments as Map)['uri'] as String),
        _ => null,
      };
    });
    VoiceDownloads.configure(
      client: MockClient((request) async {
        final voice = Muezzins.downloads.firstWhere(
          (v) =>
              v.url == request.url.toString() ||
              v.fajrUrl == request.url.toString(),
        );
        final size = request.url.toString() == voice.url
            ? voice.bytes
            : voice.fajrBytes!;
        return http.Response.bytes(
          List.filled(shortBody ? 100 : size, 1),
          200,
          headers: {'content-type': voice.mime},
        );
      }),
      cache: () async => cache,
      importer: (path, name, mime) async {
        // As the phone does: the cache file is moved into Notifications.
        expect(File(path).lengthSync(), greaterThan(0));
        File(path).deleteSync();
        imported.add(name);
        return CustomSound('content://media/external/audio/media/$name', name);
      },
      release: (uri) async => released.add(uri),
    );
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    cache.deleteSync(recursive: true);
  });

  test('every voice names its author, licence and source page', () {
    expect(Muezzins.downloads, isNotEmpty);
    for (final v in Muezzins.downloads) {
      expect(v.author, isNotEmpty);
      expect(
        v.licence,
        anyOf(
          startsWith('CC0'),
          startsWith('CC BY'),
          startsWith('Public Domain'),
        ),
      );
      expect(Uri.parse(v.source).isScheme('https'), isTrue);
      expect(Uri.parse(v.url).isScheme('https'), isTrue);
      expect(v.id, startsWith('dl_'));
      // Not one of the bundled ids, so a choice can't be mistaken for one.
      expect(Muezzins.all.map((m) => m.id), isNot(contains(v.id)));
    }
  });

  test('a download saves both recordings and leaves no cache files', () async {
    final saved = await VoiceDownloads.download(doha);
    expect(saved.uri, endsWith(doha.fileName));
    expect(saved.fajrUri, endsWith(doha.fajrFileName!));
    expect(imported, [doha.fileName, doha.fajrFileName]);
    expect(cache.listSync(), isEmpty);
    expect(VoiceDownloads.progress.value, isEmpty);
  });

  test('a cut-off download is not kept', () async {
    shortBody = true;
    await expectLater(
      VoiceDownloads.download(asim),
      throwsA(isA<HttpException>()),
    );
    expect(imported, isEmpty);
    expect(cache.listSync(), isEmpty);
    expect(VoiceDownloads.progress.value, isEmpty);
  });

  test(
    'a downloaded voice is chosen, plays from the phone and survives a restart',
    () async {
      final cubit = SettingsCubit()..load();
      final saved = await VoiceDownloads.download(doha);
      await cubit.setDownloadedVoice(doha.id, saved);

      final m = cubit.state.muezzin;
      expect(m.id, doha.id);
      expect(m.downloaded, isTrue);
      expect(m.uri, saved.uri);
      expect(m.fajrUri, saved.fajrUri);
      expect(m.channel, startsWith(Muezzin.customChannelPrefix));
      expect(m.fajrChannel, isNot(m.channel));

      final again = SettingsCubit()..load();
      expect(again.state.muezzin.uri, saved.uri);
      expect(again.state.muezzin.nameAr, doha.nameAr);
    },
  );

  test(
    'removing it deletes its files and goes back to the default adhan',
    () async {
      final cubit = SettingsCubit()..load();
      final saved = await VoiceDownloads.download(doha);
      await cubit.setDownloadedVoice(doha.id, saved);
      await cubit.setDownloadedVoice(doha.id, null);
      expect(cubit.state.muezzin, Muezzins.standard);
      expect(released, containsAll([saved.uri, saved.fajrUri]));
      expect(
        LocalStorageServices.getString(PrefsKeys.muezzin),
        Muezzins.standard.id,
      );
    },
  );

  test(
    'a missing Fajr file falls back to the voice itself, not a crash',
    () async {
      final cubit = SettingsCubit()..load();
      await cubit.setDownloadedVoice(
        doha.id,
        const SavedVoice('content://a', 'content://gone'),
      );
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'exists') {
          return (call.arguments as Map)['uri'] != 'content://gone';
        }
        return null;
      });
      final m = await NotificationRefresh.playableMuezzin(cubit.state);
      expect(m.uri, 'content://a');
      expect(m.fajrUri, isNull);
      expect(m.downloaded, isTrue);
    },
  );

  testWidgets(
    'the voice screen lists the downloads with their credit and downloads one',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      final cubit = SettingsCubit()..load();
      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: MuezzinView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('More voices to download'), findsOneWidget);
      expect(find.textContaining('Asim Javed · CC0 1.0'), findsOneWidget);
      expect(find.textContaining('Public Domain Mark 1.0'), findsOneWidget);
      expect(
        find.byKey(const Key('adhan-preview-voice-dl_doha')),
        findsOneWidget,
      );

      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('voice-download-dl_doha')));
        for (var i = 0; i < 50 && cubit.state.muezzinId != 'dl_doha'; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();
      expect(cubit.state.muezzinId, 'dl_doha');
      expect(find.byKey(const Key('voice-remove-dl_doha')), findsOneWidget);

      await tester.tap(find.byKey(const Key('voice-remove-dl_doha')));
      await tester.pumpAndSettle();
      expect(cubit.state.muezzin, Muezzins.standard);
      expect(find.byKey(const Key('voice-download-dl_doha')), findsOneWidget);
    },
  );
}
