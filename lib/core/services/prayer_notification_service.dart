import 'dart:ui';

import 'package:adhan/adhan.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../l10n/gen/app_localizations.dart';
import '../../models/hadeth_data_model.dart';
import '../constants/dhikr_reminders.dart';
import 'hadeth_service.dart';
import '../constants/muezzins.dart';
import 'islamic_calendar.dart';
import 'prayer_config.dart';
import 'prayer_times_service.dart';

enum AlertKind {
  prayer,
  reminder,
  kahf,

  /// The evening before a Monday or Thursday.
  mondayThursday,

  /// The evening before the 13th, the first of the White Days.
  whiteDays,

  /// The evening before the Day of Arafah.
  arafah,

  /// The evening before Ashura.
  ashura,

  /// Suhoor, half an hour before Imsak, on each day of Ramadan.
  suhoor,

  /// Iftar, at Maghrib, on each day of Ramadan.
  iftar,

  /// Morning adhkar, [adhkarAfterPrayer] after Fajr.
  morningAdhkar,

  /// Evening adhkar, [adhkarAfterPrayer] after Asr.
  eveningAdhkar,

  /// The day's khatma portion, [khatmaAfterIsha] after Isha.
  khatma,

  /// Duha, halfway between sunrise and Dhuhr.
  duha,

  /// Night prayer, when the last third of the night begins.
  qiyam,

  /// Friday, [jumuahBeforeDhuhr] before Dhuhr.
  jumuah,

  /// A short dhikr, every few hours between sunrise and Isha.
  dhikr,

  /// The hadith of the day, at [PrayerNotificationService.dailyHadithHour].
  dailyHadith,

  /// Each of Ramadan's last ten nights, [lastTenAfterIsha] after Isha; the
  /// odd ones mention Laylat al-Qadr.
  lastTenNights,
}

/// Optional reminders of sunnah acts, each with its own switch.
enum SunnahAlert { duha, qiyam, jumuah, lastTenNights }

/// The fasting reminders a user can turn on, each with its own switch.
enum FastingAlert { mondayThursday, whiteDays, ramadan, arafahAshura }

/// What a prayer-time notification sounds like. Reminders, Al-Kahf and the
/// fasting alerts always use the phone's notification sound.
enum PrayerSound {
  /// The full adhan, with its own recording for Fajr.
  adhan,

  /// The phone's usual notification sound.
  standard,

  /// No sound; the notification still appears.
  silent,
}

/// One notification the schedule will post.
@immutable
class ScheduledAlert {
  const ScheduledAlert(this.id, this.kind, this.prayer, this.time);

  final int id;
  final AlertKind kind;

  /// Null for everything but the prayer alerts and their reminders.
  final PrayerName? prayer;
  final DateTime time;
}

/// What happened when notifications were turned on.
enum NotificationPermission { granted, grantedInexact, denied }

/// A tapped notification: what it was about and, for the hadith of the day,
/// which day's hadith it showed.
@immutable
class NotificationTap {
  const NotificationTap(this.kind, [this.day]);

  final AlertKind kind;
  final DateTime? day;

  /// What [alert] carries to its tap: its kind's name and, for the hadith of
  /// the day, the date, as in `dailyHadith@2026-11-20`.
  static String payloadFor(ScheduledAlert alert) {
    if (alert.kind != AlertKind.dailyHadith) return alert.kind.name;
    final t = alert.time;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${alert.kind.name}@${t.year.toString().padLeft(4, '0')}-${two(t.month)}-${two(t.day)}';
  }

  /// [payloadFor] read back; null for anything else. A payload from before
  /// the date was added is just the kind.
  static NotificationTap? parse(String? payload) {
    if (payload == null) return null;
    final at = payload.indexOf('@');
    final name = at < 0 ? payload : payload.substring(0, at);
    final kind = AlertKind.values.where((k) => k.name == name).firstOrNull;
    if (kind == null) return null;
    return NotificationTap(kind, at < 0 ? null : DateTime.tryParse(payload.substring(at + 1)));
  }

  @override
  bool operator ==(Object other) => other is NotificationTap && other.kind == kind && other.day == day;

  @override
  int get hashCode => Object.hash(kind, day);
}


/// Schedules a notification at each of the five daily prayers.
///
/// Prayer times move by a minute or so every day, so a single repeating
/// notification would drift. Instead each prayer for the next [daysAhead]
/// days is scheduled individually, and the whole set is rebuilt every time
/// the app opens or a setting that affects the times changes.
abstract final class PrayerNotificationService {
  static const int daysAhead = 14;

  /// Android fixes a channel's sound when the channel is first created, so
  /// each sound gets a channel of its own. Renaming a recording means a new
  /// channel id, or phones that already have the channel keep the old sound.
  static const String standardChannel = 'prayer_times';
  static final String adhanChannel = Muezzins.standard.channel;
  static final String fajrAdhanChannel = Muezzins.standard.fajrChannel;
  static const String silentChannel = 'prayer_silent';
  static const String dhikrChannel = 'dhikr';

