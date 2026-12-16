import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../constants/muezzins.dart';
import 'adhan_sounds.dart';

/// Downloads an adhan voice from [Muezzins.downloads] when it is picked, and
/// saves it where the system can play it as the prayer alert.
abstract final class VoiceDownloads {
  static http.Client _client = http.Client();
  static Future<Directory> Function() _cache = getTemporaryDirectory;
  static Future<CustomSound?> Function(String path, String name, String mime)
  _import = (path, name, mime) =>
      AdhanSounds.importFile(path, name: name, mime: mime);
  static Future<void> Function(String uri) _release = AdhanSounds.release;

  /// How far each voice being downloaded has got, from 0 to 1, by id.
  static final ValueNotifier<Map<String, double>> progress = ValueNotifier(
    const {},
  );

  @visibleForTesting
  static void configure({
    http.Client? client,
    Future<Directory> Function()? cache,
    Future<CustomSound?> Function(String path, String name, String mime)?
    importer,
    Future<void> Function(String uri)? release,
  }) {
    if (client != null) _client = client;
    if (cache != null) _cache = cache;
    if (importer != null) _import = importer;
    if (release != null) _release = release;
  }

  static bool isDownloading(String id) => progress.value.containsKey(id);

  /// Downloads [voice] (and its Fajr recording, if it has one) and returns
  /// where it was saved. Throws if anything fails, leaving nothing behind.
  static Future<SavedVoice> download(DownloadableVoice voice) async {
    if (isDownloading(voice.id)) {
      throw StateError('Already downloading ${voice.id}');
    }
    _set(voice.id, 0);
    String? main;
    try {
      main = await _fetch(voice, voice.url, voice.fileName, voice.bytes, 0);
      String? fajr;
      if (voice.fajrUrl != null) {
        fajr = await _fetch(
          voice,
          voice.fajrUrl!,
          voice.fajrFileName!,
          voice.fajrBytes ?? 0,
          voice.bytes,
        );
      }
      return SavedVoice(main, fajr);
    } catch (e) {
      if (main != null) await _release(main);
      rethrow;
    } finally {
      _clear(voice.id);
    }
  }

  /// Fetches one file into the cache, then hands it to the system's
  /// Notifications folder. [before] is how many bytes of the voice came
  /// before this file, for the progress bar.
  static Future<String> _fetch(
    DownloadableVoice voice,
    String url,
    String name,
    int expected,
    int before,
  ) async {
    final dir = await _cache();
    final file = File('${dir.path}/$name.part');
    final response = await _client.send(http.Request('GET', Uri.parse(url)));
    final type = response.headers['content-type'] ?? '';
    if (response.statusCode != 200 || type.startsWith('text/')) {
      // Let the connection go rather than leave the body unread.
      await response.stream.drain<void>().catchError((_) {});
      throw HttpException(
        response.statusCode != 200
            ? 'HTTP ${response.statusCode}'
            : 'Not a recording ($type)',
        uri: Uri.parse(url),
      );
    }
    final sink = file.openWrite();
    var got = 0;
    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        got += chunk.length;
        _set(
          voice.id,
          ((before + got) / voice.totalBytes).clamp(0, 1).toDouble(),
        );
      }
      await sink.close();
      // A page or a cut-off download instead of the recording would play as
      // silence or the plain notification sound, so it is not kept.
      if (expected > 0 && got < expected * 0.9) {
        throw HttpException('Got $got of $expected bytes', uri: Uri.parse(url));
      }
      final saved = await _import(file.path, name, voice.mime);
      if (saved == null) throw const FileSystemException('Not saved');
      return saved.uri;
    } catch (_) {
      await sink.close().catchError((Object _) {});
      if (file.existsSync()) file.deleteSync();
      rethrow;
    }
  }

  static void _set(String id, double value) =>
      progress.value = {...progress.value, id: value};

  static void _clear(String id) => progress.value = {
    for (final e in progress.value.entries)
      if (e.key != id) e.key: e.value,
  };
}
