import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../constants/muezzins.dart';

/// Plays a few seconds of an adhan in the app, so a voice can be heard
/// before it is chosen, without waiting for a test notification.
///
/// One player for the whole app, made on first use and kept quiet unless a
/// play button was tapped. [playing] holds the key of what is playing, so
/// every play button can show stop on its own row only.
abstract final class AdhanPreview {
  static AudioPlayer? _player;

  /// The key passed to [toggle] for what is playing now, or null.
  static final ValueNotifier<String?> playing = ValueNotifier(null);

  /// Where a bundled muezzin's recording is, for the player.
  static Uri bundledUri(Muezzin m) =>
      Uri.parse('android.resource://com.ahmedezzat.sakina/raw/${m.sound}');

  /// Plays [uri] under [key], or stops it if [key] is already playing.
  /// Returns false when the recording could not be played.
  static Future<bool> toggle(String key, Uri uri) async {
    if (playing.value == key) {
      await stop();
      return true;
    }
    try {
      final player = _player ??= AudioPlayer();
      await player.stop();
      playing.value = key;
      await player.setAudioSource(AudioSource.uri(uri));
      player.playerStateStream
          .firstWhere((s) => s.processingState == ProcessingState.completed)
          .then((_) {
            if (playing.value == key) playing.value = null;
          })
          .ignore();
      // Not awaited: play() completes only when playback ends.
      player.play().ignore();
      return true;
    } catch (e) {
      debugPrint('Adhan preview failed: $e');
      playing.value = null;
      return false;
    }
  }

  static Future<void> stop() async {
    playing.value = null;
    try {
      await _player?.stop();
    } catch (e) {
      debugPrint('Adhan preview not stopped: $e');
    }
  }
}
