import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../constants/muezzins.dart';
import '../constants/prefs_keys.dart';
import '../services/adhan_sounds.dart';
import '../services/prayer_config.dart';
import '../services/prayer_notification_service.dart';
import '../services/prayer_times_service.dart';
import '../services/shared_prefs_helper.dart';
import 'settings_state.dart';

/// Holds the user's preferences and writes each change straight through to
/// storage, so nothing is lost if the app is killed.
class SettingsCubit extends Cubit<SettingsState> {
  SettingsCubit() : super(const SettingsState());

  /// Called from `main()` before `runApp` so the first frame already has the
  /// right theme and there is no flash of the wrong brightness.
  void load() {
    emit(
      SettingsState(
        themeMode: _decodeThemeMode(
          LocalStorageServices.getString(PrefsKeys.themeMode),
        ),
        quranFontScale:
            LocalStorageServices.getDouble(PrefsKeys.quranFontScale) ?? 1.0,
        reciterId:
            LocalStorageServices.getString(PrefsKeys.reciterId) ?? 'alafasy',
        calculationMethod:
            LocalStorageServices.getString(PrefsKeys.calculationMethod) ??
            'egyptian',
        locale: _decodeLocale(
          LocalStorageServices.getString(PrefsKeys.locale),
        ),
        prayerNotifications:
            LocalStorageServices.getBool(PrefsKeys.prayerNotifications) ??
            false,
        madhab: LocalStorageServices.getString(PrefsKeys.madhab) ?? 'shafi',
        highLatitude:
            LocalStorageServices.getString(PrefsKeys.highLatitude) ?? 'middle',
        adjustments: PrayerConfig.decodeAdjustments(
          LocalStorageServices.getString(PrefsKeys.prayerAdjustments),
        ),
        reminderMinutes:
            LocalStorageServices.getInt(PrefsKeys.reminderMinutes) ?? 0,
        notifiedPrayers: _decodePrayers(
          LocalStorageServices.getString(PrefsKeys.notifiedPrayers),
        ),
        fridayKahf: LocalStorageServices.getBool(PrefsKeys.fridayKahf) ?? true,
        hijriOffset: LocalStorageServices.getInt(PrefsKeys.hijriOffset) ?? 0,
        fastingAlerts: _decodeFasting(
          LocalStorageServices.getString(PrefsKeys.fastingAlerts),
        ),
        prayerSound: _decodePrayerSound(
          LocalStorageServices.getString(PrefsKeys.prayerSound),
        ),
        mushafView: LocalStorageServices.getBool(PrefsKeys.mushafView) ?? true,
        adhkarReminders: LocalStorageServices.getBool(PrefsKeys.adhkarReminders) ?? true,
        khatmaReminders: LocalStorageServices.getBool(PrefsKeys.khatmaReminders) ?? true,
        muezzinId: LocalStorageServices.getString(PrefsKeys.muezzin) ?? 'default',
        continuousRecitation: LocalStorageServices.getBool(PrefsKeys.continuousRecitation) ?? true,
        sunnahAlerts: _decodeSunnah(LocalStorageServices.getString(PrefsKeys.sunnahAlerts)),
        verseRepeat: LocalStorageServices.getInt(PrefsKeys.verseRepeat) ?? 1,
        mushafPaper: MushafPaper.values.firstWhere(
          (p) => p.name == LocalStorageServices.getString(PrefsKeys.mushafPaper),
          orElse: () => MushafPaper.auto,
        ),
        customAdhan: _decodeSound(LocalStorageServices.getString(PrefsKeys.customAdhan)),
        customFajrAdhan: _decodeSound(LocalStorageServices.getString(PrefsKeys.customFajrAdhan)),
        downloadedVoices: _decodeVoices(LocalStorageServices.getString(PrefsKeys.downloadedVoices)),
        dhikrHours: LocalStorageServices.getInt(PrefsKeys.dhikrHours) ??
            SettingsState.defaultDhikrHours,
        dailyHadith: LocalStorageServices.getBool(PrefsKeys.dailyHadith) ?? true,
        dailyReminderLimit: LocalStorageServices.getInt(PrefsKeys.dailyReminderLimit) ?? 0,
        remindersPausedOn: _decodeDay(LocalStorageServices.getString(PrefsKeys.remindersPausedOn)),
      ),
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    emit(state.copyWith(themeMode: mode));
    await LocalStorageServices.setString(PrefsKeys.themeMode, mode.name);
  }

  Future<void> setQuranFontScale(double scale) async {
    final clamped = scale.clamp(
      SettingsState.minFontScale,
      SettingsState.maxFontScale,
    );
    emit(state.copyWith(quranFontScale: clamped));
    await LocalStorageServices.setDouble(PrefsKeys.quranFontScale, clamped);
  }

  Future<void> setReciter(String id) async {
    emit(state.copyWith(reciterId: id));
    await LocalStorageServices.setString(PrefsKeys.reciterId, id);
  }

  Future<void> setCalculationMethod(String method) async {
    emit(state.copyWith(calculationMethod: method));
    await LocalStorageServices.setString(PrefsKeys.calculationMethod, method);
  }

  Future<void> setPrayerNotifications(bool enabled) async {
    emit(state.copyWith(prayerNotifications: enabled));
    await LocalStorageServices.setBool(PrefsKeys.prayerNotifications, enabled);
  }

  /// Empty string or null means follow the phone.
  Future<void> setLocale(Locale? locale) async {
    emit(state.copyWith(locale: locale, clearLocale: locale == null));
    await LocalStorageServices.setString(
      PrefsKeys.locale,
      locale?.languageCode ?? '',
    );
  }

  Future<void> setMadhab(String madhab) async {
    emit(state.copyWith(madhab: madhab));
    await LocalStorageServices.setString(PrefsKeys.madhab, madhab);
  }

  Future<void> setHighLatitude(String rule) async {
    emit(state.copyWith(highLatitude: rule));
    await LocalStorageServices.setString(PrefsKeys.highLatitude, rule);
  }

  /// Minutes added to [prayer], clamped to ±30 — a sanity bound, since a
  /// larger offset almost certainly means the wrong calculation method.
  Future<void> setAdjustment(PrayerName prayer, int minutes) async {
    final next = Map<PrayerName, int>.from(state.adjustments)
      ..[prayer] = minutes.clamp(-30, 30);
    emit(state.copyWith(adjustments: next));
    await LocalStorageServices.setString(
      PrefsKeys.prayerAdjustments,
      PrayerConfig.encodeAdjustments(next),
    );
  }

  Future<void> setReminderMinutes(int minutes) async {
    emit(state.copyWith(reminderMinutes: minutes));
    await LocalStorageServices.setInt(PrefsKeys.reminderMinutes, minutes);
  }

  Future<void> togglePrayerNotification(PrayerName prayer) async {
    final next = Set<PrayerName>.from(state.notifiedPrayers);
    next.contains(prayer) ? next.remove(prayer) : next.add(prayer);
    emit(state.copyWith(notifiedPrayers: next));
    await LocalStorageServices.setString(
      PrefsKeys.notifiedPrayers,
      next.map((p) => p.name).join(','),
    );
  }

  Future<void> setFridayKahf(bool enabled) async {
    emit(state.copyWith(fridayKahf: enabled));
    await LocalStorageServices.setBool(PrefsKeys.fridayKahf, enabled);
  }

  Future<void> toggleFastingAlert(FastingAlert alert) async {
    final next = Set<FastingAlert>.from(state.fastingAlerts);
    next.contains(alert) ? next.remove(alert) : next.add(alert);
    emit(state.copyWith(fastingAlerts: next));
    await LocalStorageServices.setString(
      PrefsKeys.fastingAlerts,
      next.map((a) => a.name).join(','),
    );
  }

  Future<void> setPrayerSound(PrayerSound sound) async {
    emit(state.copyWith(prayerSound: sound));
    await LocalStorageServices.setString(PrefsKeys.prayerSound, sound.name);
  }

  Future<void> setMushafView(bool on) async {
    emit(state.copyWith(mushafView: on));
    await LocalStorageServices.setBool(PrefsKeys.mushafView, on);
  }

  Future<void> setDailyHadith(bool on) async {
    emit(state.copyWith(dailyHadith: on));
    await LocalStorageServices.setBool(PrefsKeys.dailyHadith, on);
  }

  Future<void> setAdhkarReminders(bool on) async {
    emit(state.copyWith(adhkarReminders: on));
    await LocalStorageServices.setBool(PrefsKeys.adhkarReminders, on);
  }

  Future<void> setKhatmaReminders(bool on) async {
    emit(state.copyWith(khatmaReminders: on));
    await LocalStorageServices.setBool(PrefsKeys.khatmaReminders, on);
  }

  Future<void> setMuezzin(String id) async {
    emit(state.copyWith(muezzinId: id));
    await LocalStorageServices.setString(PrefsKeys.muezzin, id);
  }

  /// Sets the user's own adhan recording ([fajr]: the one for Fajr); null
  /// removes it. Setting the main one also chooses it as the muezzin, and
  /// removing it goes back to the default adhan.
  Future<void> setCustomAdhan(CustomSound? sound, {bool fajr = false}) async {
    final key = fajr ? PrefsKeys.customFajrAdhan : PrefsKeys.customAdhan;
    final before = [state.customAdhan?.uri, state.customFajrAdhan?.uri];
    if (fajr) {
      emit(state.copyWith(customFajrAdhan: sound, clearCustomFajrAdhan: sound == null));
    } else if (sound == null) {
      emit(state.copyWith(
        clearCustomAdhan: true,
        clearCustomFajrAdhan: true,
        muezzinId: state.muezzinId == Muezzins.customId ? Muezzins.standard.id : null,
      ));
      await LocalStorageServices.setString(PrefsKeys.customFajrAdhan, '');
      await LocalStorageServices.setString(PrefsKeys.muezzin, state.muezzinId);
    } else {
      emit(state.copyWith(customAdhan: sound, muezzinId: Muezzins.customId));
      await LocalStorageServices.setString(PrefsKeys.muezzin, Muezzins.customId);
    }
    await LocalStorageServices.setString(key, sound == null ? '' : jsonEncode(sound.toJson()));
    // The app's own copies of recordings no longer used are deleted, so
    // re-picking does not fill the Notifications folder.
    final now = {state.customAdhan?.uri, state.customFajrAdhan?.uri};
    for (final uri in before.nonNulls.toSet()) {
      if (!now.contains(uri)) await AdhanSounds.release(uri);
    }
  }

  /// Keeps a downloaded voice ([saved] is where it is on the phone) and
  /// chooses it; null removes it, its files too, and goes back to the default
  /// adhan if it was the one chosen.
  Future<void> setDownloadedVoice(String id, SavedVoice? saved) async {
    final before = state.downloadedVoices[id];
    final voices = Map<String, SavedVoice>.of(state.downloadedVoices);
    if (saved == null) {
      voices.remove(id);
    } else {
      voices[id] = saved;
    }
    final chosen = saved != null ? id : (state.muezzinId == id ? Muezzins.standard.id : null);
    emit(state.copyWith(downloadedVoices: voices, muezzinId: chosen));
    await LocalStorageServices.setString(
      PrefsKeys.downloadedVoices,
      jsonEncode({for (final e in voices.entries) e.key: e.value.toJson()}),
    );
    await LocalStorageServices.setString(PrefsKeys.muezzin, state.muezzinId);
    if (before != null && before != saved) {
      for (final uri in {before.uri, ?before.fajrUri}) {
        if (uri != saved?.uri && uri != saved?.fajrUri) await AdhanSounds.release(uri);
      }
    }
  }

  static Map<String, SavedVoice> _decodeVoices(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return const {};
      return {
        for (final e in json.entries)
          if (e.key is String && SavedVoice.fromJson(e.value) != null) e.key as String: SavedVoice.fromJson(e.value)!,
      };
    } catch (_) {
      return const {};
    }
  }

