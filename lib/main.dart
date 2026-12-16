import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:hijri/hijri_calendar.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'l10n/gen/app_localizations.dart';

import 'core/constants/prefs_keys.dart';
import 'core/state/bookmarks_cubit.dart';
import 'core/state/verse_notes_cubit.dart';
import 'core/widgets/app_restart.dart';
import 'core/state/quran_player_cubit.dart';
import 'core/state/radio_cubit.dart';
import 'core/services/azkar_favourites.dart';
import 'core/services/background_audio.dart';
import 'core/services/khatma.dart';
import 'core/services/notification_refresh.dart';
import 'core/services/prayer_notification_service.dart';
import 'core/services/hadeth_favourites.dart';
import 'core/services/quran_meta.dart';
import 'core/services/review_prompt.dart';
import 'core/services/sleep_timer.dart';
import 'core/services/shared_prefs_helper.dart';
import 'core/state/settings_cubit.dart';
import 'core/state/settings_state.dart';
import 'core/theme/app_theme.dart';
import 'modules/layout/layout_view.dart';
import 'modules/layout/onboarding/on_boarding_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalStorageServices.init();

  // Loaded before runApp so the first frame is already in the right theme.
  final settings = SettingsCubit()..load();

  // Side by side rather than one after the other: none waits on another,
  // and the first frame waits on the slowest of them, not on all in turn.
  await Future.wait([
    // Required before DateFormat can render Arabic month and day names.
    initializeDateFormatting(),
    // Juz, hizb, page and sajda data: small, and the mushaf needs it on its
    // first frame.
    QuranMeta.load(),
    PrayerNotificationService.init(),
  ]);
  // Its notifier was built before storage was ready.
  HadethFavourites.reload();
  AzkarFavourites.reload();
  ReviewPrompt.noteLaunch();
  // Recitation and radio are "music" to the OS: they pause for a phone call
  // and resume after, and other apps duck rather than talk over them.
  try {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
  } catch (e) {
    debugPrint('Audio session not configured: $e');
  }
  // Keeps the radio and recitation going with the screen off or the app in
  // the background, with a notification to pause or stop them.
  await BackgroundAudio.init();
  // Top up the rolling schedule on every launch. Not awaited: it must not hold
  // up the first frame.
  _reschedule(settings.state);
  // And again every day in the background, for when the app is not opened.
  NotificationRefresh.init();
  // Starting, ending or finishing a khatma turns its reminder on or off.
  var khatmaActive = Khatma.isActive;
  Khatma.notifier.addListener(() {
    if (Khatma.isActive == khatmaActive) return;
    khatmaActive = Khatma.isActive;
    _reschedule(settings.state);
  });
  final isFirstTime = LocalStorageServices.getBool(PrefsKeys.firstTime) ?? true;

  runApp(SakinaApp(settings: settings, isFirstTime: isFirstTime));
}

/// The phone's language when the app has no override of its own.
Locale _effectiveLocale(SettingsState state) =>
    state.locale ?? WidgetsBinding.instance.platformDispatcher.locale;

void _reschedule(SettingsState state) {
  NotificationRefresh.reschedule(state, _effectiveLocale(state));
}

Timer? _rescheduleTimer;

/// Settings can change several times a second (a minute stepper tapped five
/// times, a run of switches), and each change used to rebuild the whole
/// notification schedule. Waiting for a short pause does it once, with the
/// last state.
void _rescheduleSoon(SettingsState state) {
  _rescheduleTimer?.cancel();
  _rescheduleTimer = Timer(
    const Duration(milliseconds: 500),
    () => _reschedule(state),
  );
}

class SakinaApp extends StatelessWidget {
  const SakinaApp({
    super.key,
    required this.settings,
    required this.isFirstTime,
  });

