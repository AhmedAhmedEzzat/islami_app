import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sakina/core/services/tafsir_service.dart';

import 'support/saadi_fixture.dart';

final _saadi = saadiBookBytes();

/// An api.alquran.cloud surah response with one verse naming the request,
/// or the whole of Al-Sa'di when that is what was asked for.
http.Response _ok(http.Request request) => request.url.toString() == TafsirService.saadiUrl
    ? http.Response.bytes(_saadi, 200)
    : http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'code': 200,
            'data': {
              'ayahs': [
                {'text': request.url.path},
              ],
            },
          }),
        ),
        200,
      );

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('tafsir'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('downloadAll saves every sura of every tafsir, Al-Sa\'di in one go', () async {
    var requests = 0;
    TafsirService.configure(
      dir: dir,
      client: MockClient((r) async {
        requests++;
        return _ok(r);
      }),
    );
    expect(await TafsirService.savedSuras(), 0);

    final progress = <double>[];
    void listen() {
      if (TafsirService.downloadProgress.value case final p?) progress.add(p);
    }

    TafsirService.downloadProgress.addListener(listen);
    expect(await TafsirService.downloadAll(), isTrue);
    TafsirService.downloadProgress.removeListener(listen);

    // One request per sura for the two from api.alquran.cloud, one for the
    // whole of Al-Sa'di.
    expect(requests, TafsirService.suraCount * 2 + 1);
    expect(await TafsirService.savedSuras(), TafsirService.suraCount);
    expect(await TafsirService.forSura(Tafsir.saadi, 2), hasLength(286));
    expect(progress.last, 1);
    expect(TafsirService.downloadProgress.value, isNull);
    expect(await TafsirService.forSura(Tafsir.jalalayn, 2), ['/v1/surah/2/ar.jalalayn']);

    // Nothing left to fetch the second time.
    expect(await TafsirService.downloadAll(), isTrue);
    expect(requests, TafsirService.suraCount * 2 + 1);
  });

  test('downloadAll gives up quickly when offline and keeps what it saved', () async {
    var requests = 0;
    TafsirService.configure(
      dir: dir,
      client: MockClient((r) async {
        requests++;
        if (requests > 10) throw const SocketException('offline');
        return _ok(r);
      }),
    );
    expect(await TafsirService.downloadAll(), isFalse);
    // Three failures stop it, plus at most the ones already under way.
    expect(requests, lessThan(20));
    expect(dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')), hasLength(10));
    expect(dir.listSync().where((f) => f.path.endsWith('.part')), isEmpty);
  });

  test('the same sura asked for twice at once is fetched once, for both', () async {
    var requests = 0;
    TafsirService.configure(
      dir: dir,
      client: MockClient((r) async {
        requests++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return _ok(r);
      }),
    );
    final results = await Future.wait([for (var i = 0; i < 6; i++) TafsirService.forSura(Tafsir.muyassar, 2)]);
    expect(results, everyElement(['/v1/surah/2/ar.muyassar']));
    expect(requests, 1);
    expect(dir.listSync().where((f) => f.path.endsWith('.part')), isEmpty);
  });

  test('cancel stops the run and deleteAll clears the cache', () async {
    TafsirService.configure(
      dir: dir,
      client: MockClient((r) async {
        TafsirService.cancel();
        return _ok(r);
      }),
    );
    expect(await TafsirService.downloadAll(), isNull);
    expect(await TafsirService.savedSuras(), lessThan(TafsirService.suraCount));
    expect(dir.listSync(), isNotEmpty);

    await TafsirService.deleteAll();
    expect(dir.listSync(), isEmpty);
    expect(await TafsirService.savedSuras(), 0);
  });

  test('a failed fetch is not remembered, so trying again can succeed', () async {
    var online = false;
    TafsirService.configure(
      dir: dir,
      client: MockClient((r) async {
        if (!online) throw const SocketException('offline');
        return _ok(r);
      }),
    );
    expect(await TafsirService.forSura(Tafsir.muyassar, 1), isNull);
    online = true;
    expect(await TafsirService.forSura(Tafsir.muyassar, 1), ['/v1/surah/1/ar.muyassar']);
  });

  test('Al-Sa\'di is fetched once for all suras, read after that from disk', () async {
    var requests = 0;
    TafsirService.configure(
      dir: dir,
      client: MockClient((r) async {
        requests++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return _ok(r);
      }),
    );
    final results = await Future.wait([
      TafsirService.forSura(Tafsir.saadi, 2),
      TafsirService.forSura(Tafsir.saadi, 114),
    ]);
    expect(requests, 1);
    expect(results[0], hasLength(286));
    expect(results[1], hasLength(6));
    expect(dir.listSync().whereType<File>().where((f) => f.path.contains('saadi-')), hasLength(114));

    // A fresh start reads the saved suras without going online.
    TafsirService.configure(dir: dir);
    expect(await TafsirService.forSura(Tafsir.saadi, 3), hasLength(200));
    expect(requests, 1);
  });

  test('a file that isn\'t the book leaves Al-Sa\'di unavailable', () async {
    TafsirService.configure(dir: dir, client: MockClient((r) async => http.Response('{"code":200}', 200)));
    expect(await TafsirService.forSura(Tafsir.saadi, 1), isNull);
    expect(dir.listSync().where((f) => f.path.contains('saadi-')), isEmpty);
  });
}
