import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/core/services/tafsir_service.dart';

import 'support/saadi_fixture.dart';

void main() {
  test('verse counts match the app\'s own Quran data', () {
    final meta = jsonDecode(File('assets/quran/meta.json').readAsStringSync()) as Map;
    final counts = [for (final s in meta['suras'] as List) (s as Map)['ayahs'] as int];
    expect(TafsirService.versesPerSura, counts);
    expect(TafsirService.versesPerSura.fold<int>(0, (a, b) => a + b), 6236);
  });

  group('parseSaadi', () {
    final book = TafsirService.parseSaadi(saadiBookBytes())!;

    test('splits the running verse numbers into suras', () {
      expect(book.keys, List.generate(114, (i) => i + 1));
      for (var sura = 1; sura <= 114; sura++) {
        expect(book[sura], hasLength(TafsirService.versesPerSura[sura - 1]));
      }
      // Al-Baqara 255 is verse 262 of the Quran, explained with 261.
      expect(book[2]![254], startsWith('تفسير الآيتين 261 و262'));
      // The last verse of the Quran.
      expect(book[114]!.last, startsWith('تفسير الآيتين 6235 و6236'));
    });

    test('gives each verse of a passage the whole passage', () {
      final baqara = book[2]!;
      // Al-Baqara 1 is verse 8 of the Quran, explained with verse 7 here.
      expect(book[1]!.last, baqara.first);
      expect(baqara[1], baqara[2]);
      expect(TafsirService.isPassageEnd(baqara, 0), isTrue);
      expect(TafsirService.isPassageEnd(baqara, 1), isFalse);
      expect(TafsirService.isPassageEnd(baqara, 2), isTrue);
      expect(TafsirService.isPassageEnd(baqara, baqara.length - 1), isTrue);
    });

    test('drops sura headings, markup and the editor\'s footnotes', () {
      final fatiha = book[1]!;
      expect(fatiha.first, 'بسم الله شرح الفاتحة');
      expect(fatiha.every((t) => !t.contains('وهي مدنية')), isTrue);
      expect(book[2]![2], 'تفسير الآيتين 9 و10\n{نص} شرح');
      for (final list in book.values) {
        expect(list.every((t) => !t.contains('<') && !t.contains('\r')), isTrue);
      }
    });

    test('reads the file unpacked as well as gzipped', () {
      expect(TafsirService.parseSaadi(saadiBookBytes(gzipped: false)), book);
    });

    test('turns down what isn\'t the whole book', () {
      expect(TafsirService.parseSaadi(saadiBookBytes(verses: 3000)), isNull);
      expect(TafsirService.parseSaadi(utf8.encode('{"code":200}')), isNull);
      expect(TafsirService.parseSaadi(utf8.encode('not json')), isNull);
    });
  });

  test('cleanSaadi keeps numbers in brackets when there are no footnotes', () {
    expect(TafsirService.cleanSaadi('سبع آيات (٧)&nbsp;&amp; <b>تمت</b>'), 'سبع آيات (٧) & تمت');
  });
}
