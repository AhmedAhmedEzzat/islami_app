import 'dart:async';
import 'dart:ui';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import '../../models/radio_channel.dart';
import '../constants/constants.dart';
import '../state/now_playing.dart';
import '../state/quran_player_cubit.dart';
import '../state/radio_cubit.dart';

/// Keeps the radio and Quran recitation playing with the screen off or the
/// app in the background.
///
/// Without it, Android treats Sakina as a closed app once it leaves the
/// screen, and many phones (Xiaomi, Samsung, Oppo and others) stop it within
/// minutes, so the radio goes silent "after some time". While something
/// plays, this runs a media playback service with a notification that shows
/// the station or sura and has play, pause and stop buttons, which Android
/// keeps running. It reflects the two players rather than owning them: the
/// cubits stay the one source of truth.
class BackgroundAudio extends BaseAudioHandler {
  BackgroundAudio._();

  static BackgroundAudio? _instance;

  /// Starts the service connection. Off Android and iOS, or if the platform
  /// refuses, playback simply stays in the foreground as before.
  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      _instance = await AudioService.init(
        builder: BackgroundAudio._,
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.ahmedezzat.sakina.playback',
          androidNotificationChannelName: 'Radio and recitation',
          androidNotificationChannelDescription:
              'Shows what is playing, with play, pause and stop.',
          // Swipeable once paused, so a paused radio can be dismissed.
          androidNotificationOngoing: true,
          androidStopForegroundOnPause: true,
        ),
      );
    } catch (e) {
      debugPrint('Background audio not available: $e');
    }
  }

  QuranPlayerCubit? _quran;
  RadioCubit? _radio;
  final List<StreamSubscription<Object?>> _subs = [];

  /// Follows both players. [arabic] says which language to name the sura in
  /// on the notification; it is read on every change, so a language switch
  /// shows on the next one.
  static void connect({
    required QuranPlayerCubit quran,
    required RadioCubit radio,
    required bool Function() arabic,
  }) {
    final handler = _instance;
    if (handler == null) return;
    handler._quran = quran;
    handler._radio = radio;
    for (final sub in handler._subs) {
      unawaited(sub.cancel());
    }
    handler._subs.clear();

    void update() {
      final playing = deriveNowPlaying(
        quran: quran.state,
        radio: radio.state,
        suraTitle: (id) => suraName(id, arabic: arabic()),
        stationTitle: (index) => RadioChannel.channels[index].name,
      );
      final next = describe(playing);
      handler.playbackState.add(next.state);
      if (next.item?.id != handler.mediaItem.valueOrNull?.id ||
          next.item?.title != handler.mediaItem.valueOrNull?.title) {
        handler.mediaItem.add(next.item);
      }
    }

    handler._subs
      ..add(quran.stream.listen((_) => update()))
      ..add(radio.stream.listen((_) => update()));
    update();
  }

  /// The sura's name for the notification, or a plain "Quran" when the id is
  /// unknown.
  @visibleForTesting
  static String suraName(String id, {required bool arabic}) {
    final index = int.tryParse(id);
    if (index == null || index < 1 || index > Constants.suraDataLists.length) {
      return arabic ? 'القرآن الكريم' : 'Quran';
    }
    final sura = Constants.suraDataLists[index - 1];
    return arabic ? sura.suraNameAR : sura.suraNameEN;
  }

  /// What the system is told for [playing]: the notification's buttons and
  /// whether the service should keep running. Nothing loaded is "idle",
  /// which lets Android drop the notification.
  @visibleForTesting
  static ({PlaybackState state, MediaItem? item}) describe(
    NowPlaying? playing,
  ) {
    if (playing == null) {
      return (state: PlaybackState(), item: null);
    }
    final processing = playing.isBuffering
        ? AudioProcessingState.buffering
        : AudioProcessingState.ready;
    final state = PlaybackState(
      controls: [
        if (playing.isPlaying) MediaControl.pause else MediaControl.play,
        MediaControl.stop,
      ],
      androidCompactActionIndices: const [0, 1],
      systemActions: const {
        MediaAction.play,
        MediaAction.pause,
        MediaAction.stop,
      },
      processingState: processing,
      // Buffering is still "playing" as far as the user is concerned, so the
      // service keeps running while a dropped stream reconnects.
      playing: playing.isPlaying || playing.isBuffering,
    );
    final item = switch (playing.source) {
      NowPlayingSource.radio => MediaItem(
        id: 'radio:${playing.title}',
        title: playing.title,
        album: 'Sakina',
        artist: 'Quran radio',
      ),
      NowPlayingSource.recitation => MediaItem(
        id: 'sura:${playing.suraId}',
        title: playing.title,
        album: 'Sakina',
      ),
    };
    return (state: state, item: item);
  }

  bool get _radioActive =>
      _quran?.state.suraId == null && _radio?.state.currentIndex != null;

  @override
  Future<void> play() async {
    if (_radioActive) {
      final radio = _radio!;
      if (!radio.state.isPlaying) await radio.toggle(radio.state.currentIndex!);
      return;
    }
    final quran = _quran;
    if (quran != null && quran.state.suraId != null && !quran.state.isPlaying) {
      await quran.togglePlayPause();
    }
  }

  @override
  Future<void> pause() async {
    if (_radioActive) {
      final radio = _radio!;
      if (radio.state.isPlaying) await radio.toggle(radio.state.currentIndex!);
      return;
    }
    final quran = _quran;
    if (quran != null && quran.state.isPlaying) await quran.pause();
  }

  @override
  Future<void> stop() async {
    if (_radioActive) {
      await _radio!.stop();
    } else {
      await _quran?.stop();
    }
    await super.stop();
  }

  /// Whether the phone is set to Arabic, for when the app follows it.
  static bool get phoneIsArabic =>
      PlatformDispatcher.instance.locale.languageCode == 'ar';
}
