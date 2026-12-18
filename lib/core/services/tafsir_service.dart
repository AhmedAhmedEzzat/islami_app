import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

enum Tafsir {
  muyassar('ar.muyassar'),
  jalalayn('ar.jalalayn'),

  /// Al-Sa'di's Taysir al-Karim al-Rahman. It comes from Quranpedia as one
  /// file for the whole book (see [TafsirService.saadiUrl]), not per sura.
  saadi('saadi');

  const Tafsir(this.edition);

  /// The api.alquran.cloud edition identifier, or the cache name of a tafsir
  /// that comes from elsewhere.
  final String edition;

  /// Tafsirs downloaded as one whole book rather than sura by sura.
  bool get wholeBook => this == saadi;

  /// The tafsirs this platform can show. Al-Sa'di is a compressed book saved
  /// on the device, so not on the web.
  static List<Tafsir> get available => TafsirService.supported ? values : const [muyassar, jalalayn];
}

/// Arabic tafsir, fetched per sura on first use and cached on disk.
///
/// Tafsir is several megabytes for the whole Quran, so it is not bundled. Each
/// sura is downloaded once, the first time any of its verses is opened, and is
/// then available offline. [downloadAll] saves every sura of both tafsirs in
/// one go, for reading without internet.
abstract final class TafsirService {
  static const int suraCount = 114;

  static final Map<String, List<String>> _memory = {};
  static Directory? _cacheDir;
  static http.Client _client = http.Client();

  /// Progress of [downloadAll] from 0 to 1 while it runs, null otherwise.
  static final ValueNotifier<double?> downloadProgress = ValueNotifier(null);
  static bool _cancelled = false;

  /// Bumps when a [downloadAll] run ends, so saved counts can be re-read.
  static final ValueNotifier<int> changes = ValueNotifier(0);

  /// Whether tafsir can be kept on the device. Not on the web, which has no
  /// files; there it is fetched each time.
  static bool get supported => !kIsWeb;

  /// Points the cache at [dir] and the downloads at [client].
  @visibleForTesting
  static void configure({required Directory dir, http.Client? client}) {
    _cacheDir = dir;
    _memory.clear();
    if (client != null) _client = client;
  }

  static Future<Directory> _dir() async {
    if (_cacheDir case final dir?) return dir;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/tafsir');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return _cacheDir = dir;
  }

  static Future<File?> _file(Tafsir tafsir, int sura) async =>
      supported ? File('${(await _dir()).path}/${tafsir.edition}-$sura.json') : null;

  /// Tafsir for every verse of [sura], or null if it is not cached and cannot
  /// be downloaded right now.
  static Future<List<String>?> forSura(Tafsir tafsir, int sura) async {
    final key = '${tafsir.edition}-$sura';
    final cached = _memory[key];
    if (cached != null) return cached;

    final file = await _file(tafsir, sura);
    if (file != null && file.existsSync()) {
      try {
        final list = List<String>.from(jsonDecode(await file.readAsString()) as List);
        return _memory[key] = list;
      } catch (_) {
        // Corrupt cache; fall through and re-download.
      }
    }

    final list = await _fetch(tafsir, sura, file);
    return list == null ? null : _memory[key] = list;
  }

  /// Downloads under way, so a verse sheet opened while [downloadAll] is
  /// fetching the same sura waits for it instead of racing it.
  static final Map<String, Future<List<String>?>> _inFlight = {};
  static int _writes = 0;

