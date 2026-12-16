import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/muezzins.dart';
import '../services/prayer_config.dart';
import '../services/prayer_notification_service.dart';
import '../services/prayer_times_service.dart';

/// The mushaf's paper: [auto] is cream by day and dark at night.
enum MushafPaper { auto, cream, white, sepia, night }

/// User preferences that affect the whole app.
@immutable
class SettingsState {
  const SettingsState({
    this.themeMode = ThemeMode.system,
    this.quranFontScale = 1.0,
    this.reciterId = 'alafasy',
    this.calculationMethod = 'egyptian',
    this.locale,
    this.prayerNotifications = false,
    this.madhab = 'shafi',
    this.highLatitude = 'middle',
    this.adjustments = const {},
    this.reminderMinutes = 0,
    this.notifiedPrayers = defaultNotifiedPrayers,
    this.fridayKahf = true,
    this.hijriOffset = 0,
    this.fastingAlerts = defaultFastingAlerts,
    this.prayerSound = PrayerSound.adhan,
    this.mushafView = true,
    this.adhkarReminders = true,
    this.khatmaReminders = true,
    this.muezzinId = 'default',
    this.continuousRecitation = true,
    this.sunnahAlerts = defaultSunnahAlerts,
    this.verseRepeat = 1,
    this.mushafPaper = MushafPaper.auto,
    this.customAdhan,
    this.customFajrAdhan,
    this.downloadedVoices = const {},
    this.dhikrHours = defaultDhikrHours,
    this.dailyHadith = true,
    this.dailyReminderLimit = 0,
    this.remindersPausedOn,
  });

  final ThemeMode themeMode;

  /// Multiplier applied to the Quran verse text size. 0.8x - 2.0x.
  final double quranFontScale;

  final String reciterId;
  final String calculationMethod;

  /// Null means follow the phone's language.
  final Locale? locale;

  /// Off until the user turns it on, because it needs a runtime permission.
  final bool prayerNotifications;

  /// 'shafi' or 'hanafi' — only Asr differs.
  final String madhab;

  /// 'middle', 'seventh' or 'twilight'.
  final String highLatitude;

  /// Minutes added to each prayer.
  final Map<PrayerName, int> adjustments;

  /// A heads-up this many minutes before each prayer. 0 = off.
  final int reminderMinutes;

  /// Which prayers get a notification.
  final Set<PrayerName> notifiedPrayers;

  /// A Friday-morning reminder to read Surat Al-Kahf.
  final bool fridayKahf;

  /// Days added to every Hijri date, -2..2, to match local moon sighting.
  final int hijriOffset;

  /// Which fasting reminders are on. They post only while [prayerNotifications] is.
  final Set<FastingAlert> fastingAlerts;

  /// What the prayer-time notification sounds like.
  final PrayerSound prayerSound;

  /// The Quran opens as the printed 604-page mushaf; false for flowing text
  /// that can be enlarged.
  final bool mushafView;

  /// Morning and evening adhkar reminders. They post only while
  /// [prayerNotifications] is on.
  final bool adhkarReminders;

  /// A daily reminder of the khatma portion, while a khatma is under way.
  final bool khatmaReminders;

  /// Whose adhan the prayer alert plays; see Muezzins.
  final String muezzinId;

  /// Recitation carries on into the next sura when one ends.
  final bool continuousRecitation;

  /// Which sunnah reminders are on. They post only while [prayerNotifications] is.
  final Set<SunnahAlert> sunnahAlerts;

  /// Times each verse is recited before the next, for memorising.
  final int verseRepeat;

  static const List<int> verseRepeatChoices = [1, 2, 3, 5, 10];

  final MushafPaper mushafPaper;

  /// The user's own adhan recording, and a separate one for Fajr if chosen.
  final CustomSound? customAdhan;
  final CustomSound? customFajrAdhan;

  /// The voices downloaded on this phone (see [Muezzins.downloads]), by id.
  final Map<String, SavedVoice> downloadedVoices;

  /// A short dhikr every this many hours through the day; 0 is off.
  final int dhikrHours;

  /// On from the start, every three hours. Someone who turned it off keeps
  /// it off, because only a missing preference falls back to this.
  static const int defaultDhikrHours = 3;

