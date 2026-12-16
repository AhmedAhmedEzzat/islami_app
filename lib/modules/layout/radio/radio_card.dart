import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/l10n_ext.dart';

class RadioCard extends StatelessWidget {
  const RadioCard({
    super.key,
    required this.title,
    required this.isPlaying,
    required this.isActive,
    required this.isBuffering,
    required this.isMuted,
    required this.onPlayPressed,
    this.onVolumePressed,
    this.isFavourite = false,
    this.onFavouritePressed,
  });

  final String title;
  final bool isPlaying;
  final bool isActive;
  final bool isBuffering;
  final bool isMuted;
  final VoidCallback onPlayPressed;

  /// Null while this station is not active, which disables the button rather
  /// than letting it silently do nothing.
  final VoidCallback? onVolumePressed;

  final bool isFavourite;

  /// Stars the station so it sorts to the top; no star button when null.
  final VoidCallback? onFavouritePressed;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;

    return Card(
      color: isActive ? scheme.primaryContainer : scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            IconButton.filled(
              tooltip: isPlaying
                  ? context.l10n.pauseStation
                  : context.l10n.playStation,
              onPressed: onPlayPressed,
              icon: isBuffering
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : Icon(isPlaying ? Icons.pause : Icons.play_arrow),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                title,
                style: context.texts.titleMedium?.copyWith(
                  color: isActive
                      ? scheme.onPrimaryContainer
                      : scheme.onSurface,
                ),
              ),
            ),
            if (onFavouritePressed != null)
              IconButton(
                tooltip: isFavourite
                    ? context.l10n.removeFavourite
                    : context.l10n.addFavourite,
                isSelected: isFavourite,
                onPressed: onFavouritePressed,
                icon: const Icon(Icons.star_border),
                selectedIcon: Icon(Icons.star, color: scheme.primary),
              ),
            IconButton(
              tooltip: isMuted ? context.l10n.unmute : context.l10n.mute,
              onPressed: onVolumePressed,
              icon: Icon(isMuted ? Icons.volume_off : Icons.volume_up),
            ),
          ],
        ),
      ),
    );
  }
}
