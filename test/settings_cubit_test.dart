import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/core/constants/prefs_keys.dart';
import 'package:sakina/core/services/prayer_notification_service.dart';
import 'package:sakina/core/services/shared_prefs_helper.dart';
import 'package:sakina/core/state/settings_cubit.dart';
import 'package:sakina/core/state/settings_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageServices.init();
  });

  test('defaults to following the system theme at 1.0 scale', () {
    final cubit = SettingsCubit()..load();
    expect(cubit.state.themeMode, ThemeMode.system);
    expect(cubit.state.quranFontScale, 1.0);
    expect(cubit.state.reciterId, 'alafasy');
  });

  test('dhikr reminders start every 3 hours, and off stays off', () async {
    final cubit = SettingsCubit()..load();
    expect(cubit.state.dhikrHours, 3);

    await cubit.setDhikrHours(0);
    final reloaded = SettingsCubit()..load();
    expect(reloaded.state.dhikrHours, 0);
  });

  test('no daily limit by default, and a chosen one survives a reload', () async {
    final cubit = SettingsCubit()..load();
    expect(cubit.state.dailyReminderLimit, 0);

    await cubit.setDailyReminderLimit(5);
    expect((SettingsCubit()..load()).state.dailyReminderLimit, 5);
  });

  test('pausing is for today only, and can be undone', () async {
    final cubit = SettingsCubit()..load();
    final now = DateTime(2026, 12, 15, 9, 30);
    expect(cubit.state.remindersPausedToday(now), isFalse);

    await cubit.pauseRemindersToday(now);
    final reloaded = SettingsCubit()..load();
    expect(reloaded.state.remindersPausedToday(now), isTrue);
    expect(reloaded.state.remindersPausedToday(DateTime(2026, 12, 16, 0, 5)), isFalse);

    await reloaded.resumeReminders();
    expect((SettingsCubit()..load()).state.remindersPausedOn, isNull);
  });

  test('a saved theme mode survives a reload', () async {
    final first = SettingsCubit()..load();
    await first.setThemeMode(ThemeMode.dark);

    final second = SettingsCubit()..load();
    expect(second.state.themeMode, ThemeMode.dark);
  });

  test('font scale is clamped to the supported range', () async {
    final cubit = SettingsCubit()..load();

    await cubit.setQuranFontScale(9);
    expect(cubit.state.quranFontScale, SettingsState.maxFontScale);

    await cubit.setQuranFontScale(0.1);
    expect(cubit.state.quranFontScale, SettingsState.minFontScale);
  });

  test('an unrecognised stored theme falls back to system', () async {
    SharedPreferences.setMockInitialValues({'settings.themeMode': 'nonsense'});
    await LocalStorageServices.init();

    final cubit = SettingsCubit()..load();
    expect(cubit.state.themeMode, ThemeMode.system);
  });

  test('language choice survives a reload', () async {
    final first = SettingsCubit()..load();
    expect(first.state.locale, isNull, reason: 'defaults to the phone');

    await first.setLocale(const Locale('ar'));

    final second = SettingsCubit()..load();
    expect(second.state.locale, const Locale('ar'));
  });

  test('switching back to system clears the stored language', () async {
    final first = SettingsCubit()..load();
    await first.setLocale(const Locale('ar'));
    await first.setLocale(null);

    final second = SettingsCubit()..load();
    expect(second.state.locale, isNull);
  });

  test('reciter and calculation method persist', () async {
    final first = SettingsCubit()..load();
    await first.setReciter('abdulbasit');
    await first.setCalculationMethod('ummAlQura');

    final second = SettingsCubit()..load();
    expect(second.state.reciterId, 'abdulbasit');
    expect(second.state.calculationMethod, 'ummAlQura');
  });

  test('the prayer sound defaults to the adhan and persists', () async {
    final first = SettingsCubit()..load();
    expect(first.state.prayerSound, PrayerSound.adhan);
    await first.setPrayerSound(PrayerSound.silent);

    final second = SettingsCubit()..load();
    expect(second.state.prayerSound, PrayerSound.silent);
  });

  test('an unrecognised stored prayer sound falls back to the adhan', () async {
    await LocalStorageServices.setString(PrefsKeys.prayerSound, 'trumpet');
    final cubit = SettingsCubit()..load();
    expect(cubit.state.prayerSound, PrayerSound.adhan);
  });
}