  /// At most this many optional reminders a day (adhkar, khatma, hadith,
  /// sunnah prayers, dhikr); 0 is no limit. The adhan and fasting alerts are
  /// never counted. No limit by default, so the three-hourly dhikr stays.
  final int dailyReminderLimit;

  /// The day the optional reminders were paused, or null. Only that calendar
  /// day is quiet; they come back by themselves the next morning.
  final DateTime? remindersPausedOn;

  /// Whether [remindersPausedOn] is [now]'s day.
  bool remindersPausedToday(DateTime now) {
    final p = remindersPausedOn;
    return p != null && p.year == now.year && p.month == now.month && p.day == now.day;
  }

  /// The hadith of the day as a notification late each morning. Posts only
  /// while [prayerNotifications] is on.
  final bool dailyHadith;

  /// The muezzin the prayer alert plays: the user's own recording when that
  /// is chosen and still set, otherwise a bundled one.
  Muezzin get muezzin {
    if (muezzinId == Muezzins.customId && customAdhan != null) {
      return Muezzins.custom(customAdhan!, customFajrAdhan);
    }
    final voice = Muezzins.downloadById(muezzinId);
    final saved = downloadedVoices[muezzinId];
    if (voice != null && saved != null) return Muezzins.downloadedMuezzin(voice, saved);
    return Muezzins.byId(muezzinId);
  }

  /// Friday is on from the start; the daily ones, one of them at night, are
  /// for the user to choose.
  static const Set<SunnahAlert> defaultSunnahAlerts = {SunnahAlert.jumuah, SunnahAlert.lastTenNights};

  static const Set<FastingAlert> defaultFastingAlerts = {
    FastingAlert.mondayThursday,
    FastingAlert.whiteDays,
    FastingAlert.ramadan,
    FastingAlert.arafahAshura,
  };

  static const double minFontScale = 0.8;
  static const double maxFontScale = 2.0;

  static const Set<PrayerName> defaultNotifiedPrayers = {
    PrayerName.fajr,
    PrayerName.dhuhr,
    PrayerName.asr,
    PrayerName.maghrib,
    PrayerName.isha,
  };

  static const List<int> reminderChoices = [0, 5, 10, 15, 20, 30];

  PrayerConfig get prayerConfig => PrayerConfig(
    method: calculationMethod,
    madhab: madhab,
    highLatitude: highLatitude,
    adjustments: adjustments,
  );

