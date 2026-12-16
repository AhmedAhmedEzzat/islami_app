import 'package:flutter/foundation.dart';

import '../constants/prefs_keys.dart';
import 'shared_prefs_helper.dart';

/// The two kinds of day the prayer tracker treats differently: days the
/// reader is excused from prayer (during a period, for example), which are
/// left out of every count, and travel days, when the four-rak'ah prayers
/// may be shortened and combined.
///
/// Each is a switch the reader turns on and off. While on, every day from
/// the one it was turned on counts; turning it off keeps those days.
enum DayMode { excused, travel }

abstract final class DayModes {
  /// Bumped whenever a mode changes, for screens to rebuild on.
  static final ValueNotifier<int> changes = ValueNotifier(0);

  /// Days kept; older ones are dropped when a mode is turned off.
  static const int keepDays = 400;

  /// A mode left on is taken to have ended after this many days, so a
  /// forgotten switch does not hide months of prayers.
  static const int longestSpell = 45;

  static String _daysKey(DayMode m) => m == DayMode.excused ? PrefsKeys.excusedDays : PrefsKeys.travelDays;
  static String _sinceKey(DayMode m) => m == DayMode.excused ? PrefsKeys.excusedSince : PrefsKeys.travelSince;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Whole calendar days from [a] to [b], unaffected by clock changes.
  static int _daysBetween(DateTime a, DateTime b) =>
      DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  static String key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime? _parse(String? raw) {
    final parts = (raw ?? '').split('-').map(int.tryParse).toList();
    if (parts.length != 3 || parts.contains(null)) return null;
    return DateTime(parts[0]!, parts[1]!, parts[2]!);
  }

  /// The day [mode] was turned on, while it is on.
  static DateTime? since(DayMode mode) => _parse(LocalStorageServices.getString(_sinceKey(mode)));

  /// Whether [mode] is on now.
  static bool isOn(DayMode mode, DateTime now) {
    final from = since(mode);
    if (from == null) return false;
    return _daysBetween(from, now) < longestSpell;
  }

  /// Whether [day] is one of [mode]'s days.
  static bool has(DayMode mode, DateTime day) {
    final d = _day(day);
    final from = since(mode);
    if (from != null && !d.isBefore(from) && _daysBetween(from, d) < longestSpell) return true;
    return (LocalStorageServices.getStringList(_daysKey(mode)) ?? const <String>[]).contains(key(d));
  }

  static bool isExcused(DateTime day) => has(DayMode.excused, day);
  static bool isTravel(DateTime day) => has(DayMode.travel, day);

  /// Turns [mode] on from [now]'s day, or off, keeping the days it covered.
  static Future<void> set(DayMode mode, bool on, {DateTime? now}) async {
    final today = _day(now ?? DateTime.now());
    final from = since(mode);
    if (on) {
      if (from == null || !isOn(mode, today)) {
        if (from != null) await _keep(mode, from, today);
        await LocalStorageServices.setString(_sinceKey(mode), key(today));
      }
    } else if (from != null) {
      await _keep(mode, from, today);
      await LocalStorageServices.setString(_sinceKey(mode), '');
    }
    changes.value++;
  }

  /// Saves the days from [from] to [today] (at most [longestSpell] of them).
  static Future<void> _keep(DayMode mode, DateTime from, DateTime today) async {
    final days = {...?LocalStorageServices.getStringList(_daysKey(mode))};
    for (var i = 0; i < longestSpell; i++) {
      final d = DateTime(from.year, from.month, from.day + i);
      if (d.isAfter(today)) break;
      days.add(key(d));
    }
    final cutoff = key(DateTime(today.year, today.month, today.day - keepDays));
    days.removeWhere((k) => k.compareTo(cutoff) < 0);
    await LocalStorageServices.setStringList(_daysKey(mode), days.toList()..sort());
  }
}
