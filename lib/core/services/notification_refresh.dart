import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:workmanager/workmanager.dart';

import '../constants/muezzins.dart';
import '../state/settings_cubit.dart';
import '../state/settings_state.dart';
import 'adhan_sounds.dart';
import 'khatma.dart';
import 'latest_only.dart';
import 'prayer_notification_service.dart';
import 'prayer_widget.dart';
import 'shared_prefs_helper.dart';

/// Keeps the notification schedule topped up.
///
/// [PrayerNotificationService] schedules [PrayerNotificationService.daysAhead]
/// days at a time, so without this the adhan would stop two weeks after the
/// app was last opened. A background task every 12 hours rebuilds the
/// schedule from the saved settings, the same way opening the app does.
abstract final class NotificationRefresh {
  static const String _taskName = 'refresh-prayer-notifications';

  /// Rebuilds the schedule from [state]. The one place that turns settings
  /// into a [PrayerNotificationService.reschedule] call, so the app and the
  /// background task can never disagree about what to schedule.
  ///
  /// A rebuild is hundreds of calls to the platform and takes a second or
  /// more, and several can be asked for in that time: the launch top-up, then
  /// each switch flipped in Settings. They take turns, newest only. Run
  /// together, one that began while notifications were on would carry on
  /// scheduling after the next had cleared them, so alerts kept coming after
  /// being turned off, or at times since changed.
  static Future<void> reschedule(SettingsState state, Locale locale) =>
      _queue.run((superseded) => _reschedule(state, locale, superseded));

  static final LatestOnly _queue = LatestOnly();

  static Future<void> _reschedule(SettingsState state, Locale locale, bool Function() superseded) async {
    // The widget shows the times whether or not notifications are on.
    await PrayerWidget.update(config: state.prayerConfig, locale: locale);
    if (superseded()) return;
    return PrayerNotificationService.reschedule(
      superseded: superseded,
      enabled: state.prayerNotifications,
      locale: locale,
      config: state.prayerConfig,
      prayers: state.notifiedPrayers,
      reminderMinutes: state.reminderMinutes,
      fridayKahf: state.fridayKahf,
      fasting: state.fastingAlerts,
      hijriOffset: state.hijriOffset,
      sound: state.prayerSound,
      muezzin: await playableMuezzin(state),
      adhkar: state.adhkarReminders,
      // Only while a khatma is under way.
      khatma: state.khatmaReminders && Khatma.isActive,
      sunnah: state.sunnahAlerts,
      dhikrHours: state.dhikrHours,
      dailyHadith: state.dailyHadith,
      dailyLimit: state.dailyReminderLimit,
      pausedDay: state.remindersPausedOn,
      // A Ramadan khatma set up early waits for the 1st of Ramadan.
      khatmaFrom: Khatma.notifier.value?.start,
    );
  }

  /// The muezzin to schedule with: the user's own recording only while the
  /// file is still on the phone, since a deleted one would sound like any
  /// other notification. A missing Fajr recording falls back to their main
  /// one, and a missing main one to the default adhan.
  static Future<Muezzin> playableMuezzin(SettingsState state) async {
    final muezzin = state.muezzin;
    if (!muezzin.isCustom) return muezzin;
    if (!await AdhanSounds.exists(muezzin.uri!)) return Muezzins.standard;
    final fajr = muezzin.fajrUri;
    if (fajr != null && !await AdhanSounds.exists(fajr)) {
      return Muezzin(
        id: muezzin.id,
        nameEn: muezzin.nameEn,
        nameAr: muezzin.nameAr,
        sound: muezzin.sound,
        uri: muezzin.uri,
        downloaded: muezzin.downloaded,
      );
    }
    return muezzin;
  }

  /// Registers the background task. Call once from `main()`; registering again
  /// keeps the existing task rather than restarting its clock.
  ///
  /// Android only: iOS needs a BGTaskScheduler identifier in Info.plist and
  /// AppDelegate set-up before a periodic task can be registered.
  static Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await Workmanager().initialize(notificationRefreshDispatcher);
      await Workmanager().registerPeriodicTask(
        _taskName,
        _taskName,
        // Android runs it at most this often, and later when the phone is
        // dozing, which is fine with two weeks of slack.
        frequency: const Duration(hours: 12),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } catch (e) {
      debugPrint('Background refresh not registered: $e');
    }
  }
}

/// Runs in a background isolate, with none of the app's state, so it loads
/// everything it needs from storage.
@pragma('vm:entry-point')
void notificationRefreshDispatcher() {
  Workmanager().executeTask((task, _) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      await LocalStorageServices.init();
      await initializeDateFormatting();
      final state = (SettingsCubit()..load()).state;
      await NotificationRefresh.reschedule(
        state,
        state.locale ?? PlatformDispatcher.instance.locale,
      );
      return true;
    } catch (e) {
      debugPrint('Background refresh failed: $e');
      // Asks WorkManager to retry with backoff.
      return false;
    }
  });
}