  final SettingsCubit settings;
  final bool isFirstTime;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<SettingsCubit>.value(value: settings),
        // Owned above the tabs so playback survives switching between them.
        BlocProvider<RadioCubit>(create: (_) => RadioCubit()),
        BlocProvider<BookmarksCubit>(create: (_) => BookmarksCubit()..load()),
        BlocProvider<VerseNotesCubit>(create: (_) => VerseNotesCubit()..load()),
        BlocProvider<QuranPlayerCubit>(
          create: (ctx) {
            final radio = ctx.read<RadioCubit>();
            final player = QuranPlayerCubit(radio: radio)
              ..continuous = (() => settings.state.continuousRecitation)
              ..repeatEach = (() => settings.state.verseRepeat);
            // The sleep timer silences whichever is playing.
            SleepTimer.onFire = () {
              player.pause();
              radio.stop();
            };
            // Mutual exclusion both ways: the player already stops the radio,
            // and this stops the player when a station starts.
            radio.onBeforePlay = player.stop;
            BackgroundAudio.connect(
              quran: player,
              radio: radio,
              arabic: () =>
                  (settings.state.locale?.languageCode ??
                      (BackgroundAudio.phoneIsArabic ? 'ar' : 'en')) ==
                  'ar',
            );
            return player;
          },
          lazy: false,
        ),
      ],
      child: BlocListener<SettingsCubit, SettingsState>(
        // Anything that changes what or when a notification says.
        listenWhen: (a, b) =>
            a.prayerNotifications != b.prayerNotifications ||
            a.prayerConfig != b.prayerConfig ||
            a.locale != b.locale ||
            !setEquals(a.notifiedPrayers, b.notifiedPrayers) ||
            a.reminderMinutes != b.reminderMinutes ||
            a.fridayKahf != b.fridayKahf ||
            a.hijriOffset != b.hijriOffset ||
            !setEquals(a.fastingAlerts, b.fastingAlerts) ||
            a.prayerSound != b.prayerSound ||
            a.adhkarReminders != b.adhkarReminders ||
            a.khatmaReminders != b.khatmaReminders ||
            a.muezzinId != b.muezzinId ||
            a.customAdhan != b.customAdhan ||
            a.customFajrAdhan != b.customFajrAdhan ||
            !mapEquals(a.downloadedVoices, b.downloadedVoices) ||
            a.dhikrHours != b.dhikrHours ||
            a.dailyHadith != b.dailyHadith ||
            a.dailyReminderLimit != b.dailyReminderLimit ||
            a.remindersPausedOn != b.remindersPausedOn ||
            !setEquals(a.sunnahAlerts, b.sunnahAlerts),
        listener: (_, state) => _rescheduleSoon(state),
        child: BlocBuilder<SettingsCubit, SettingsState>(
          // The app itself only follows the language and the theme. Rebuilding
          // it for every other setting (a text size slider sends one per
          // tick) redid the theme and every route's dependents for nothing.
          buildWhen: (a, b) =>
              a.locale != b.locale || a.themeMode != b.themeMode,
          builder: (context, state) {
            // hijri keeps its language in a mutable global, so it has to be set
            // whenever the resolved locale changes. setLocal throws on a locale
            // it does not ship, so anything else falls back to English.
            final languageCode =
                state.locale?.languageCode ??
                WidgetsBinding.instance.platformDispatcher.locale.languageCode;
            HijriCalendar.setLocal(
              HijriCalendar.supportedLocales.contains(languageCode)
                  ? languageCode
                  : 'en',
            );

            return ValueListenableBuilder<int>(
              valueListenable: AppRestart.generation,
              builder: (context, generation, _) => MaterialApp(
                key: ValueKey(generation),
                navigatorKey: AppRestart.navigatorKey,
                title: 'Sakina',
                locale: state.locale,
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: AppLocalizations.supportedLocales,
                debugShowCheckedModeBanner: false,
                theme: AppTheme.light,
                darkTheme: AppTheme.dark,
                themeMode: state.themeMode,
                // Straight to the app: the system's launch screen already
                // shows the mark while it loads, and a second, animated one
                // kept everyone who opens the app for a prayer time waiting
                // 1.4 seconds more each time.
                initialRoute: isFirstTime
                    ? OnBoardingScreen.routeName
                    : LayoutView.routeName,
                routes: {
                  OnBoardingScreen.routeName: (_) => const OnBoardingScreen(),
                  LayoutView.routeName: (_) => const LayoutView(),
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
