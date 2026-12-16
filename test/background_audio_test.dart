import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/core/services/background_audio.dart';
import 'package:sakina/core/state/now_playing.dart';

void main() {
  group('what the playback notification shows', () {
    test('nothing loaded lets the service stop', () {
      final d = BackgroundAudio.describe(null);
      expect(d.state.playing, isFalse);
      expect(d.state.processingState, AudioProcessingState.idle);
      expect(d.item, isNull);
    });

    test(
      'a playing station keeps the service running, with pause and stop',
      () {
        final d = BackgroundAudio.describe(
          const NowPlaying(
            source: NowPlayingSource.radio,
            title: 'Mishary Alafasy',
            isPlaying: true,
            isBuffering: false,
          ),
        );
        expect(d.state.playing, isTrue);
        expect(d.state.processingState, AudioProcessingState.ready);
        expect(d.state.controls, [MediaControl.pause, MediaControl.stop]);
        expect(d.item?.title, 'Mishary Alafasy');
      },
    );

    test('a station reconnecting still counts as playing', () {
      final d = BackgroundAudio.describe(
        const NowPlaying(
          source: NowPlayingSource.radio,
          title: 'Mishary Alafasy',
          isPlaying: false,
          isBuffering: true,
        ),
      );
      expect(d.state.playing, isTrue);
      expect(d.state.processingState, AudioProcessingState.buffering);
    });

    test('a paused recitation offers play', () {
      final d = BackgroundAudio.describe(
        const NowPlaying(
          source: NowPlayingSource.recitation,
          title: 'Al-Kahf',
          isPlaying: false,
          isBuffering: false,
          suraId: '18',
        ),
      );
      expect(d.state.playing, isFalse);
      expect(d.state.controls.first, MediaControl.play);
      expect(d.item?.id, 'sura:18');
    });
  });

  test('suras are named in the app language', () {
    expect(BackgroundAudio.suraName('18', arabic: false), 'Al-Kahf');
    expect(BackgroundAudio.suraName('18', arabic: true), 'الكهف');
    expect(BackgroundAudio.suraName('x', arabic: false), 'Quran');
  });
}
