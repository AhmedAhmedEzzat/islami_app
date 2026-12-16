import 'package:material_ui/material_ui.dart';

import '../../../core/services/prayer_times_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/live_clock.dart';
import '../../../core/utils/l10n_ext.dart';
import '../../../core/utils/prayer_labels.dart';
import '../../../core/utils/app_format.dart';

/// "01:02:03" — hours are not wrapped, so a gap over a day still reads right.
String formatCountdown(Duration d) {
  if (d.isNegative) return '00:00:00';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

/// The next prayer, its time, a live countdown and progress since the last one.
class NextPrayerCard extends StatelessWidget {
  const NextPrayerCard({
    super.key,
    required this.result,
    required this.now,
    this.subtitle,
    this.onTap,
    this.footer,
    this.ring = false,
  });

  /// The Prayer screen's layout: the countdown inside a ring that fills as
  /// the next prayer nears, with the name and time beside it.
  final bool ring;

  static const Key ringKey = Key('next-prayer-ring');

  final PrayerTimesResult result;
  final DateTime now;

  /// Shown under the label, e.g. the place the times are for.
  final String? subtitle;
  final VoidCallback? onTap;

  /// Shown under the progress bar, inside the card.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final next = result.next!;

    // Progress through the gap between the previous prayer and the next one.
    final before = result.prayers.lastWhere(
      (p) => !p.time.isAfter(now),
      orElse: () => result.prayers.first,
    );
    final span = next.time.difference(before.time).inSeconds;
    double progressAt(DateTime now) {
      final done = now.difference(before.time).inSeconds;
      return span <= 0 ? 0.0 : (done / span).clamp(0.0, 1.0);
    }

    if (ring) return _ringCard(context, next, progressAt);

    return Card(
      color: scheme.primaryContainer,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                subtitle == null
                    ? context.l10n.nextPrayer
                    : '${context.l10n.nextPrayer} · $subtitle',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.labelLarge?.copyWith(
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Long names at large font scales shrink rather than clip.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.bottomStart,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            prayerLabel(context, next.prayer),
                            style: context.texts.headlineMedium?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Text(
                            AppFormat.time(context, next.time),
                            style: context.texts.titleMedium?.copyWith(
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  // Only the countdown and the bar below tick each second.
                  LiveClock(
                    now: now,
                    builder: (context, now) => Text(
                      AppFormat.digits(
                        context,
                        formatCountdown(next.time.difference(now)),
                      ),
                      // Left to right keeps the countdown steady as it ticks.
                      textDirection: TextDirection.ltr,
                      style: context.texts.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              ClipRRect(
                borderRadius: AppRadius.pillRadius,
                child: LiveClock(
                  now: now,
                  builder: (context, now) => LinearProgressIndicator(
                    value: progressAt(now),
                    minHeight: 6,
                    backgroundColor: scheme.onPrimaryContainer.withValues(
                      alpha: 0.15,
                    ),
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
              if (footer != null) ...[
                const SizedBox(height: AppSpacing.md),
                footer!,
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _ringCard(BuildContext context, PrayerEntry next, double Function(DateTime) progressAt) {
    final scheme = context.colors;
    final on = scheme.onPrimaryContainer;
    final size = (MediaQuery.textScalerOf(context).scale(120)).clamp(120.0, 168.0);
    return Card(
      color: scheme.primaryContainer,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SizedBox.square(
                    key: ringKey,
                    dimension: size,
                    // Only the ring and the countdown inside it tick each second.
                    child: LiveClock(
                      now: now,
                      builder: (context, now) => Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: progressAt(now),
                            strokeWidth: 8,
                            strokeCap: StrokeCap.round,
                            backgroundColor: on.withValues(alpha: 0.15),
                            color: on,
                          ),
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  AppFormat.digits(context, formatCountdown(next.time.difference(now))),
                                  textDirection: TextDirection.ltr,
                                  style: context.texts.titleLarge?.copyWith(
                                    color: on,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          subtitle == null ? context.l10n.nextPrayer : '${context.l10n.nextPrayer} · $subtitle',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.labelLarge?.copyWith(color: on),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            prayerLabel(context, next.prayer),
                            style: context.texts.headlineMedium?.copyWith(color: on, fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          AppFormat.time(context, next.time),
                          style: context.texts.titleMedium?.copyWith(color: on),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (footer != null) ...[
                const SizedBox(height: AppSpacing.md),
                footer!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
