import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/services/day_modes.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../core/services/prayer_tracker.dart';
import '../../../core/services/qada.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/l10n_ext.dart';
import '../../../core/utils/prayer_labels.dart';
import '../../../core/widgets/text_prompt_dialog.dart';

/// Log each of the five prayers as you pray it, with the week at a glance
/// and how steady it has been, and count the missed prayers still to make
/// up. Nothing here ever reads as lost: a missed day a week is forgiven,
/// excused days are left out, and travel days show the shortened prayers.
class TrackerView extends StatefulWidget {
  const TrackerView({super.key});

  static Key modeKey(DayMode mode) => ValueKey('tracker-mode-${mode.name}');

  @override
  State<TrackerView> createState() => _TrackerViewState();
}

class _TrackerViewState extends State<TrackerView> {
  /// The four-rak'ah prayers, which may be shortened while travelling.
  static const _shortened = {PrayerName.dhuhr, PrayerName.asr, PrayerName.isha};

  DateTime _selected = DateUtils.dateOnly(DateTime.now());

  Future<void> _setMode(DayMode mode, bool on) async {
    await DayModes.set(mode, on);
    if (mounted) setState(() {});
  }

  Future<void> _toggle(prayer) async {
    HapticFeedback.selectionClick();
    await PrayerTracker.toggle(_selected, prayer);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colors;
    final today = DateUtils.dateOnly(DateTime.now());
    final locale = Localizations.localeOf(context).toLanguageTag();
    // The last seven days, oldest first, by calendar date.
    final week = PrayerTracker.lastDays(today, 7);
    final weekCount = PrayerTracker.week(today);
    final steady = PrayerTracker.steadyRun(today);
    final selectedExcused = DayModes.isExcused(_selected);
    final selectedTravel = DayModes.isTravel(_selected);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.prayerTracker)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(
            children: [
              Expanded(
                child: _Stat(
                  icon: Icons.calendar_view_week_outlined,
                  label: weekCount.outOf == 0
                      ? l10n.trackerWeekNone
                      : l10n.trackerWeekDays(weekCount.kept, weekCount.outOf),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _Stat(
                  icon: Icons.insights_outlined,
                  label: l10n.trackerMonth(PrayerTracker.monthPercent(today)),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            steady > 0 ? l10n.trackerSteady(steady) : l10n.trackerWelcomeBack,
            style: context.texts.titleSmall,
          ),
          Text(
            l10n.trackerGraceNote,
            style: context.texts.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(l10n.trackerThisWeek, style: context.texts.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              for (final day in week)
                Expanded(
                  child: InkWell(
                    borderRadius: AppRadius.cardRadius,
                    onTap: () => setState(() => _selected = day),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                      decoration: BoxDecoration(
                        borderRadius: AppRadius.cardRadius,
                        color: day == _selected ? scheme.secondaryContainer : null,
                      ),
                      child: Column(
                        children: [
                          Text(DateFormat.E(locale).format(day), style: context.texts.labelSmall),
                          const SizedBox(height: AppSpacing.xs),
                          if (DayModes.isTravel(day))
                            Icon(Icons.luggage_outlined, size: 12, color: scheme.onSurfaceVariant),
                          if (DayModes.isExcused(day))
                            Tooltip(
                              message: l10n.excusedDay,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                                child: Icon(Icons.pause_circle_outline, size: 18, color: scheme.onSurfaceVariant),
                              ),
                            )
                          else
                          for (final p in PrayerTracker.prayers)
                            Container(
                              margin: const EdgeInsets.all(1.5),
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: PrayerTracker.isDone(day, p)
                                    ? scheme.primary
                                    : scheme.outlineVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            _selected == today
                ? l10n.trackerToday
                : DateFormat.yMMMMEEEEd(locale).format(_selected),
            style: context.texts.titleMedium,
          ),
          Text(
            selectedExcused ? l10n.excusedSubtitle : l10n.trackerHint,
            style: context.texts.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.sm),
          Card(
            color: scheme.surfaceContainerLow,
            child: Column(
              children: [
                for (final p in PrayerTracker.prayers)
                  CheckboxListTile(
                    value: PrayerTracker.isDone(_selected, p),
                    onChanged: (_) => _toggle(p),
                    title: Text(prayerLabel(context, p)),
                    subtitle: selectedTravel && _shortened.contains(p) ? Text(l10n.travelTwoRakahs) : null,
                    controlAffinity: ListTileControlAffinity.trailing,
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(l10n.dayModesTitle, style: context.texts.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Card(
            color: scheme.surfaceContainerLow,
            child: Column(
              children: [
                for (final (mode, icon, title, subtitle) in [
                  (DayMode.excused, Icons.pause_circle_outline, l10n.excusedSetting, l10n.excusedSubtitle),
                  (DayMode.travel, Icons.luggage_outlined, l10n.travelSetting, l10n.travelSubtitle),
                ])
                  SwitchListTile(
                    key: TrackerView.modeKey(mode),
                    value: DayModes.isOn(mode, today),
                    secondary: Icon(icon),
                    title: Text(title),
                    subtitle: Text(
                      DayModes.isOn(mode, today)
                          ? '${l10n.dayModeSince(DateFormat.MMMd(locale).format(DayModes.since(mode)!))}\n$subtitle'
                          : subtitle,
                    ),
                    isThreeLine: true,
                    onChanged: (on) => _setMode(mode, on),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          _Last30Days(today: today),
          const SizedBox(height: AppSpacing.xl),
          _QadaSection(
            onChanged: () {
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
    );
  }
}

/// Missed prayers to make up: a count per prayer, made up one at a time.
class _QadaSection extends StatelessWidget {
  const _QadaSection({required this.onChanged});

  final VoidCallback onChanged;

  Future<void> _addDays(BuildContext context) async {
    final text = await showTextPrompt(
      context,
      title: context.l10n.qadaAddDays,
      confirm: context.l10n.qadaAdd,
      message: context.l10n.qadaAddDaysHint,
      label: context.l10n.qadaDays,
      numeric: true,
      maxLength: 5,
    );
    final days = int.tryParse(text ?? '');
    if (days == null || days <= 0) return;
    await Qada.addDays(days);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colors;
    final total = Qada.total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Wraps rather than overflows with large text on a narrow phone.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l10n.qadaTitle, style: context.texts.titleMedium),
            TextButton.icon(
              onPressed: () => _addDays(context),
              icon: const Icon(Icons.add),
              label: Text(l10n.qadaAddDays),
            ),
          ],
        ),
        Text(
          total == 0 ? l10n.qadaNone : l10n.qadaTotal(total),
          style: context.texts.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.sm),
        Card(
          color: scheme.surfaceContainerLow,
          child: Column(
            children: [
              for (final p in PrayerTracker.prayers)
                ListTile(
                  title: Text(prayerLabel(context, p)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l10n.qadaMadeUp,
                        onPressed: Qada.count(p) == 0
                            ? null
                            : () async {
                                HapticFeedback.selectionClick();
                                await Qada.add(p, -1);
                                onChanged();
                              },
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      SizedBox(
                        width: 48,
                        child: Text(
                          '${Qada.count(p)}',
                          textAlign: TextAlign.center,
                          style: context.texts.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.qadaMissed,
                        onPressed: () async {
                          HapticFeedback.selectionClick();
                          await Qada.add(p, 1);
                          onChanged();
                        },
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Card(
          color: scheme.surfaceContainerLow,
          child: ListTile(
            leading: Icon(Icons.nightlight_outlined, color: scheme.primary),
            title: Text(l10n.qadaFasts),
            subtitle: Text(l10n.qadaFastsHint),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: l10n.qadaMadeUp,
                  onPressed: Qada.fasts == 0
                      ? null
                      : () async {
                          HapticFeedback.selectionClick();
                          await Qada.addFasts(-1);
                          onChanged();
                        },
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                SizedBox(
                  width: 40,
                  child: Text('${Qada.fasts}', textAlign: TextAlign.center, style: context.texts.titleMedium),
                ),
                IconButton(
                  tooltip: l10n.qadaMissed,
                  onPressed: () async {
                    HapticFeedback.selectionClick();
                    await Qada.addFasts(1);
                    onChanged();
                  },
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The last 30 days, one row of squares per prayer, with how often each was
/// logged and the best run of complete days.
class _Last30Days extends StatelessWidget {
  const _Last30Days({required this.today});

  final DateTime today;
  static const int days = 30;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colors;
    final span = PrayerTracker.lastDays(today, days);
    final excused = {for (final d in span) if (DayModes.isExcused(d)) d};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.trackerLast30, style: context.texts.titleMedium),
        Text(
          l10n.trackerBestSteady(PrayerTracker.bestSteadyRun(today)),
          style: context.texts.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.sm),
        Card(
          color: scheme.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              children: [
                for (final p in PrayerTracker.prayers)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 48,
                          child: Text(prayerLabel(context, p), style: context.texts.labelSmall, maxLines: 1),
                        ),
                        Expanded(
                          // Oldest at the start, today at the end, in reading direction.
                          child: Row(
                            children: [
                              for (final day in span)
                                Expanded(
                                  child: AspectRatio(
                                    aspectRatio: 1,
                                    // An excused day is an empty outline: neither done nor missed.
                                    child: Container(
                                      margin: const EdgeInsets.all(0.5),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(2),
                                        border: excused.contains(day) ? Border.all(color: scheme.outlineVariant) : null,
                                        color: PrayerTracker.isDone(day, p)
                                            ? scheme.primary
                                            : excused.contains(day)
                                            ? null
                                            : scheme.outlineVariant.withValues(alpha: 0.5),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 38,
                          child: Text(
                            _percent(context, PrayerTracker.prayerDays(p, today, days)),
                            textAlign: TextAlign.end,
                            style: context.texts.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String _percent(BuildContext context, ({int done, int outOf}) d) =>
    d.outOf == 0 ? '–' : context.l10n.percentValue((d.done * 100 / d.outOf).round());

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: context.colors.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Icon(icon, color: context.colors.onPrimaryContainer),
            const SizedBox(height: AppSpacing.sm),
            Text(
              label,
              textAlign: TextAlign.center,
              style: context.texts.titleSmall?.copyWith(color: context.colors.onPrimaryContainer),
            ),
          ],
        ),
      ),
    );
  }
}
