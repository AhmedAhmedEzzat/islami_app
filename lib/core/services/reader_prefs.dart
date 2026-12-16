import 'package:flutter/foundation.dart';

import '../state/settings_state.dart';
import 'prayer_times_service.dart';
import 'shared_prefs_helper.dart';

/// The reader's own choices that only the Quran page uses: how bright the
/// page is, and whether it turns to night paper after Isha by itself.
///
/// Kept out of SettingsState so a brightness slider does not touch the
/// app-wide settings (and the notification schedule that follows them).
abstract final class ReaderPrefs {
  static const String brightnessKey = 'reader.brightness';
  static const String autoNightKey = 'reader.autoNightAfterIsha';
  static const String textTafsirKey = 'reader.textTafsir';

  static const double minBrightness = 0.4;

  /// Ticks on every change, so the page can redraw.
  static final ValueNotifier<int> changes = ValueNotifier(0);

  /// 1 is the page as printed; lower dims it, for reading in the dark.
  static double get brightness =>
      (LocalStorageServices.getDouble(brightnessKey) ?? 1.0).clamp(
        minBrightness,
        1.0,
      );

  static Future<void> setBrightness(double value) async {
    await LocalStorageServices.setDouble(
      brightnessKey,
      value.clamp(minBrightness, 1.0),
    );
    changes.value++;
  }

  static bool get autoNight =>
      LocalStorageServices.getBool(autoNightKey) ?? false;

  static Future<void> setAutoNight(bool on) async {
    await LocalStorageServices.setBool(autoNightKey, on);
    changes.value++;
  }

  /// Redraws the page, e.g. when Isha or Fajr comes while reading.
  static void refresh() => changes.value++;

  /// A short tafsir under every verse in the text view.
  static bool get textTafsir =>
      LocalStorageServices.getBool(textTafsirKey) ?? false;

  static Future<void> setTextTafsir(bool on) async {
    await LocalStorageServices.setBool(textTafsirKey, on);
    changes.value++;
  }

  /// Whether [now] falls between today's Isha and the next Fajr, by the
  /// reader's own prayer times.
  static bool isNight(SettingsState settings, DateTime now) {
    try {
      final prayers = PrayerTimesService.computeFor(
        coordinates: PrayerTimesService.currentLocation().coordinates,
        date: now,
        config: settings.prayerConfig,
      ).prayers;
      final fajr = prayers.firstWhere((p) => p.prayer == PrayerName.fajr);
      final isha = prayers.firstWhere((p) => p.prayer == PrayerName.isha);
      return now.isBefore(fajr.time) || !now.isBefore(isha.time);
    } catch (e) {
      debugPrint('Night paper not worked out: $e');
      return false;
    }
  }
}