  /// Downloads [sura] and saves it to [file], if there is one.
  static Future<List<String>?> _fetch(Tafsir tafsir, int sura, File? file) {
    final key = '${tafsir.edition}-$sura';
    // A block body: returning the removed future would make it wait on itself.
    return _inFlight[key] ??= _download(tafsir, sura, file).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  static Future<List<String>?> _download(Tafsir tafsir, int sura, File? file) async {
    if (tafsir.wholeBook) {
      // Another sura's download may already have brought the whole book.
      if (_memory['${tafsir.edition}-$sura'] case final list?) return list;
      final book = await _saadiBook();
      return book?[sura];
    }
    final List<String> list;
    try {
      final response = await _client
          .get(Uri.parse('https://api.alquran.cloud/v1/surah/$sura/${tafsir.edition}'))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final parsed = parseResponse(utf8.decode(response.bodyBytes));
      if (parsed == null) return null;
      list = parsed;
    } catch (e) {
      debugPrint('Tafsir ${tafsir.edition}-$sura unavailable: $e');
      return null;
    }
    if (file != null) await _save(file, list);
    return list;
  }

  /// Writes [list] whole under a name of its own and then renames it, so a
  /// cut-off write never looks saved. Not saving still leaves the text to
  /// show.
  static Future<void> _save(File file, List<String> list) async {
    final part = File('${file.path}.${_writes++}.part');
    try {
      await part.writeAsString(jsonEncode(list));
      await part.rename(file.path);
    } catch (e) {
      debugPrint('Tafsir ${file.path} not saved: $e');
      if (part.existsSync()) await part.delete();
    }
  }

  /// Quranpedia's published file of Al-Sa'di's tafsir (book 3: Taysir
  /// al-Karim al-Rahman, ed. al-Luwayhiq, Mu'assasat al-Risalah 2000). Its
  /// licence allows use in apps; Quranpedia asks apps to use these files
  /// rather than fetch the whole book through its API.
  static const String saadiUrl = 'https://quranpedia.net/dumps/tafsir-book-3.json.gz';

  static Future<Map<int, List<String>>?>? _saadiInFlight;

  /// Downloads the whole of Al-Sa'di once, splits it into suras and saves
  /// each one, so every later read is a sura file like the other tafsirs.
  static Future<Map<int, List<String>>?> _saadiBook() =>
      _saadiInFlight ??= _downloadSaadi().whenComplete(() => _saadiInFlight = null);

  static Future<Map<int, List<String>>?> _downloadSaadi() async {
    final Map<int, List<String>> book;
    try {
      final response = await _client.get(Uri.parse(saadiUrl)).timeout(const Duration(seconds: 120));
      if (response.statusCode != 200) return null;
      final parsed = await compute(parseSaadi, response.bodyBytes);
      if (parsed == null) return null;
      book = parsed;
    } catch (e) {
      debugPrint('Al-Sa\'di unavailable: $e');
      return null;
    }
    for (final MapEntry(key: sura, value: list) in book.entries) {
      _memory['${Tafsir.saadi.edition}-$sura'] = list;
      if (await _file(Tafsir.saadi, sura) case final file?) await _save(file, list);
    }
    return book;
  }

  /// Verses in each sura, 1 to 114 (Hafs, 6,236 in all), to turn
  /// Quranpedia's running verse numbers into sura and verse.
  @visibleForTesting
  static const List<int> versesPerSura = [
    7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99, 128, 111, 110, 98, 135, //
    112, 78, 118, 64, 77, 227, 93, 88, 69, 60, 34, 30, 73, 54, 45, 83, 182, 88, 75, 85, //
    54, 53, 89, 59, 37, 35, 38, 29, 18, 45, 60, 49, 62, 55, 78, 96, 29, 22, 24, 13, //
    14, 11, 11, 18, 12, 12, 30, 52, 52, 44, 28, 28, 20, 56, 40, 31, 50, 40, 46, 42, //
    29, 19, 36, 25, 22, 17, 19, 26, 30, 20, 15, 21, 11, 8, 8, 19, 5, 8, 8, 11, //
    11, 8, 3, 9, 5, 4, 7, 3, 6, 3, 5, 4, 5, 6, //
  ];

  /// Al-Sa'di for every verse of every sura, from Quranpedia's book file
  /// ([bytes] gzipped or already unpacked), or null if it doesn't read as one.
  ///
  /// The file follows the API's per-verse schema, whose passages each carry
  /// `text` and `ayahs` (running verse numbers, 1 to 6,236). Al-Sa'di explains
  /// a few verses at a time, so every verse of a passage gets the whole
  /// passage; [isPassageEnd] tells where one ends. Passages are found wherever
  /// they sit in the file, so its outer layout doesn't matter.
  @visibleForTesting
  static Map<int, List<String>>? parseSaadi(List<int> bytes) {
    try {
      final raw = bytes.length > 1 && bytes[0] == 0x1f && bytes[1] == 0x8b ? gzip.decode(bytes) : bytes;
      final json = jsonDecode(utf8.decode(raw));

      final seen = <String>{};
      // Verses, text, page and the order found in, to sort into the book's
      // order: by page, then as listed.
      final passages = <(List<int>, String, int, int)>[];
      void walk(Object? node) {
        if (node is List) {
          for (final n in node) {
            walk(n);
          }
        } else if (node is Map) {
          final text = node['text'];
          final ayahs = node['ayahs'];
          if (text is String && ayahs != null) {
            final verses = _verseNumbers(ayahs);
            final clean = cleanSaadi(text);
            if (verses.isNotEmpty && clean.isNotEmpty && !_isSuraHeading(clean) && seen.add('$verses|$clean')) {
              final page = node['page'];
              passages.add((verses, clean, page is int ? page : int.tryParse('$page') ?? 0, passages.length));
            }
            return;
          }
          for (final v in node.values) {
            walk(v);
          }
        }
      }

      walk(json);
      passages.sort((a, b) => a.$3 != b.$3 ? a.$3.compareTo(b.$3) : a.$4.compareTo(b.$4));

      final byVerse = List<List<String>>.generate(6236, (_) => []);
      for (final (verses, text, _, _) in passages) {
        for (final v in verses) {
          if (v >= 1 && v <= 6236) byVerse[v - 1].add(text);
        }
      }
      // A file that leaves much of the Quran out isn't the book.
      if (byVerse.where((p) => p.isEmpty).length > 6236 ~/ 20) return null;

      final book = <int, List<String>>{};
      var start = 0;
      for (var sura = 1; sura <= versesPerSura.length; sura++) {
        final n = versesPerSura[sura - 1];
        book[sura] = [for (var i = 0; i < n; i++) byVerse[start + i].join('\n\n')];
        start += n;
      }
      return book;
    } catch (e) {
      debugPrint('Al-Sa\'di file not read: $e');
      return null;
    }
  }

  /// Running verse numbers from `"8,9,10"`, `[8, 9, 10]` or `8`.
  static List<int> _verseNumbers(Object ayahs) => switch (ayahs) {
    final int n => [n],
    final String s => [for (final part in s.split(',')) ?int.tryParse(part.trim())],
    final List<Object?> l => [for (final v in l) ?(v is int ? v : int.tryParse('$v'))],
    _ => const [],
  };

  /// The heading the book puts before a sura ("تفسير سورة البقرة وهي
  /// مدنية"), which the file files under the verses before it.
  static bool _isSuraHeading(String text) => text.startsWith('تفسير سورة') && text.length < 120;

  /// Plain text from a passage's markup: line breaks kept, tags dropped, and
  /// the editor's footnotes on manuscript readings left out with their
  /// markers, so what is shown is Al-Sa'di's own text.
  @visibleForTesting
  static String cleanSaadi(String html) {
    var s = html;
    final notes = RegExp(r'<div class="foot-notes">.*?</div>', dotAll: true);
    final hadNotes = notes.hasMatch(s);
    s = s.replaceAll(notes, '');
    if (hadNotes) s = s.replaceAll(RegExp(r' ?\([٠-٩0-9]{1,3}\)'), '');
    s = s
        .replaceAll(RegExp(r'<br\s*/?>\r?\n?', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</(p|div)>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('\r', '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&quot;', '"')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!)))
        .replaceAll('&amp;', '&')
        .replaceAll(RegExp(r'[ \t]+\n'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return s.trim();
  }

  /// Whether verse [index] (0-based) ends its passage in [list], so a view
  /// that shows tafsir under each verse shows a passage once, after its last
  /// verse.
  static bool isPassageEnd(List<String> list, int index) =>
      index >= list.length - 1 || list[index] != list[index + 1];

  /// How many suras have every tafsir saved on the device.
  static Future<int> savedSuras() async {
    if (!supported) return 0;
    var saved = 0;
    for (var sura = 1; sura <= suraCount; sura++) {
      var all = true;
      for (final tafsir in Tafsir.available) {
        if (!(await _file(tafsir, sura))!.existsSync()) {
          all = false;
          break;
        }
      }
      if (all) saved++;
    }
    return saved;
  }

  /// Saves every sura of every tafsir that is not saved yet, a few at a time.
  /// Al-Sa'di comes as one file, so its first sura saves all of it.
  /// True when all of it is now on the device, false if the connection
  /// failed, and null if it was stopped or a run was already going.
  static Future<bool?> downloadAll() async {
    if (!supported || downloadProgress.value != null) return null;
    _cancelled = false;
    downloadProgress.value = 0;

    final jobs = <(Tafsir, int, File)>[
      for (final tafsir in Tafsir.available)
        for (var sura = 1; sura <= suraCount; sura++)
          if ((await _file(tafsir, sura))! case final file when !file.existsSync()) (tafsir, sura, file),
    ];
    var done = 0;
    var failures = 0;
    final queue = jobs.iterator;
    Future<void> worker() async {
      // Gives up after a few failures rather than waiting out a timeout for
      // every sura when the phone is offline.
      while (!_cancelled && failures < 3 && queue.moveNext()) {
        final (tafsir, sura, file) = queue.current;
        if (await _fetch(tafsir, sura, file) == null) failures++;
        downloadProgress.value = ++done / jobs.length;
      }
    }

    try {
      await Future.wait([for (var i = 0; i < 4; i++) worker()]);
    } finally {
      downloadProgress.value = null;
      changes.value++;
    }
    return _cancelled ? null : failures == 0;
  }

  /// Stops a [downloadAll] run after the suras already under way.
  static void cancel() => _cancelled = true;

  /// Removes every saved tafsir.
  static Future<void> deleteAll() async {
    if (!supported) return;
    _memory.clear();
    final dir = await _dir();
    // Emptied rather than removed, so the next save has somewhere to go.
    if (dir.existsSync()) {
      await for (final file in dir.list()) {
        await file.delete(recursive: true);
      }
    }
    changes.value++;
  }

  /// Extracts the per-verse texts from an api.alquran.cloud surah response.
  @visibleForTesting
  static List<String>? parseResponse(String body) {
    try {
      final json = jsonDecode(body) as Map<String, dynamic>;
      if (json['code'] != 200) return null;
      final ayahs = (json['data'] as Map<String, dynamic>)['ayahs'] as List;
      return [for (final a in ayahs) (a['text'] as String).trim()];
    } catch (_) {
      return null;
    }
  }
}
