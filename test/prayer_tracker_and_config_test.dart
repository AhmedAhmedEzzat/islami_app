import 'package:adhan/adhan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/core/services/day_modes.dart';
import 'package:sakina/core/services/prayer_config.dart';
import 'package:sakina/core/services/prayer_times_service.dart';
import 'package:sakina/core/services/prayer_tracker.dart';
import 'package:sakina/core/services/shared_prefs_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> logAll(DateTime day) async {
  for (final p in PrayerTracker.prayers) {
    await PrayerTracker.toggle(day, p);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PrayerTracker', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await LocalStorageServices.init();
    });

    final today = DateTime(2026, 10, 15, 14, 30);

    test('toggle marks and unmarks a prayer', () async {
      await PrayerTracker.toggle(today, PrayerName.asr);
      expect(PrayerTracker.isDone(today, PrayerName.asr), isTrue);
      expect(PrayerTracker.countFor(today), 1);
      await PrayerTracker.toggle(today, PrayerName.asr);
      expect(PrayerTracker.isDone(today, PrayerName.asr), isFalse);
    });

    test('sunrise cannot be logged', () async {
      await PrayerTracker.toggle(today, PrayerName.sunrise);
      expect(PrayerTracker.countFor(today), 0);
    });

    test('the time of day does not matter, only the date', () async {
      await PrayerTracker.toggle(DateTime(2026, 10, 15, 5), PrayerName.fajr);
      expect(PrayerTracker.isDone(DateTime(2026, 10, 15, 23), PrayerName.fajr), isTrue);
    });

    test('streak counts complete days back from yesterday', () async {
      for (var i = 1; i <= 3; i++) {
        await logAll(today.subtract(Duration(days: i)));
      }
      // Today is unfinished: it must not break the streak.
      await PrayerTracker.toggle(today, PrayerName.fajr);
      expect(PrayerTracker.streak(today), 3);
    });

    test('a complete today extends the streak', () async {
      await logAll(today.subtract(const Duration(days: 1)));
      await logAll(today);
      expect(PrayerTracker.streak(today), 2);
    });

    test('a gap ends the streak', () async {
      await logAll(today.subtract(const Duration(days: 1)));
      await logAll(today.subtract(const Duration(days: 3)));
      expect(PrayerTracker.streak(today), 1);
    });

    test('month percentage covers only days so far', () async {
      final early = DateTime(2026, 10, 2);
      await logAll(DateTime(2026, 10, 1));
      expect(PrayerTracker.monthPercent(early), 50);
    });
  });

  group('gentle consistency', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await LocalStorageServices.init();
    });

    final today = DateTime(2026, 10, 15, 14, 30);
    DateTime ago(int days) => DateTime(today.year, today.month, today.day - days);

    test('the week counts complete days, and an unfinished today is not a miss', () async {
      await logAll(ago(1));
      await logAll(ago(2));
      await PrayerTracker.toggle(today, PrayerName.fajr);
      final w = PrayerTracker.week(today);
      expect(w.kept, 2);
      expect(w.outOf, 6);
      await logAll(today); // Fajr was ticked, so this unticks it...
      await PrayerTracker.toggle(today, PrayerName.fajr); // ...and this ticks it again.
      expect(PrayerTracker.week(today), (kept: 3, outOf: 7));
    });

    test('one missed day a week is forgiven, a second one is not', () async {
      for (final d in [1, 2, 4, 5, 6]) {
        await logAll(ago(d));
      }
      // Day 3 missed: forgiven, so the run reaches back over it.
      expect(PrayerTracker.steadyRun(today), 5);
      // A second miss within the week (day 7) ends the run there.
      await logAll(ago(8));
      expect(PrayerTracker.steadyRun(today), 5);
    });

    test('a missed yesterday is forgiven too', () async {
      await logAll(ago(2));
      await logAll(ago(3));
      expect(PrayerTracker.steadyRun(today), 2);
    });

    test('excused days are left out of every count', () async {
      await logAll(ago(1));
      await DayModes.set(DayMode.excused, true, now: ago(4));
      await DayModes.set(DayMode.excused, false, now: ago(2));
      await logAll(ago(5));
      await logAll(ago(6));
      // Days 2 to 4 were excused, so the run passes over them.
      expect(PrayerTracker.steadyRun(today), 3);
      final w = PrayerTracker.week(today);
      expect(w.outOf, 3); // Days 1, 5 and 6; today is unfinished.
      expect(PrayerTracker.prayerDays(PrayerName.fajr, today, 7), (done: 3, outOf: 4));
    });

    test('the longest steady run is found in the past too', () async {
      for (var d = 20; d <= 29; d++) {
        await logAll(ago(d));
      }
      expect(PrayerTracker.steadyRun(today), 0);
      expect(PrayerTracker.bestSteadyRun(today), 10);
    });
  });

  group('DayModes', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await LocalStorageServices.init();
    });

    final start = DateTime(2026, 3, 1, 9);
    DateTime plus(int days) => DateTime(start.year, start.month, start.day + days, 9);

    test('a mode covers each day from when it was turned on, and keeps them when off', () async {
      expect(DayModes.isOn(DayMode.travel, start), isFalse);
      await DayModes.set(DayMode.travel, true, now: start);
      expect(DayModes.isOn(DayMode.travel, plus(2)), isTrue);
      expect(DayModes.isTravel(plus(2)), isTrue);
      expect(DayModes.isTravel(plus(-1)), isFalse);

      await DayModes.set(DayMode.travel, false, now: plus(3));
      expect(DayModes.isOn(DayMode.travel, plus(4)), isFalse);
      for (var d = 0; d <= 3; d++) {
        expect(DayModes.isTravel(plus(d)), isTrue, reason: 'day $d');
      }
      expect(DayModes.isTravel(plus(4)), isFalse);
      // The two modes are separate.
      expect(DayModes.isExcused(plus(1)), isFalse);
    });

    test('a mode left on ends by itself after the longest spell', () async {
      await DayModes.set(DayMode.excused, true, now: start);
      expect(DayModes.isOn(DayMode.excused, plus(DayModes.longestSpell - 1)), isTrue);
      expect(DayModes.isOn(DayMode.excused, plus(DayModes.longestSpell)), isFalse);
      expect(DayModes.isExcused(plus(DayModes.longestSpell + 3)), isFalse);
    });
  });

  group('PrayerConfig', () {
    final cairo = Coordinates(30.0444, 31.2357);
    final date = DateTime(2026, 6, 15, 9);

    DateTime asrWith(PrayerConfig c) => PrayerTimesService.computeFor(
      coordinates: cairo,
      date: date,
      config: c,
    ).entry(PrayerName.asr).time;

    test('Hanafi Asr is later than the standard Asr', () {
      expect(
        asrWith(const PrayerConfig(madhab: 'hanafi')).isAfter(asrWith(const PrayerConfig())),
        isTrue,
      );
    });

    test('a minute adjustment shifts only that prayer', () {
      final base = PrayerTimesService.computeFor(coordinates: cairo, date: date);
      final moved = PrayerTimesService.computeFor(
        coordinates: cairo,
        date: date,
        config: const PrayerConfig(adjustments: {PrayerName.isha: 5}),
      );
      expect(
        moved.entry(PrayerName.isha).time.difference(base.entry(PrayerName.isha).time),
        const Duration(minutes: 5),
      );
      expect(moved.entry(PrayerName.fajr).time, base.entry(PrayerName.fajr).time);
    });

    test('adjustments round-trip through storage, dropping zeros', () {
      const map = {PrayerName.fajr: 2, PrayerName.isha: -3, PrayerName.asr: 0};
      final encoded = PrayerConfig.encodeAdjustments(map);
      expect(encoded, isNot(contains('asr')));
      expect(PrayerConfig.decodeAdjustments(encoded), {PrayerName.fajr: 2, PrayerName.isha: -3});
    });

    test('garbage in storage decodes to nothing rather than throwing', () {
      expect(PrayerConfig.decodeAdjustments('nonsense,fajr:x,:3'), isEmpty);
    });

    test('every listed method computes times', () {
      for (final m in PrayerConfig.methods) {
        final r = PrayerTimesService.computeFor(
          coordinates: cairo,
          date: date,
          config: PrayerConfig(method: m),
        );
        expect(r.prayers, hasLength(6), reason: m);
      }
    });

    test('a month has one row per day', () {
      final month = PrayerTimesService.computeMonth(coordinates: cairo, month: DateTime(2026, 2, 10));
      expect(month, hasLength(28));
      expect(month.first.$1, DateTime(2026, 2, 1));
    });

    test('the Qibla from Cairo points south-east', () {
      final bearing = PrayerTimesService.qiblaBearing(cairo);
      expect(bearing, inInclusiveRange(130, 140));
    });
  });

  group('PrayerTracker statistics', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await LocalStorageServices.init();
    });

    final today = DateTime(2026, 10, 19);
    DateTime ago(int n) => DateTime(2026, 10, 19 - n);
    Future<void> complete(DateTime day) async {
      for (final p in PrayerTracker.prayers) {
        await PrayerTracker.toggle(day, p);
      }
    }

    test('lastDays steps by calendar date, oldest first, across a clock change', () {
      final days = PrayerTracker.lastDays(DateTime(2026, 11, 3), 5);
      expect(days.map((d) => d.day), [30, 31, 1, 2, 3]);
      expect(days.toSet(), hasLength(5));
    });

    test('daysDone counts one prayer over the window', () async {
      await PrayerTracker.toggle(ago(0), PrayerName.fajr);
      await PrayerTracker.toggle(ago(3), PrayerName.fajr);
      await PrayerTracker.toggle(ago(40), PrayerName.fajr);
      expect(PrayerTracker.daysDone(PrayerName.fajr, today, 30), 2);
      expect(PrayerTracker.daysDone(PrayerName.isha, today, 30), 0);
    });

    test('bestStreak is never less than the current streak, however long', () async {
      for (var n = 0; n < 380; n++) {
        await complete(ago(n));
      }
      expect(PrayerTracker.bestStreak(today), PrayerTracker.streak(today));
      expect(PrayerTracker.streak(today), 380);
    });

    test('bestStreak finds the longest run, not just the current one', () async {
      for (final n in [20, 19, 18, 17, 2, 1]) {
        await complete(ago(n));
      }
      expect(PrayerTracker.bestStreak(today), 4);
      expect(PrayerTracker.streak(today), 2);
    });
  });
}