  SettingsState copyWith({
    ThemeMode? themeMode,
    double? quranFontScale,
    String? reciterId,
    String? calculationMethod,
    Locale? locale,
    bool? prayerNotifications,
    String? madhab,
    String? highLatitude,
    Map<PrayerName, int>? adjustments,
    int? reminderMinutes,
    Set<PrayerName>? notifiedPrayers,
    bool? fridayKahf,
    int? hijriOffset,
    Set<FastingAlert>? fastingAlerts,
    PrayerSound? prayerSound,
    bool? mushafView,
    bool? adhkarReminders,
    bool? khatmaReminders,
    String? muezzinId,
    bool? continuousRecitation,
    Set<SunnahAlert>? sunnahAlerts,
    int? verseRepeat,
    MushafPaper? mushafPaper,
    CustomSound? customAdhan,
    CustomSound? customFajrAdhan,
    Map<String, SavedVoice>? downloadedVoices,
    int? dhikrHours,
    bool? dailyHadith,
    int? dailyReminderLimit,
    DateTime? remindersPausedOn,
    bool clearRemindersPause = false,
    // Distinguishes "leave unchanged" from "back to the system language".
    bool clearLocale = false,
    bool clearCustomAdhan = false,
    bool clearCustomFajrAdhan = false,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      quranFontScale: quranFontScale ?? this.quranFontScale,
      reciterId: reciterId ?? this.reciterId,
      calculationMethod: calculationMethod ?? this.calculationMethod,
      locale: clearLocale ? null : (locale ?? this.locale),
      prayerNotifications: prayerNotifications ?? this.prayerNotifications,
      madhab: madhab ?? this.madhab,
      highLatitude: highLatitude ?? this.highLatitude,
      adjustments: adjustments ?? this.adjustments,
      reminderMinutes: reminderMinutes ?? this.reminderMinutes,
      notifiedPrayers: notifiedPrayers ?? this.notifiedPrayers,
      fridayKahf: fridayKahf ?? this.fridayKahf,
      hijriOffset: hijriOffset ?? this.hijriOffset,
      fastingAlerts: fastingAlerts ?? this.fastingAlerts,
      prayerSound: prayerSound ?? this.prayerSound,
      mushafView: mushafView ?? this.mushafView,
      adhkarReminders: adhkarReminders ?? this.adhkarReminders,
      khatmaReminders: khatmaReminders ?? this.khatmaReminders,
      muezzinId: muezzinId ?? this.muezzinId,
      continuousRecitation: continuousRecitation ?? this.continuousRecitation,
      sunnahAlerts: sunnahAlerts ?? this.sunnahAlerts,
      verseRepeat: verseRepeat ?? this.verseRepeat,
      mushafPaper: mushafPaper ?? this.mushafPaper,
      customAdhan: clearCustomAdhan ? null : (customAdhan ?? this.customAdhan),
      customFajrAdhan: clearCustomFajrAdhan ? null : (customFajrAdhan ?? this.customFajrAdhan),
      downloadedVoices: downloadedVoices ?? this.downloadedVoices,
      dhikrHours: dhikrHours ?? this.dhikrHours,
      dailyHadith: dailyHadith ?? this.dailyHadith,
      dailyReminderLimit: dailyReminderLimit ?? this.dailyReminderLimit,
      remindersPausedOn: clearRemindersPause ? null : (remindersPausedOn ?? this.remindersPausedOn),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SettingsState &&
        other.themeMode == themeMode &&
        other.quranFontScale == quranFontScale &&
        other.reciterId == reciterId &&
        other.calculationMethod == calculationMethod &&
        other.locale == locale &&
        other.prayerNotifications == prayerNotifications &&
        other.madhab == madhab &&
        other.highLatitude == highLatitude &&
        mapEquals(other.adjustments, adjustments) &&
        other.reminderMinutes == reminderMinutes &&
        setEquals(other.notifiedPrayers, notifiedPrayers) &&
        other.fridayKahf == fridayKahf &&
        other.hijriOffset == hijriOffset &&
        setEquals(other.fastingAlerts, fastingAlerts) &&
        other.prayerSound == prayerSound &&
        other.mushafView == mushafView &&
        other.adhkarReminders == adhkarReminders &&
        other.khatmaReminders == khatmaReminders &&
        other.muezzinId == muezzinId &&
        other.continuousRecitation == continuousRecitation &&
        setEquals(other.sunnahAlerts, sunnahAlerts) &&
        other.verseRepeat == verseRepeat &&
        other.mushafPaper == mushafPaper &&
        other.customAdhan == customAdhan &&
        other.customFajrAdhan == customFajrAdhan &&
        mapEquals(other.downloadedVoices, downloadedVoices) &&
        other.dhikrHours == dhikrHours &&
        other.dailyHadith == dailyHadith &&
        other.dailyReminderLimit == dailyReminderLimit &&
        other.remindersPausedOn == remindersPausedOn;
  }

  @override
  int get hashCode => Object.hashAll([
    themeMode,
    quranFontScale,
    reciterId,
    calculationMethod,
    locale,
    prayerNotifications,
    madhab,
    highLatitude,
    PrayerConfig.encodeAdjustments(adjustments),
    reminderMinutes,
    Object.hashAllUnordered(notifiedPrayers),
    fridayKahf,
    hijriOffset,
    Object.hashAllUnordered(fastingAlerts),
    prayerSound,
    mushafView,
    adhkarReminders,
    khatmaReminders,
    muezzinId,
    continuousRecitation,
    Object.hashAllUnordered(sunnahAlerts),
    verseRepeat,
    mushafPaper,
    customAdhan,
    customFajrAdhan,
    Object.hashAllUnordered(downloadedVoices.entries.map((e) => Object.hash(e.key, e.value))),
    dhikrHours,
    dailyHadith,
    dailyReminderLimit,
    remindersPausedOn,
  ]);
}
