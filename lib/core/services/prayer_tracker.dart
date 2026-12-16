import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../constants/prefs_keys.dart';
import 'day_modes.dart';
import 'prayer_times_service.dart';
import 'review_prompt.dart';
import 'shared_prefs_helper.dart';

/// Which of the five prayers were logged on each day, one bitmask per day.
abstract final class PrayerTracker {
  static const List<PrayerName> prayers = [
    PrayerName.fajr,
    PrayerName.dhuhr,
    PrayerName.asr,
    PrayerName.maghrib,
    PrayerName.isha,
  ];

  static const int _all = 0x1F;

  /// Bumped whenever a prayer is logged or unlogged, so Home, the Prayer tab
  /// and the tracker show the same ticks.
  static final ValueNotifier<int> changes = ValueNotifier(0);

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static int maskFor(DateTime day) =>
      LocalStorageServices.getInt(PrefsKeys.prayerLog(_day(day))) ?? 0;

  static bool isDone(DateTime day, PrayerName prayer) {
    final bit = prayers.indexOf(prayer);
    return bit >= 0 && maskFor(day) & (1 << bit) != 0;
  }

  static int countFor(DateTime day) {
    final mask = maskFor(day);
    var n = 0;
    for (var i = 0; i < prayers.length; i++) {
      if (mask & (1 << i) != 0) n++;
    }
    return n;
  }

  static Future<void> toggle(DateTime day, PrayerName prayer) async {
    final bit = prayers.indexOf(prayer);
    if (bit < 0) return; // Sunrise is not a prayer to log.
    final mask = maskFor(day) ^ (1 << bit);
    await LocalStorageServices.setInt(PrefsKeys.prayerLog(_day(day)), mask);
    changes.value++;
    // Completing today is a good moment to ask for a rating, counted once a
    // day however often a prayer is unticked and ticked again.
    final key = PrefsKeys.prayerLog(_day(day));
    if (mask == _all &&
        _day(day) == _day(DateTime.now()) &&
        LocalStorageServices.getString(PrefsKeys.reviewTrackerDay) != key) {
      await LocalStorageServices.setString(PrefsKeys.reviewTrackerDay, key);
      unawaited(ReviewPrompt.noteGoodMoment());
    }
  }

  /// Consecutive days with all five prayers, counting back from [today].
  /// Today counts only once complete, so an unfinished today does not break
  /// a streak that ran up to yesterday.
  static int streak(DateTime today) {
    var day = _day(today);
    // Calendar days back, not 24-hour steps, which skip a date at a clock change.
    if (maskFor(day) != _all) day = DateTime(day.year, day.month, day.day - 1);
    var n = 0;
    while (maskFor(day) == _all) {
      n++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return n;
  }

  /// The [days] calendar days ending with [today], oldest first.
  static List<DateTime> lastDays(DateTime today, int days) => [
    for (var i = days - 1; i >= 0; i--)
      DateTime(today.year, today.month, today.day - i),
  ];

  /// On how many of the [days] days ending with [today] [prayer] was logged.
  static int daysDone(PrayerName prayer, DateTime today, int days) =>
      lastDays(today, days).where((d) => isDone(d, prayer)).length;

  /// The longest run of days with all five prayers in the [lookback] days
  /// ending with [today].
  static int bestStreak(DateTime today, {int lookback = 365}) {
    var best = 0;
    var run = 0;
    for (final day in lastDays(today, lookback)) {
      run = maskFor(day) == _all ? run + 1 : 0;
      if (run > best) best = run;
    }
    // A run longer than the lookback is still the best, and still going.
    return max(best, streak(today));
  }

  /// Share of prayers logged this month up to and including [today], 0..100.
  /// Excused days are left out.
  static int monthPercent(DateTime today) {
    var logged = 0;
    var expected = 0;
    for (var d = 1; d <= today.day; d++) {
      final day = DateTime(today.year, today.month, d);
      if (DayModes.isExcused(day)) continue;
      logged += countFor(day);
      expected += prayers.length;
    }
    if (expected == 0) return 0;
    return min(100, (logged * 100 / expected).round());
  }

  /// Whether all five prayers were logged on [day].
  static bool isComplete(DateTime day) => maskFor(day) == _all;

  /// Complete days in the seven ending with [today], and how many of those
  /// seven count: excused days are left out, and so is today until it is
  /// complete, so an unfinished morning never reads as a miss.
  static ({int kept, int outOf}) week(DateTime today) {
    var kept = 0;
    var outOf = 0;
    final t = _day(today);
    for (final day in lastDays(t, 7)) {
      if (DayModes.isExcused(day)) continue;
      final complete = isComplete(day);
      if (day == t && !complete) continue;
      outOf++;
      if (complete) kept++;
    }
    return (kept: kept, outOf: outOf);
  }

  /// A missed day is forgiven once in any [graceWindow] days, so one hard
  /// day does not undo weeks of prayer.
  static const int graceWindow = 7;

  /// Days kept up, counting back from [today]: complete days add one,
  /// excused days are passed over, and one incomplete day in any
  /// [graceWindow] days is forgiven. An unfinished today is not counted
  /// either way. There is no "lost" state: it only ever starts again.
  static int steadyRun(DateTime today) {
    var day = _day(today);
    if (!isComplete(day)) day = DateTime(day.year, day.month, day.day - 1);
    var n = 0;
    int? lastGrace; // Steps back at which the last grace was used.
    for (var step = 0; step < 3650; step++) {
      if (isComplete(day)) {
        n++;
      } else if (!DayModes.isExcused(day)) {
        if (lastGrace != null && step - lastGrace < graceWindow) break;
        lastGrace = step;
      }
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return n;
  }

  /// The longest run of days kept up in the [lookback] days ending with
  /// [today], by the same rules as [steadyRun].
  static int bestSteadyRun(DateTime today, {int lookback = 120}) {
    var best = 0;
    var n = 0;
    int? lastGrace;
    final days = lastDays(today, lookback);
    for (var i = 0; i < days.length; i++) {
      final day = days[i];
      if (isComplete(day)) {
        n++;
      } else if (i == days.length - 1 || DayModes.isExcused(day)) {
        // An unfinished today, or an excused day: neither counts.
      } else if (lastGrace == null || i - lastGrace >= graceWindow) {
        lastGrace = i;
      } else {
        n = 0;
        lastGrace = i;
      }
      best = max(best, n);
    }
    return max(best, steadyRun(today));
  }

  /// On how many of the [days] days ending with [today] [prayer] was
  /// logged, out of the days that were not excused.
  static ({int done, int outOf}) prayerDays(
    PrayerName prayer,
    DateTime today,
    int days,
  ) {
    var done = 0;
    var outOf = 0;
    for (final d in lastDays(today, days)) {
      if (DayModes.isExcused(d)) continue;
      outOf++;
      if (isDone(d, prayer)) done++;
    }
    return (done: done, outOf: outOf);
  }
}
