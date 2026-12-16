import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/prayer_times_service.dart';
import '../services/prayer_tracker.dart';
import '../theme/app_colors.dart';
import '../utils/l10n_ext.dart';
import '../utils/prayer_labels.dart';

/// The round tick beside a prayer: tap to log it as prayed, tap again to
/// take that back. A prayer whose time has not come yet cannot be logged.
///
/// The tap target is 48 dp, the circle inside it [size].
class PrayerCheck extends StatelessWidget {
  const PrayerCheck({
    super.key,
    required this.day,
    required this.prayer,
    required this.enabled,
    this.size = 24,
    this.onColor,
    this.offColor,
  });

  final DateTime day;
  final PrayerName prayer;

  /// False before the prayer's time.
  final bool enabled;
  final double size;

  /// The circle's colours when logged and when not, for use on a dark card.
  final Color? onColor;
  final Color? offColor;

  static Key keyFor(PrayerName prayer) => Key('prayer-check-${prayer.name}');

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final l10n = context.l10n;
    return ValueListenableBuilder<int>(
      valueListenable: PrayerTracker.changes,
      builder: (context, _, _) {
        final done = PrayerTracker.isDone(day, prayer);
        final on = onColor ?? scheme.primary;
        final off = offColor ?? scheme.outline;
        final name = prayerLabel(context, prayer);
        return Semantics(
          checked: done,
          enabled: enabled,
          label: l10n.prayerCheckLabel(name),
          excludeSemantics: true,
          child: InkResponse(
            key: keyFor(prayer),
            radius: 24,
            onTap: !enabled
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    PrayerTracker.toggle(day, prayer);
                  },
            child: SizedBox.square(
              dimension: 48,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? on : Colors.transparent,
                    border: Border.all(
                      color: done
                          ? on
                          : off.withValues(alpha: enabled ? 1 : 0.4),
                      width: 2,
                    ),
                  ),
                  child: done
                      ? Icon(
                          Icons.check,
                          size: size * 0.7,
                          color: onColor == null
                              ? scheme.onPrimary
                              : scheme.primary,
                        )
                      : null,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
