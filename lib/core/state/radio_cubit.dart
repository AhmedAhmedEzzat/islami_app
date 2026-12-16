import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:just_audio/just_audio.dart';

import '../../models/radio_channel.dart';
import 'radio_state.dart';

/// Live Quran radio playback.
///
/// Before this existed the play button only swapped an icon; nothing was ever
/// played. One player is reused for every station, so starting a new station
/// implicitly stops the previous one.
class RadioCubit extends Cubit<RadioState> {
  RadioCubit({AudioPlayer? player})
    : _player = player ?? AudioPlayer(),
      super(const RadioState()) {
    _sub = _player.playerStateStream.listen((playerState) {
      if (isClosed) return;
      final processing = playerState.processingState;
      // A live stream never ends. When the station closes the connection
      // the player reports "completed" with no error, and the radio went
      // silent while still showing pause. Treat it as a drop.
      if (processing == ProcessingState.completed &&
          playerState.playing &&
          state.currentIndex != null) {
        unawaited(_onDropped('stream ended'));
        return;
      }
      _watchHealth(playerState.playing && processing == ProcessingState.ready);
      emit(
        state.copyWith(
          isPlaying: playerState.playing,
          isBuffering:
              processing == ProcessingState.loading ||
              processing == ProcessingState.buffering,
        ),
      );
    });
    _errors = _player.errorStream.listen((e) => unawaited(_onDropped(e)));
  }

  final AudioPlayer _player;
  StreamSubscription<PlayerState>? _sub;
  StreamSubscription<PlayerException>? _errors;

  /// Bumped by every start and stop, so a reconnect still in flight can tell
  /// the listener has moved on.
  int _generation = 0;

  /// Reconnects tried since the station last played cleanly for
  /// [healthyAfter].
  int _attempts = 0;

  bool _reconnecting = false;

  /// A station that has played cleanly this long earns a fresh set of
  /// reconnects, so a drop an hour in is handled like the first one.
  Timer? _health;

  /// Set when a paused station's connection was lost, so pressing play loads
  /// it again instead of resuming a dead stream.
  bool _needsReload = false;

  /// How many times a dropped stream is reconnected before giving up.
  static const int maxReconnects = 5;

  void _watchHealth(bool playingCleanly) {
    if (!playingCleanly) {
      _health?.cancel();
      _health = null;
      return;
    }
    _health ??= Timer(healthyAfter, () {
      _health = null;
      _attempts = 0;
    });
  }

  /// A live stream that fails mid-way (the connection dropped, the phone
  /// moved between Wi-Fi and mobile data, the station hiccupped) leaves the
  /// player silent. Reconnect, waiting a little longer each time; only after
  /// [maxReconnects] tries in a row say so and clear the station, rather
  /// than show a pause button over silence.
  Future<void> _onDropped(Object reason) async {
    final index = state.currentIndex;
    if (isClosed || index == null || _reconnecting) return;
    debugPrint('Radio stream dropped at index $index: $reason');
    // Paused: nothing to hear, so reload when the user presses play.
    if (!_player.playing) {
      _needsReload = true;
      return;
    }
    _reconnecting = true;
    _watchHealth(false);
    final generation = _generation;
    try {
      while (_attempts < maxReconnects) {
        _attempts++;
        emit(state.copyWith(isBuffering: true));
        await Future<void>.delayed(reconnectDelay * _attempts);
        if (isClosed || generation != _generation) return;
        try {
          await _player.setUrl(RadioChannel.channels[index].streamUrl);
          if (isClosed || generation != _generation) return;
          unawaited(_player.play());
          return;
        } catch (e) {
          debugPrint('Radio reconnect $_attempts failed for index $index: $e');
          if (isClosed || generation != _generation) return;
        }
      }
      _generation++;
      await _player.stop();
      if (isClosed) return;
      emit(const RadioState(errorKey: 'stream_unreachable'));
    } finally {
      _reconnecting = false;
    }
  }

  /// How long to wait before the first reconnect; each later one waits that
  /// much longer again.
  @visibleForTesting
  static Duration reconnectDelay = const Duration(seconds: 2);

  /// How long a station must play cleanly to earn fresh reconnects.
  @visibleForTesting
  static Duration healthyAfter = const Duration(minutes: 1);

  /// Called before a station starts, so Quran recitation can be stopped first.
  /// Set from `main()` once both cubits exist — injecting the cubits into each
  /// other would be a construction cycle.
  Future<void> Function()? onBeforePlay;

  /// Starts [index], or pauses it when it is already the active station.
  Future<void> toggle(int index) async {
    emit(state.copyWith(clearError: true));

    if (state.currentIndex == index) {
      if (_player.playing) {
        await _player.pause();
        return;
      }
      if (_needsReload || _player.processingState == ProcessingState.idle) {
        _needsReload = false;
        _generation++;
        _attempts = 0;
        emit(state.copyWith(isBuffering: true));
        try {
          await _player.setUrl(RadioChannel.channels[index].streamUrl);
        } catch (e) {
          debugPrint('Radio stream failed for index $index: $e');
          if (isClosed) return;
          emit(
            state.copyWith(
              clearIndex: true,
              isBuffering: false,
              errorKey: 'stream_unreachable',
            ),
          );
          return;
        }
        if (isClosed) return;
      }
      // Not awaited: for a live stream `play()` only completes when
      // playback ends.
      unawaited(_player.play());
      return;
    }

    await onBeforePlay?.call();
    if (isClosed) return;

    _generation++;
    _attempts = 0;
    _needsReload = false;
    _watchHealth(false);
    emit(state.copyWith(currentIndex: index, isBuffering: true));

    try {
      await _player.setUrl(RadioChannel.channels[index].streamUrl);
      await _player.setVolume(1);
      if (isClosed) return;
      emit(state.copyWith(isMuted: false));
      // Not awaited: for a live stream `play()` only completes when playback
      // ends, so awaiting would hang this call forever.
      unawaited(_player.play());
    } catch (e) {
      debugPrint('Radio stream failed for index $index: $e');
      if (isClosed) return;
      emit(
        state.copyWith(
          clearIndex: true,
          isBuffering: false,
          errorKey: 'stream_unreachable',
        ),
      );
    }
  }

  Future<void> toggleMute() async {
    if (state.currentIndex == null) return;
    final muted = !state.isMuted;
    await _player.setVolume(muted ? 0 : 1);
    if (isClosed) return;
    emit(state.copyWith(isMuted: muted));
  }

  /// Called when Quran recitation starts, so the two never talk over each other.
  Future<void> stop() async {
    _generation++;
    _needsReload = false;
    _watchHealth(false);
    await _player.stop();
    // Again, for a drop reported while the player was stopping.
    _generation++;
    if (isClosed) return;
    emit(const RadioState());
  }

  void clearError() => emit(state.copyWith(clearError: true));

  @override
  Future<void> close() async {
    _health?.cancel();
    await _sub?.cancel();
    await _errors?.cancel();
    await _player.dispose();
    return super.close();
  }
}