  /// The id of the Stop button on an adhan notification.
  static const String stopAction = 'stop_adhan';


  /// Notification ids are `_idBase + day * 10 + prayer`, so the prayer set can
  /// be cancelled without touching any other notification the app posts.
  static const int _idBase = 1000;

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialised = false;

  /// Sunrise is not a prayer, so it gets no notification.
  static const List<PrayerName> notifiedPrayers = [
    PrayerName.fajr,
    PrayerName.dhuhr,
    PrayerName.asr,
    PrayerName.maghrib,
    PrayerName.isha,
  ];

  static Future<void> init() async {
    if (_initialised || kIsWeb) return;
    tz_data.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (e) {
      // Leaves tz.local as UTC. Times are still converted from the device's
      // local DateTime, so they stay correct; only DST edge cases suffer.
      debugPrint('Could not resolve local time zone: $e');
    }

    await _plugin.initialize(
      onDidReceiveNotificationResponse: _onTap,
      settings: const InitializationSettings(
        // White mark on transparent: status-bar icons are drawn as a mask.
        android: AndroidInitializationSettings('@drawable/ic_launcher_monochrome'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _initialised = true;

    // Opened by tapping one of ours: the layout takes it from here.
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch != null && launch.didNotificationLaunchApp) {
      final response = launch.notificationResponse;
      if (response != null) _onTap(response);
    }
  }

  /// The notification the user tapped, until the layout opens the screen
  /// that goes with it and clears it. [NotificationTap.day] is the date a
  /// hadith of the day was for, so a tap the next morning still opens the
  /// hadith the notification showed.
  static final ValueNotifier<NotificationTap?> tapped = ValueNotifier(null);

  static void _onTap(NotificationResponse response) {
    // The Stop button only silences the adhan.
    if (response.actionId != null) return;
    tapped.value = NotificationTap.parse(response.payload);
  }

  static AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Asks for what the notifications need. Only call this from a user action:
  /// Android 13+ may silently refuse a permission prompt nobody asked for.
  static Future<NotificationPermission> requestPermissions() async {
    await init();

    final android = _android;
    if (android != null) {
      final allowed = await android.requestNotificationsPermission() ?? false;
      if (!allowed) return NotificationPermission.denied;

      // Android 14 does not grant exact alarms by default; this opens the
      // system screen where the user can allow them.
      if (!(await android.canScheduleExactNotifications() ?? false)) {
        await android.requestExactAlarmsPermission();
      }
      return (await android.canScheduleExactNotifications() ?? false)
          ? NotificationPermission.granted
          : NotificationPermission.grantedInexact;
    }

    final ios = _plugin.resolvePlatformSpecificImplementation<
      IOSFlutterLocalNotificationsPlugin
    >();
    final allowed =
        await ios?.requestPermissions(alert: true, sound: true) ?? false;
    return allowed ? NotificationPermission.granted : NotificationPermission.denied;
  }

  /// Ids are partitioned by kind, so each alert replaces the one before it in
  /// its slot and none collides with another kind:
  ///   prayers   1000 + day * 10 + prayer
  ///   reminders 2000 + day * 10 + prayer
  ///   Al-Kahf   3000 + day
  ///   fasting   4000 + day * 10 + slot (0 the evening before, 1 suhoor, 2 iftar)
  ///   adhkar    5000 + day * 10 + slot (0 morning, 1 evening)
  ///   khatma    6000 + day
  ///   sunnah    7000 + day * 10 + slot (0 duha, 1 qiyam, 2 jumuah,
  ///             3 the qiyam of the night already under way, on day 0)
  ///   dhikr     8000 + day * 20 + slot
  ///   hadith    9000 + day
  ///   the last ten nights of Ramadan 10000 + day
  static const int _reminderBase = 2000;
  static const int _kahfBase = 3000;
  static const int _fastingBase = 4000;
  static const int _adhkarBase = 5000;
  static const int _khatmaBase = 6000;
  static const int _sunnahBase = 7000;
  static const int _dhikrBase = 8000;
  static const int _dhikrSlots = 20;
  static const int _hadithBase = 9000;
  static const int _lastTenBase = 10000;

  /// The last-ten-nights reminder comes after Isha, once the khatma's has.
  static const Duration lastTenAfterIsha = Duration(hours: 1);

  /// The hadith of the day arrives late in the morning, clear of Fajr and
  /// well before Dhuhr in most places and seasons.
  static const int dailyHadithHour = 11;

  /// Dhikr reminders start this long after sunrise, and none comes this close
  /// to a prayer, so they never talk over the adhan.
  static const Duration dhikrAfterSunrise = Duration(hours: 1);
  static const Duration dhikrClearOfPrayer = Duration(minutes: 15);

  /// Which dhikr a reminder shows, from its id, so the text varies through
  /// the day and from one day to the next.
  static (String, String) dhikrFor(int id) =>
      DhikrReminders.all[(id - _dhikrBase) % DhikrReminders.all.length];

  /// What the notification says for [hadeth]: its text in the reader's
  /// language, without the title, which is a number. Null when there is none.
  static String? hadithBody(HadethDataModel? hadeth, {required bool arabic}) {
    if (hadeth == null) return null;
    final text = arabic ? hadeth.content.join('\n') : (hadeth.english ?? hadeth.content.join('\n'));
    return text.trim().isEmpty ? null : text.trim();
  }

  /// The Friday reminder comes this long before Dhuhr, in time to prepare
  /// and go early.
  static const Duration jumuahBeforeDhuhr = Duration(hours: 1);

  /// The khatma reminder comes this long after Isha, when the day's work is
  /// usually done.
  static const Duration khatmaAfterIsha = Duration(minutes: 30);

  /// The adhkar reminders come this long after Fajr and Asr: the time for the
  /// morning adhkar runs from Fajr to sunrise, the evening's from Asr to
  /// Maghrib.
  static const Duration adhkarAfterPrayer = Duration(minutes: 30);

  /// When the evening-before reminders arrive, after Isha in most places.
  static const int eveningHour = 21;

  /// Imsak is ten minutes before Fajr, as on the Home screen's Ramadan card;
  /// suhoor is called half an hour before that.
  static const Duration imsakBeforeFajr = Duration(minutes: 10);
  static const Duration suhoorBeforeImsak = Duration(minutes: 30);

  /// Cancels every notification this service scheduled and has yet to post.
  ///
  /// One already on screen stays there, adhan and all, until the user clears
  /// it. Cancelling id by id used to take it away too, so opening the app, or
  /// the twice-daily background refresh, wiped the hadith or the fasting
  /// reminder before it was read. This service is the only one in the app
  /// that schedules, so every pending notification is its own, and one call
  /// does what some six hundred did, each of which made the plugin load and
  /// rewrite its whole saved list.
  static Future<void> cancelAll() async {
    await init();
    await _plugin.cancelAllPendingNotifications();
  }

  /// Everything to schedule from [now] for [daysAhead] days, in time order.
  ///
  /// Pure, so the scheduling rules can be tested without the plugin.
  static List<ScheduledAlert> plan({
    required Coordinates coordinates,
    required DateTime now,
    PrayerConfig config = const PrayerConfig(),
    Set<PrayerName> prayers = const {
      PrayerName.fajr,
      PrayerName.dhuhr,
      PrayerName.asr,
      PrayerName.maghrib,
      PrayerName.isha,
    },
    int reminderMinutes = 0,
    bool fridayKahf = false,
    Set<FastingAlert> fasting = const {},
    int hijriOffset = 0,
    bool adhkar = false,
    bool khatma = false,
    Set<SunnahAlert> sunnah = const {},
    int dhikrHours = 0,
    bool dailyHadith = false,
    int dailyLimit = 0,
    DateTime? pausedDay,
    DateTime? khatmaFrom,
  }) {
    final result = <ScheduledAlert>[];
    final today = DateTime(now.year, now.month, now.day);
    // The whole of today is planned first, so the daily limit picks the same
    // reminders whatever the hour the schedule is rebuilt; what has already
    // passed is dropped at the end.
    final from = today.subtract(const Duration(microseconds: 1));

    for (var day = 0; day < daysAhead; day++) {
      // By calendar date, not 24-hour steps, which a 23- or 25-hour day (a
      // clock change) would turn into a repeated or skipped date.
      final date = DateTime(today.year, today.month, today.day + day);
      final times = PrayerTimesService.computeFor(
        coordinates: coordinates,
        date: date,
        config: config,
      );
      for (var p = 0; p < notifiedPrayers.length; p++) {
        final prayer = notifiedPrayers[p];
        if (!prayers.contains(prayer)) continue;
        final time = times.entry(prayer).time;

        if (time.isAfter(from)) {
          result.add(ScheduledAlert(_idBase + day * 10 + p, AlertKind.prayer, prayer, time));
        }
        if (reminderMinutes > 0) {
          final early = time.subtract(Duration(minutes: reminderMinutes));
          if (early.isAfter(from)) {
            result.add(
              ScheduledAlert(_reminderBase + day * 10 + p, AlertKind.reminder, prayer, early),
            );
          }
        }
      }

      if (fridayKahf && date.weekday == DateTime.friday) {
        final morning = DateTime(date.year, date.month, date.day, 10);
        if (morning.isAfter(from)) {
          result.add(ScheduledAlert(_kahfBase + day, AlertKind.kahf, null, morning));
        }
      }

      final eveKind = _fastTomorrow(date, fasting, hijriOffset);
      if (eveKind != null) {
        final evening = DateTime(date.year, date.month, date.day, eveningHour);
        if (evening.isAfter(from)) {
          result.add(ScheduledAlert(_fastingBase + day * 10, eveKind, null, evening));
        }
      }

      if (adhkar) {
        for (final (slot, prayer, kind) in [
          (0, PrayerName.fajr, AlertKind.morningAdhkar),
          (1, PrayerName.asr, AlertKind.eveningAdhkar),
        ]) {
          final time = times.entry(prayer).time.add(adhkarAfterPrayer);
          if (time.isAfter(from)) {
            result.add(ScheduledAlert(_adhkarBase + day * 10 + slot, kind, null, time));
          }
        }
      }

      void addSunnah(int slot, AlertKind kind, DateTime time) {
        if (time.isAfter(from)) result.add(ScheduledAlert(_sunnahBase + day * 10 + slot, kind, null, time));
      }
      if (sunnah.contains(SunnahAlert.duha)) {
        final sunrise = times.entry(PrayerName.sunrise).time;
        final dhuhr = times.entry(PrayerName.dhuhr).time;
        addSunnah(0, AlertKind.duha, sunrise.add(dhuhr.difference(sunrise) ~/ 2));
      }
      if (sunnah.contains(SunnahAlert.qiyam)) {
        addSunnah(1, AlertKind.qiyam, lastThirdOfNight(times.entry(PrayerName.maghrib).time, coordinates, config));
        // After midnight, tonight's last third belongs to the night that began
        // at yesterday's Maghrib; rebuilding the schedule then must keep it.
        if (day == 0) {
          final yesterday = PrayerTimesService.computeFor(
            coordinates: coordinates,
            date: DateTime(today.year, today.month, today.day - 1),
            config: config,
          );
          addSunnah(3, AlertKind.qiyam, lastThirdOfNight(yesterday.entry(PrayerName.maghrib).time, coordinates, config));
        }
      }
      if (sunnah.contains(SunnahAlert.jumuah) && date.weekday == DateTime.friday) {
        addSunnah(2, AlertKind.jumuah, times.entry(PrayerName.dhuhr).time.subtract(jumuahBeforeDhuhr));
      }

      if (dhikrHours > 0) {
        final isha = times.entry(PrayerName.isha).time;
        final prayerTimes = [for (final e in times.prayers) e.time];
        var time = times.entry(PrayerName.sunrise).time.add(dhikrAfterSunrise);
        for (var slot = 0; slot < _dhikrSlots && time.isBefore(isha); slot++) {
          final clear = prayerTimes.every((p) => p.difference(time).abs() >= dhikrClearOfPrayer);
          if (clear && time.isAfter(from)) {
            result.add(ScheduledAlert(_dhikrBase + day * _dhikrSlots + slot, AlertKind.dhikr, null, time));
          }
          time = time.add(Duration(hours: dhikrHours));
        }
      }

      if (dailyHadith) {
        final time = DateTime(date.year, date.month, date.day, dailyHadithHour);
        if (time.isAfter(from)) {
          result.add(ScheduledAlert(_hadithBase + day, AlertKind.dailyHadith, null, time));
        }
      }

      // A khatma set up before Ramadan has nothing to remind of until it starts.
      if (khatma && (khatmaFrom == null || !date.isBefore(khatmaFrom))) {
        final time = times.entry(PrayerName.isha).time.add(khatmaAfterIsha);
        if (time.isAfter(from)) {
          result.add(ScheduledAlert(_khatmaBase + day, AlertKind.khatma, null, time));
        }
      }

      if (sunnah.contains(SunnahAlert.lastTenNights) &&
          IslamicCalendar.lastTenNight(date, offset: hijriOffset) != null) {
        final time = times.entry(PrayerName.isha).time.add(lastTenAfterIsha);
        if (time.isAfter(from)) {
          result.add(ScheduledAlert(_lastTenBase + day, AlertKind.lastTenNights, null, time));
        }
      }

      if (fasting.contains(FastingAlert.ramadan) &&
          IslamicCalendar.ramadanDay(date, offset: hijriOffset) != null) {
        final suhoor = times.entry(PrayerName.fajr).time.subtract(imsakBeforeFajr + suhoorBeforeImsak);
        final iftar = times.entry(PrayerName.maghrib).time;
        if (suhoor.isAfter(from)) {
          result.add(ScheduledAlert(_fastingBase + day * 10 + 1, AlertKind.suhoor, null, suhoor));
        }
        if (iftar.isAfter(from)) {
          result.add(ScheduledAlert(_fastingBase + day * 10 + 2, AlertKind.iftar, null, iftar));
        }
      }
    }

    result.sort((a, b) => a.time.compareTo(b.time));
    final kept = withinBudget(result, dailyLimit: dailyLimit, pausedDay: pausedDay);
    // Nothing in the past: Android fires those immediately.
    return [for (final a in kept) if (a.time.isAfter(now)) a];
  }

  /// The reminders that can be paused for a day or capped. The adhan, the
  /// heads-up before it and the fasting alerts are never touched.
  static const Set<AlertKind> optionalKinds = {
    AlertKind.lastTenNights,
    AlertKind.jumuah,
    AlertKind.kahf,
    AlertKind.morningAdhkar,
    AlertKind.eveningAdhkar,
    AlertKind.khatma,
    AlertKind.dailyHadith,
    AlertKind.duha,
    AlertKind.qiyam,
    AlertKind.dhikr,
  };

  /// Which optional reminders a day keeps when there are more than the
  /// limit: the weekly ones first, the frequent dhikr last.
  static const List<AlertKind> _keepFirst = [
    AlertKind.lastTenNights,
    AlertKind.jumuah,
    AlertKind.kahf,
    AlertKind.morningAdhkar,
    AlertKind.eveningAdhkar,
    AlertKind.khatma,
    AlertKind.dailyHadith,
    AlertKind.duha,
    AlertKind.qiyam,
    AlertKind.dhikr,
  ];

  /// The choices for the daily limit; 0 is no limit.
  static const List<int> dailyLimitChoices = [0, 3, 5, 8];

  /// [alerts] with no optional reminder on [pausedDay], and at most
  /// [dailyLimit] of them on any other day (0: no limit). Keeps time order.
  static List<ScheduledAlert> withinBudget(
    List<ScheduledAlert> alerts, {
    int dailyLimit = 0,
    DateTime? pausedDay,
  }) {
    if (dailyLimit <= 0 && pausedDay == null) return alerts;
    DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);
    final paused = pausedDay == null ? null : dayOf(pausedDay);
    final byDay = <DateTime, List<ScheduledAlert>>{};
    for (final a in alerts) {
      if (optionalKinds.contains(a.kind)) byDay.putIfAbsent(dayOf(a.time), () => []).add(a);
    }
    final dropped = <int>{};
    byDay.forEach((day, list) {
      if (day == paused) {
        dropped.addAll(list.map((a) => a.id));
        return;
      }
      if (dailyLimit <= 0 || list.length <= dailyLimit) return;
      final ranked = [...list]
        ..sort((a, b) {
          final byKind = _keepFirst.indexOf(a.kind).compareTo(_keepFirst.indexOf(b.kind));
          return byKind != 0 ? byKind : a.time.compareTo(b.time);
        });
      dropped.addAll(ranked.skip(dailyLimit).map((a) => a.id));
    });
    return [for (final a in alerts) if (!dropped.contains(a.id)) a];
  }

  /// How many optional reminders fall on [day] in [alerts].
  static int optionalOn(List<ScheduledAlert> alerts, DateTime day) => alerts
      .where(
        (a) =>
            optionalKinds.contains(a.kind) &&
            a.time.year == day.year &&
            a.time.month == day.month &&
            a.time.day == day.day,
      )
      .length;

  /// When the last third of the night after [maghrib] begins: the night runs
  /// from Maghrib to the next Fajr.
  static DateTime lastThirdOfNight(DateTime maghrib, Coordinates coordinates, PrayerConfig config) {
    final next = DateTime(maghrib.year, maghrib.month, maghrib.day + 1);
    final fajr = PrayerTimesService.computeFor(coordinates: coordinates, date: next, config: config)
        .entry(PrayerName.fajr)
        .time;
    return fajr.subtract(fajr.difference(maghrib) ~/ 3);
  }

  /// The channel [kind] posts on. Only the prayer alert itself follows
  /// [sound]; everything else is a plain notification.
  static String channelFor(
    AlertKind kind,
    PrayerName? prayer,
    PrayerSound sound, [
    Muezzin muezzin = Muezzins.standard,
  ]) => channelsFor(kind, prayer, sound, muezzin).first;

  /// [channelFor] and then what to fall back to, in order, when a recording
  /// is missing: the muezzin's own adhan for Fajr, then the default adhan,
  /// and finally the phone's notification sound.
  /// Kinds that carry a few lines to read, on the quieter dhikr channel and
  /// unfolded to show them all.
  static const Set<AlertKind> _quiet = {AlertKind.dhikr, AlertKind.dailyHadith, AlertKind.lastTenNights};

  static List<String> channelsFor(
    AlertKind kind,
    PrayerName? prayer,
    PrayerSound sound, [
    Muezzin muezzin = Muezzins.standard,
  ]) {
    if (_quiet.contains(kind)) return [dhikrChannel];
    if (kind != AlertKind.prayer) return [standardChannel];
    return switch (sound) {
      PrayerSound.adhan => [
        ...{
          if (prayer == PrayerName.fajr) muezzin.fajrChannel,
          muezzin.channel,
          if (prayer == PrayerName.fajr) fajrAdhanChannel,
          adhanChannel,
        },
        standardChannel,
      ],
      PrayerSound.standard => [standardChannel],
      PrayerSound.silent => [silentChannel],
    };
  }

  /// What to remind about on the evening of [eve], for the fast the next day:
  /// at most one reminder an evening, the rarer occasion first.
  ///
  /// Nothing before a day on which fasting is forbidden (the two Eids and the
  /// days of Tashreeq, 11th-13th Dhul-Hijjah), so the 13th of Dhul-Hijjah is
  /// not called a White Day. Nothing for Mondays, Thursdays or White Days in
  /// Ramadan, which is fasted anyway.
  static AlertKind? _fastTomorrow(DateTime eve, Set<FastingAlert> fasting, int hijriOffset) {
    if (fasting.isEmpty) return null;
    final tomorrow = DateTime(eve.year, eve.month, eve.day + 1);
    final h = IslamicCalendar.of(tomorrow, offset: hijriOffset);
    final forbidden = (h.hMonth == 10 && h.hDay == 1) || (h.hMonth == 12 && h.hDay >= 10 && h.hDay <= 13);
    if (forbidden || h.hMonth == 9) return null;

    if (fasting.contains(FastingAlert.arafahAshura)) {
      if (h.hMonth == 12 && h.hDay == 9) return AlertKind.arafah;
      if (h.hMonth == 1 && h.hDay == 10) return AlertKind.ashura;
    }
    if (fasting.contains(FastingAlert.whiteDays) && h.hDay == 13) {
      return AlertKind.whiteDays;
    }
    if (fasting.contains(FastingAlert.mondayThursday) &&
        (tomorrow.weekday == DateTime.monday || tomorrow.weekday == DateTime.thursday)) {
      return AlertKind.mondayThursday;
    }
    return null;
  }

  /// Rebuilds the full schedule. Safe to call often, but not twice at once:
  /// go through [NotificationRefresh.reschedule], which takes turns.
  /// [superseded] turns true when a newer rebuild is waiting.
  static Future<void> reschedule({
    required bool enabled,
    required Locale locale,
    PrayerConfig config = const PrayerConfig(),
    Set<PrayerName>? prayers,
    int reminderMinutes = 0,
    bool fridayKahf = false,
    Set<FastingAlert> fasting = const {},
    int hijriOffset = 0,
    PrayerSound sound = PrayerSound.adhan,
    Muezzin muezzin = Muezzins.standard,
    bool adhkar = false,
    bool khatma = false,
    Set<SunnahAlert> sunnah = const {},
    int dhikrHours = 0,
    bool dailyHadith = false,
    int dailyLimit = 0,
    DateTime? pausedDay,
    DateTime? khatmaFrom,
    bool Function()? superseded,
  }) async {
    if (kIsWeb) return;
    // A newer rebuild is waiting and starts by clearing everything, so
    // whatever this one went on to schedule would only be thrown away.
    bool overtaken() => superseded?.call() ?? false;
    await init();
    await cancelAll();
    if (!enabled || overtaken()) return;

    final coordinates = PrayerTimesService.currentLocation().coordinates;
    final l10n = _l10n(locale);

    final exact = await _android?.canScheduleExactNotifications() ?? true;
    final details = _channels(l10n, muezzin);
    await _dropOldCustomChannels(muezzin);

    final alerts = plan(
      coordinates: coordinates,
      now: DateTime.now(),
      config: config,
      prayers: prayers ?? notifiedPrayers.toSet(),
      reminderMinutes: reminderMinutes,
      fridayKahf: fridayKahf,
      fasting: fasting,
      hijriOffset: hijriOffset,
      adhkar: adhkar,
      khatma: khatma,
      sunnah: sunnah,
      dhikrHours: dhikrHours,
      dailyHadith: dailyHadith,
      dailyLimit: dailyLimit,
      pausedDay: pausedDay,
      khatmaFrom: khatmaFrom,
    );
    // Each day's notification carries that day's hadith, the one Home shows.
    final ahadeth = dailyHadith ? await HadethService.loadAll() : const <HadethDataModel>[];

    final missingSounds = <String>{};
    for (final alert in alerts) {
      if (overtaken()) return;
      final name = alert.prayer == null ? '' : _label(l10n, alert.prayer!);
      final (title, body) = switch (alert.kind) {
        AlertKind.prayer => (
          l10n.prayerNotificationTitle(name),
          l10n.prayerNotificationBody(name),
        ),
        AlertKind.reminder => (
          l10n.reminderTitle(name),
          l10n.reminderBody(reminderMinutes, name),
        ),
        AlertKind.kahf => (l10n.kahfTitle, l10n.kahfBody),
        AlertKind.mondayThursday => (
          l10n.fastMondayThursdayTitle,
          DateTime(alert.time.year, alert.time.month, alert.time.day + 1).weekday == DateTime.monday
              ? l10n.fastMondayBody
              : l10n.fastThursdayBody,
        ),
        AlertKind.whiteDays => (l10n.fastWhiteDaysTitle, l10n.fastWhiteDaysBody),
        AlertKind.arafah => (l10n.fastArafahTitle, l10n.fastArafahBody),
        AlertKind.ashura => (l10n.fastAshuraTitle, l10n.fastAshuraBody),
        AlertKind.suhoor => (l10n.suhoorTitle, l10n.suhoorBody),
        AlertKind.iftar => (l10n.iftarNotificationTitle, l10n.iftarNotificationBody),
        AlertKind.morningAdhkar => (l10n.morningAdhkarTitle, l10n.morningAdhkarBody),
        AlertKind.eveningAdhkar => (l10n.eveningAdhkarTitle, l10n.eveningAdhkarBody),
        AlertKind.khatma => (l10n.khatmaReminderTitle, l10n.khatmaReminderBody),
        AlertKind.duha => (l10n.duhaTitle, l10n.duhaBody),
        AlertKind.qiyam => (l10n.qiyamTitle, l10n.qiyamBody),
        AlertKind.jumuah => (l10n.jumuahTitle, l10n.jumuahBody),
        AlertKind.dhikr => (
          l10n.dhikrTitle,
          l10n.localeName == 'ar' ? dhikrFor(alert.id).$1 : '${dhikrFor(alert.id).$1}\n${dhikrFor(alert.id).$2}',
        ),
        AlertKind.lastTenNights => _lastTenText(l10n, alert.time, hijriOffset),
        AlertKind.dailyHadith => (
          l10n.hadethOfTheDay,
          hadithBody(HadethService.ofDay(ahadeth, alert.time), arabic: l10n.localeName == 'ar') ??
              l10n.dailyHadithBody,
        ),
      };
      Future<void> schedule(String channel) => _plugin.zonedSchedule(
        id: alert.id,
        scheduledDate: tz.TZDateTime.from(alert.time, tz.local),
        // A dhikr runs to several lines, so it unfolds to show them all.
        notificationDetails: _quiet.contains(alert.kind)
            ? _dhikrDetails(l10n, body)
            : details[channel]!,
        // Exact when the user has allowed it; otherwise Android batches the
        // alarm and it can arrive several minutes late.
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
        payload: NotificationTap.payloadFor(alert),
      );

      await _postWithFallback(
        channelsFor(alert.kind, alert.prayer, sound, muezzin),
        missingSounds,
        schedule,
      );
    }
  }

  /// Posts on the first of [channels] whose recording exists. A missing one
  /// is remembered in [missing], so the rest of the schedule skips it, rather
  /// than losing this alert and every one after it.
  static Future<void> _postWithFallback(
    List<String> channels,
    Set<String> missing,
    Future<void> Function(String channel) post,
  ) async {
    for (final channel in channels) {
      if (missing.contains(channel)) continue;
      try {
        return await post(channel);
      } on PlatformException catch (e) {
        if (e.code != 'invalid_sound' || channel == channels.last) rethrow;
        debugPrint('No recording for $channel: ${e.message}');
        missing.add(channel);
      }
    }
  }

  /// Posts the prayer alert now, as it will sound at the next prayer, so the
  /// user can hear the adhan and check the phone lets it through.
  static Future<void> showTest({
    required Locale locale,
    PrayerSound sound = PrayerSound.adhan,
    Muezzin muezzin = Muezzins.standard,
  }) async {
    if (kIsWeb) return;
    await init();
    final l10n = _l10n(locale);
    final details = _channels(l10n, muezzin);
    final name = _label(l10n, PrayerName.dhuhr);
    Future<void> show(String channel) => _plugin.show(
      id: _testId,
      title: l10n.prayerNotificationTitle(name),
      body: l10n.testAdhanBody,
      notificationDetails: details[channel],
      payload: AlertKind.prayer.name,
    );
    await _postWithFallback(channelsFor(AlertKind.prayer, PrayerName.dhuhr, sound, muezzin), {}, show);
  }

  /// Outside every scheduled range, so a test never replaces a real alert.
  static const int _testId = 999;

  static AppLocalizations _l10n(Locale locale) => l10nFor(locale);

  /// The title and body for one of the last ten nights. The odd ones carry
  /// the du'a the Prophet ﷺ taught Aisha for Laylat al-Qadr (Tirmidhi 3513).
  static (String, String) _lastTenText(AppLocalizations l10n, DateTime time, int hijriOffset) {
    final night = IslamicCalendar.lastTenNight(time, offset: hijriOffset) ?? 21;
    return (
      l10n.lastTenTitle(night),
      night.isOdd ? l10n.lastTenOddBody : l10n.lastTenBody,
    );
  }

  /// The app's strings in [locale], or English if it has none.
  static AppLocalizations l10nFor(Locale locale) => lookupAppLocalizations(
    AppLocalizations.supportedLocales.any((l) => l.languageCode == locale.languageCode)
        ? Locale(locale.languageCode)
        : const Locale('en'),
  );

  /// Deletes the channels of recordings the user has since replaced or
  /// removed, so Settings > Notifications does not fill up with them.
  static Future<void> _dropOldCustomChannels(Muezzin current) async {
    try {
      for (final c in await _android?.getNotificationChannels() ?? const <AndroidNotificationChannel>[]) {
        if (c.id.startsWith(Muezzin.customChannelPrefix) &&
            !(current.isCustom && (c.id == current.channel || c.id == current.fajrChannel))) {
          await _android?.deleteNotificationChannel(channelId: c.id);
        }
      }
    } on PlatformException catch (e) {
      debugPrint('Old adhan channels not cleared: $e');
    }
  }

  static Map<String, NotificationDetails> _channels(AppLocalizations l10n, [Muezzin? muezzin]) => {
    standardChannel: _details(standardChannel, l10n.prayerChannelName, l10n.prayerChannelDescription),
    if (muezzin != null && muezzin.isCustom) ...{
      muezzin.channel: _details(
        muezzin.channel,
        [
          l10n.adhanChannelName,
          muezzin.downloaded && l10n.localeName == 'ar'
              ? muezzin.nameAr
              : (muezzin.nameEn.isEmpty ? l10n.customAdhanTitle : muezzin.nameEn),
        ].join(' · '),
        l10n.adhanChannelDescription,
        sound: UriAndroidNotificationSound(muezzin.uri!),
        stopLabel: l10n.stopAdhan,
      ),
      if (muezzin.fajrUri != null)
        muezzin.fajrChannel: _details(
          muezzin.fajrChannel,
          '${l10n.fajrAdhanChannelName} · ${muezzin.downloaded ? (l10n.localeName == 'ar' ? muezzin.nameAr : muezzin.nameEn) : l10n.customAdhanTitle}',
          l10n.adhanChannelDescription,
          sound: UriAndroidNotificationSound(muezzin.fajrUri!),
          stopLabel: l10n.stopAdhan,
        ),
    },
    for (final m in Muezzins.all) ...{
      m.channel: _details(
        m.channel,
        m == Muezzins.standard ? l10n.adhanChannelName : '${l10n.adhanChannelName} · ${l10n.localeName == 'ar' ? m.nameAr : m.nameEn}',
        l10n.adhanChannelDescription,
        sound: RawResourceAndroidNotificationSound(m.sound),
        stopLabel: l10n.stopAdhan,
      ),
      m.fajrChannel: _details(
        m.fajrChannel,
        m == Muezzins.standard ? l10n.fajrAdhanChannelName : '${l10n.fajrAdhanChannelName} · ${l10n.localeName == 'ar' ? m.nameAr : m.nameEn}',
        l10n.adhanChannelDescription,
        sound: RawResourceAndroidNotificationSound(m.fajrSound),
        stopLabel: l10n.stopAdhan,
      ),
    },
    silentChannel: _details(
      silentChannel,
      l10n.silentChannelName,
      l10n.prayerChannelDescription,
      playSound: false,
    ),
  };

  static NotificationDetails _dhikrDetails(AppLocalizations l10n, String body) => _details(
    dhikrChannel,
    l10n.dhikrChannelName,
    l10n.dhikrChannelDescription,
    importance: Importance.defaultImportance,
    bigText: body,
  );

  static NotificationDetails _details(
    String channel,
    String name,
    String description, {
    AndroidNotificationSound? sound,
    bool playSound = true,
    String? stopLabel,
    Importance importance = Importance.high,
    String? bigText,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channel,
        name,
        channelDescription: description,
        importance: importance,
        priority: importance == Importance.high ? Priority.high : Priority.defaultPriority,
        styleInformation: bigText == null ? null : BigTextStyleInformation(bigText),
        category: AndroidNotificationCategory.reminder,
        playSound: playSound,
        sound: sound,
        // Dismissing the notification is what stops its sound, so Stop just
        // cancels it, without opening the app.
        actions: [
          if (stopLabel != null)
            AndroidNotificationAction(stopAction, stopLabel, cancelNotification: true),
        ],
      ),
      // iOS caps a notification sound at 30 seconds, too short for the adhan,
      // so it keeps the system sound.
      iOS: DarwinNotificationDetails(presentSound: playSound),
    );
  }

  static String _label(AppLocalizations l10n, PrayerName prayer) => labelFor(l10n, prayer);

  static String labelFor(AppLocalizations l10n, PrayerName prayer) {
    return switch (prayer) {
      PrayerName.fajr => l10n.prayerFajr,
      PrayerName.sunrise => l10n.prayerSunrise,
      PrayerName.dhuhr => l10n.prayerDhuhr,
      PrayerName.asr => l10n.prayerAsr,
      PrayerName.maghrib => l10n.prayerMaghrib,
      PrayerName.isha => l10n.prayerIsha,
    };
  }
}
