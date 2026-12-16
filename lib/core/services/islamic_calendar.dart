import 'package:flutter/foundation.dart';
import 'package:hijri/hijri_calendar.dart';

/// The fixed-date occasions of the Islamic year.
enum IslamicEvent {
  newYear(1, 1),
  ashura(1, 10),
  ramadan(9, 1),
  lastTenNights(9, 21),
  eidFitr(10, 1),
  dhulHijjah(12, 1),
  arafah(12, 9),
  eidAdha(12, 10);

  const IslamicEvent(this.month, this.day);

  final int month;
  final int day;
}

@immutable
class UpcomingEvent {
  const UpcomingEvent(this.event, this.date, this.hijriYear);

  final IslamicEvent event;
  final DateTime date;
  final int hijriYear;

  /// Calendar days from [today]. Counted between UTC dates: local midnights
  /// are 23 hours apart across a clock change, which as a span is a day short.
  int daysFrom(DateTime today) => DateTime.utc(date.year, date.month, date.day)
      .difference(DateTime.utc(today.year, today.month, today.day))
      .inDays;
}

/// Hijri dates, with the user's day adjustment applied in exactly one place.
///
/// The `hijri` package follows the Umm al-Qura calendar; local moon sighting
/// can put a month a day either side, so the user may shift every Hijri date
/// by up to two days.
abstract final class IslamicCalendar {
  static DateTime _date(DateTime d) => DateTime(d.year, d.month, d.day);

  /// The Hijri date of Gregorian [date].
  static HijriCalendar of(DateTime date, {int offset = 0}) =>
      HijriCalendar.fromDate(DateTime(date.year, date.month, date.day + offset));

  /// The Gregorian date of a Hijri date.
  static DateTime toGregorian(int year, int month, int day, {int offset = 0}) =>
      _shift(HijriCalendar().hijriToGregorian(year, month, day), -offset);

  /// [days] calendar days after [d], at midnight. Adding 24-hour spans
  /// instead lands on the wrong date across a clock change.
  static DateTime _shift(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

  static int daysInMonth(int year, int month) =>
      HijriCalendar().getDaysInMonth(year, month);

  /// The White Days, traditionally fasted: the 13th to 15th of each month.
  static bool isWhiteDay(int hijriDay) => hijriDay >= 13 && hijriDay <= 15;

  /// Events falling on a given Hijri day.
  static List<IslamicEvent> eventsOn(int month, int day) =>
      [for (final e in IslamicEvent.values) if (e.month == month && e.day == day) e];

  /// The next [count] events from [today], soonest first. Today's event counts.
  static List<UpcomingEvent> upcoming(DateTime today, {int offset = 0, int count = 5}) {
    final start = _date(today);
    final year = of(start, offset: offset).hYear;
    final all = <UpcomingEvent>[
      for (final y in [year, year + 1])
        for (final e in IslamicEvent.values)
          UpcomingEvent(e, toGregorian(y, e.month, e.day, offset: offset), y),
    ]..sort((a, b) => a.date.compareTo(b.date));
    return all.where((u) => !u.date.isBefore(start)).take(count).toList();
  }

  /// The day of Ramadan, or null outside it.
  static int? ramadanDay(DateTime date, {int offset = 0}) {
    final h = of(date, offset: offset);
    return h.hMonth == 9 ? h.hDay : null;
  }

  /// Whole calendar days from [a] to [b], unaffected by clock changes.
  static int _daysBetween(DateTime a, DateTime b) =>
      DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  /// A khatma that ends with Ramadan: during Ramadan, from [today] to its
  /// last day; within [lead] days before it, the whole month from the 1st.
  /// Null at other times, or with fewer than three days of Ramadan left.
  static ({DateTime start, int days})? ramadanKhatma(DateTime today, {int offset = 0, int lead = 15}) {
    final day = _date(today);
    final h = of(day, offset: offset);
    if (h.hMonth == 9) {
      final left = daysInMonth(h.hYear, 9) - h.hDay + 1;
      return left < 3 ? null : (start: day, days: left);
    }
    final year = h.hMonth < 9 ? h.hYear : h.hYear + 1;
    final start = toGregorian(year, 9, 1, offset: offset);
    final until = _daysBetween(day, start);
    if (until <= 0 || until > lead) return null;
    return (start: start, days: daysInMonth(year, 9));
  }

  /// Which of Ramadan's last ten nights begins on the evening of [date]
  /// (21 to the month's last), or null. An Islamic night comes before its
  /// day, so the 21st night is the evening of the 20th.
  static int? lastTenNight(DateTime date, {int offset = 0}) {
    final h = of(date, offset: offset);
    if (h.hMonth != 9 || h.hDay < 20) return null;
    final night = h.hDay + 1;
    return night <= daysInMonth(h.hYear, 9) ? night : null;
  }

  /// The Eid that [date] falls in: the first three days of Shawwal, or
  /// the 10th to 13th of Dhul-Hijjah; null on other days.
  static IslamicEvent? eidOn(DateTime date, {int offset = 0}) {
    final h = of(date, offset: offset);
    if (h.hMonth == 10 && h.hDay <= 3) return IslamicEvent.eidFitr;
    if (h.hMonth == 12 && h.hDay >= 10 && h.hDay <= 13) return IslamicEvent.eidAdha;
    return null;
  }

  /// The first [days] days of Shawwal, just after Ramadan; with the Hijri
  /// year, so an offer put away once stays away until next year.
  static int? afterRamadanYear(DateTime date, {int offset = 0, int days = 15}) {
    final h = of(date, offset: offset);
    return h.hMonth == 10 && h.hDay <= days ? h.hYear : null;
  }
}