  static CustomSound? _decodeSound(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return CustomSound.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  static DateTime? _decodeDay(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final parts = raw.split('-').map(int.tryParse).toList();
    if (parts.length != 3 || parts.contains(null)) return null;
    return DateTime(parts[0]!, parts[1]!, parts[2]!);
  }

  static String _encodeDay(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> setDailyReminderLimit(int limit) async {
    emit(state.copyWith(dailyReminderLimit: limit));
    await LocalStorageServices.setInt(PrefsKeys.dailyReminderLimit, limit);
  }

  /// Quiets the optional reminders for the rest of [now]'s day.
  Future<void> pauseRemindersToday([DateTime? now]) async {
    final n = now ?? DateTime.now();
    final day = DateTime(n.year, n.month, n.day);
    emit(state.copyWith(remindersPausedOn: day));
    await LocalStorageServices.setString(PrefsKeys.remindersPausedOn, _encodeDay(day));
  }

  Future<void> resumeReminders() async {
    emit(state.copyWith(clearRemindersPause: true));
    await LocalStorageServices.setString(PrefsKeys.remindersPausedOn, '');
  }

  Future<void> setDhikrHours(int hours) async {
    emit(state.copyWith(dhikrHours: hours));
    await LocalStorageServices.setInt(PrefsKeys.dhikrHours, hours);
  }

  Future<void> setContinuousRecitation(bool on) async {
    emit(state.copyWith(continuousRecitation: on));
    await LocalStorageServices.setBool(PrefsKeys.continuousRecitation, on);
  }

  Future<void> toggleSunnahAlert(SunnahAlert alert) async {
    final next = Set<SunnahAlert>.from(state.sunnahAlerts);
    next.contains(alert) ? next.remove(alert) : next.add(alert);
    emit(state.copyWith(sunnahAlerts: next));
    await LocalStorageServices.setString(PrefsKeys.sunnahAlerts, next.map((a) => a.name).join(','));
  }

  Future<void> setVerseRepeat(int times) async {
    emit(state.copyWith(verseRepeat: times));
    await LocalStorageServices.setInt(PrefsKeys.verseRepeat, times);
  }

  Future<void> setMushafPaper(MushafPaper paper) async {
    emit(state.copyWith(mushafPaper: paper));
    await LocalStorageServices.setString(PrefsKeys.mushafPaper, paper.name);
  }

  Future<void> setHijriOffset(int days) async {
    final clamped = days.clamp(-2, 2);
    emit(state.copyWith(hijriOffset: clamped));
    await LocalStorageServices.setInt(PrefsKeys.hijriOffset, clamped);
  }

  /// Null (never set) means every prayer; an empty string means none.
  static Set<PrayerName> _decodePrayers(String? stored) {
    if (stored == null) return SettingsState.defaultNotifiedPrayers;
    return {
      for (final name in stored.split(','))
        ...PrayerName.values.where((p) => p.name == name),
    };
  }

  static Set<FastingAlert> _decodeFasting(String? stored) {
    if (stored == null) return SettingsState.defaultFastingAlerts;
    return {
      for (final name in stored.split(','))
        ...FastingAlert.values.where((a) => a.name == name),
    };
  }

  static PrayerSound _decodePrayerSound(String? stored) {
    return PrayerSound.values.firstWhere(
      (s) => s.name == stored,
      orElse: () => PrayerSound.adhan,
    );
  }

  static Set<SunnahAlert> _decodeSunnah(String? stored) {
    if (stored == null) return SettingsState.defaultSunnahAlerts;
    return {
      for (final name in stored.split(','))
        ...SunnahAlert.values.where((a) => a.name == name),
    };
  }

  static Locale? _decodeLocale(String? stored) {
    if (stored == null || stored.isEmpty) return null;
    return Locale(stored);
  }

  static ThemeMode _decodeThemeMode(String? stored) {
    return ThemeMode.values.firstWhere(
      (mode) => mode.name == stored,
      orElse: () => ThemeMode.system,
    );
  }
}
