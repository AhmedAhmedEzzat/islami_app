import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:share_plus/share_plus.dart';

import '../../../core/services/islamic_calendar.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../core/state/settings_cubit.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/l10n_ext.dart';
import '../../../core/utils/prayer_labels.dart';
import '../../../core/utils/app_format.dart';

/// The month as plain text to send in a chat: a title line, then one line a
/// day with each prayer's time. Pure, for tests.
String timetableText({
  required String title,
  required List<(DateTime, List<PrayerEntry>)> rows,
  required String Function(DateTime) dayLabel,
  required String Function(DateTime) time,
  required String Function(PrayerName) prayerName,
}) => [
  title,
  // The names once, so each day's line stays short.
  [for (final e in rows.first.$2) prayerName(e.prayer)].join(' · '),
  '',
  for (final (day, prayers) in rows)
    '${dayLabel(day)}:  ${[for (final e in prayers) time(e.time)].join('  ')}',
].join('\n');

/// Every prayer for every day of a month, as printed mosque timetables are.
class TimetableView extends StatefulWidget {
  const TimetableView({super.key, required this.location});

  final PrayerLocation location;

  @override
  State<TimetableView> createState() => _TimetableViewState();
}

class _TimetableViewState extends State<TimetableView> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  /// Rows are about this tall; used to open the month on today.
  static const double _rowEstimate = 44;
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: math.max(0, (DateTime.now().day - 3) * _rowEstimate),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final settings = context.watch<SettingsCubit>().state;
    final config = settings.prayerConfig;
    final rows = PrayerTimesService.computeMonth(
      coordinates: widget.location.coordinates,
      month: _month,
      config: config,
    );
    final today = DateUtils.dateOnly(DateTime.now());
    // The phone's own clock format; without AM and PM in 12-hour time, since
    // the column already says which prayer it is.
    final time = MediaQuery.alwaysUse24HourFormatOf(context) ? DateFormat.Hm(locale) : DateFormat('h:mm', locale);

    TextStyle? head = context.texts.labelSmall?.copyWith(
      fontWeight: FontWeight.w700,
      color: scheme.primary,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.monthlyTimetable),
        actions: [
          IconButton(
            tooltip: context.l10n.shareTimetable,
            icon: const Icon(Icons.share_outlined),
            onPressed: () => SharePlus.instance.share(
              ShareParams(
                text: timetableText(
                  title: switch (widget.location.isFallback
                      ? context.l10n.defaultLocation
                      : widget.location.name) {
                    final place? when place.isNotEmpty =>
                      context.l10n.timetableShareTitle(
                        place,
                        DateFormat.yMMMM(locale).format(_month),
                      ),
                    _ => context.l10n.timetableShareTitleNoPlace(
                      DateFormat.yMMMM(locale).format(_month),
                    ),
                  },
                  rows: rows,
                  dayLabel: DateFormat('EEE d', locale).format,
                  time: time.format,
                  prayerName: (p) => prayerLabel(context, p),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: MaterialLocalizations.of(context).previousMonthTooltip,
                icon: const Icon(Icons.chevron_left),
                onPressed: () => setState(
                  () => _month = DateTime(_month.year, _month.month - 1),
                ),
              ),
              Expanded(
                child: Text(
                  DateFormat.yMMMM(locale).format(_month),
                  textAlign: TextAlign.center,
                  style: context.texts.titleMedium,
                ),
              ),
              IconButton(
                tooltip: MaterialLocalizations.of(context).nextMonthTooltip,
                icon: const Icon(Icons.chevron_right),
                onPressed: () => setState(
                  () => _month = DateTime(_month.year, _month.month + 1),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            child: Row(
              children: [
                SizedBox(width: 56, child: Text('', style: head)),
                for (final p in PrayerName.values)
                  Expanded(
                    child: Text(
                      prayerLabel(context, p),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: head,
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              // Today is in view when this month opens; other months start at the top.
              key: ValueKey(_month),
              controller: _month.year == today.year && _month.month == today.month ? _scroll : null,
              itemCount: rows.length,
              itemBuilder: (context, i) {
                final (day, entries) = rows[i];
                final isToday = day == today;
                final hijri = IslamicCalendar.of(
                  day,
                  offset: settings.hijriOffset,
                );
                return Container(
                  color: isToday
                      ? scheme.secondaryContainer
                      : (i.isEven ? null : scheme.surfaceContainerLow),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 56,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppFormat.date(
                                context,
                                DateFormat.E(locale).add_d(),
                                day,
                              ),
                              style: context.texts.labelMedium?.copyWith(
                                fontWeight: isToday ? FontWeight.w700 : null,
                              ),
                            ),
                            Text(
                              AppFormat.digits(
                                context,
                                '${hijri.hDay}/${hijri.hMonth}',
                              ),
                              style: context.texts.labelSmall?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (final e in entries)
                        Expanded(
                          child: Text(
                            AppFormat.digits(context, time.format(e.time)),
                            textAlign: TextAlign.center,
                            style: context.texts.bodySmall?.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              fontWeight: isToday ? FontWeight.w700 : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
