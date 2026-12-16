import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/radio_picks.dart';
import '../../../core/state/radio_cubit.dart';
import '../../../core/state/radio_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_background.dart';
import '../../../models/radio_channel.dart';
import '../widgets/sleep_timer_sheet.dart';
import 'radio_card.dart';
import '../../../core/utils/l10n_ext.dart';

class RadioView extends StatefulWidget {
  /// Named so the now-playing bar can tell when the radio is already on screen.
  static const String routeName = '/radio';

  static const nowPlayingKey = ValueKey('radio-now-playing');

  const RadioView({super.key});

  @override
  State<RadioView> createState() => _RadioViewState();
}

class _RadioViewState extends State<RadioView> {
  late List<String> _favourites = RadioPicks.favourites();

  // Read once: moving a station to the top the moment it is played would make
  // the list jump under the finger. It sorts first the next time.
  final String? _last = RadioPicks.lastPlayed();

  Future<void> _toggleFavourite(String name) async {
    final list = await RadioPicks.toggleFavourite(name);
    if (mounted) setState(() => _favourites = list);
  }

  @override
  Widget build(BuildContext context) {
    final channels = RadioChannel.channels;
    final names = [for (final c in channels) c.name];
    final order = RadioPicks.order(names, _favourites, _last);

    // The old screen had a Radio/Reciters toggle, but both tabs rendered the
    // same list with the same streams and only a different title prefix. It
    // was removed rather than left as a control that does nothing.
    return AppBackground(
      title: context.l10n.radioTitle,
      actions: const [SleepTimerButton()],
      child: BlocConsumer<RadioCubit, RadioState>(
        listenWhen: (a, b) => a.errorKey != b.errorKey && b.errorKey != null,
        listener: (context, state) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.radioUnreachable)),
          );
          context.read<RadioCubit>().clearError();
        },
        builder: (context, state) {
          final cubit = context.read<RadioCubit>();
          // Station indices stay the list's own, because that is what the
          // player is told; only the order on screen changes.
          void play(int index) {
            RadioPicks.rememberPlayed(names[index]);
            cubit.toggle(index);
          }

          final current = state.currentIndex;
          final showNowPlaying =
              current != null && current >= 0 && current < channels.length;

          return ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            children: [
              if (showNowPlaying) ...[
                _NowPlaying(
                  key: RadioView.nowPlayingKey,
                  title: names[current],
                  isPlaying: state.isPlayingAt(current),
                  isBuffering: state.isBufferingAt(current),
                  isMuted: state.isMuted,
                  onPlayPressed: () => play(current),
                  onVolumePressed: cubit.toggleMute,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              for (final (n, index) in order.indexed) ...[
                if (n > 0) const SizedBox(height: AppSpacing.sm),
                RadioCard(
                  key: ValueKey('radio-station-$index'),
                  title: names[index],
                  isPlaying: state.isPlayingAt(index),
                  isActive: state.isActiveAt(index),
                  isBuffering: state.isBufferingAt(index),
                  isMuted: state.isActiveAt(index) && state.isMuted,
                  onPlayPressed: () => play(index),
                  onVolumePressed: state.isActiveAt(index)
                      ? cubit.toggleMute
                      : null,
                  isFavourite: _favourites.contains(names[index]),
                  onFavouritePressed: () => _toggleFavourite(names[index]),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// The station on air, large, with its sleep timer, above the list.
class _NowPlaying extends StatelessWidget {
  const _NowPlaying({
    super.key,
    required this.title,
    required this.isPlaying,
    required this.isBuffering,
    required this.isMuted,
    required this.onPlayPressed,
    required this.onVolumePressed,
  });

  final String title;
  final bool isPlaying;
  final bool isBuffering;
  final bool isMuted;
  final VoidCallback onPlayPressed;
  final VoidCallback onVolumePressed;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.graphic_eq,
                  size: 18,
                  color: scheme.onPrimaryContainer,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  context.l10n.radioNowPlaying,
                  style: context.texts.labelLarge?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const Spacer(),
                const SleepTimerBadge(),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              title,
              style: context.texts.titleLarge?.copyWith(
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: isMuted ? context.l10n.unmute : context.l10n.mute,
                  onPressed: onVolumePressed,
                  icon: Icon(isMuted ? Icons.volume_off : Icons.volume_up),
                ),
                const SizedBox(width: AppSpacing.lg),
                IconButton.filled(
                  iconSize: 36,
                  tooltip: isPlaying
                      ? context.l10n.pauseStation
                      : context.l10n.playStation,
                  onPressed: onPlayPressed,
                  icon: isBuffering
                      ? const SizedBox(
                          width: 36,
                          height: 36,
                          child: CircularProgressIndicator(strokeWidth: 3),
                        )
                      : Icon(isPlaying ? Icons.pause : Icons.play_arrow),
                ),
                const SizedBox(width: AppSpacing.lg),
                const SleepTimerButton(),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
