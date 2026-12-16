import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/core/constants/prefs_keys.dart';
import 'package:sakina/core/services/prayer_notification_service.dart';
import 'package:sakina/core/services/shared_prefs_helper.dart';
import 'package:sakina/core/state/settings_cubit.dart';
import 'package:sakina/core/state/settings_state.dart';
import 'package:sakina/core/theme/app_theme.dart';
import 'package:sakina/l10n/gen/app_localizations.dart';
import 'package:sakina/modules/layout/layout_view.dart';
import 'package:sakina/modules/layout/onboarding/on_boarding_screen.dart';
import 'package:sakina/modules/layout/time/next_prayer_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The host follows the cubit's language, as the app does, so choosing a
/// language on the welcome step can be seen to take.
Widget _host(SettingsCubit settings, {double fontScale = 1}) =>
    BlocProvider.value(
      value: settings,
      child: BlocBuilder<SettingsCubit, SettingsState>(
        buildWhen: (a, b) => a.locale != b.locale,
        builder: (context, state) => MaterialApp(
          theme: AppTheme.light,
          locale: state.locale ?? const Locale('en'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(fontScale)),
            child: child!,
          ),
          routes: {LayoutView.routeName: (_) => const Text('Layout')},
          home: const OnBoardingScreen(),
        ),
      ),
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SettingsCubit settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      // Cairo, picked by hand, so the setup step counts the place as set.
      PrefsKeys.manualLatitude: 30.0444,
      PrefsKeys.manualLongitude: 31.2357,
      PrefsKeys.manualPlaceName: 'Cairo, Egypt',
    });
    await LocalStorageServices.init();
    settings = SettingsCubit()..load();
  });

  tearDown(() => settings.close());

  testWidgets('walks through the three steps and finishes', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(settings));
    await _settle(tester);

    // Welcome: what Sakina is for, and one button.
    expect(
      find.text('Quran, prayer and dhikr, in one quiet place.'),
      findsOneWidget,
    );
    expect(find.text('The Mushaf with tafsir'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
    await tester.tap(find.text('Start'));
    await _settle(tester);

    // Prayer times: the place is set, so the next prayer shows.
    expect(find.text('Prayer times and the adhan'), findsWidgets);
    expect(find.byType(NextPrayerCard), findsOneWidget);
    await tester.tap(find.text('Next'));
    await _settle(tester);

    // Reminders: the switches are the real settings.
    expect(find.text('Choose your reminders'), findsOneWidget);
    expect(settings.state.fridayKahf, isTrue);
    await tester.ensureVisible(find.text('Friday Al-Kahf reminder'));
    await _settle(tester);
    await tester.tap(find.text('Friday Al-Kahf reminder'));
    await _settle(tester);
    expect(settings.state.fridayKahf, isFalse);

    final fasting = settings.state.fastingAlerts.contains(
      FastingAlert.mondayThursday,
    );
    await tester.scrollUntilVisible(
      find.text('Fasting Mondays and Thursdays', skipOffstage: false),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Fasting Mondays and Thursdays'));
    await _settle(tester);
    expect(
      settings.state.fastingAlerts.contains(FastingAlert.mondayThursday),
      !fasting,
    );

    await tester.tap(find.text('Finish'));
    await _settle(tester);
    expect(LocalStorageServices.getBool(PrefsKeys.firstTime), isFalse);
    expect(find.text('Layout'), findsOneWidget);
  });

  testWidgets('switches the language on the welcome step', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(settings));
    await _settle(tester);
    await tester.tap(find.text('العربية'));
    await _settle(tester);

    expect(settings.state.locale, const Locale('ar'));
    expect(find.text('ابدأ'), findsOneWidget);
    expect(
      find.text('القرآن والصلاة والذكر، في مكان هادئ واحد'),
      findsOneWidget,
    );
  });

  testWidgets('Skip on a later step finishes setup', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(settings));
    await _settle(tester);
    await tester.tap(find.text('Start'));
    await _settle(tester);
    await tester.tap(find.text('Skip'));
    await _settle(tester);

    expect(LocalStorageServices.getBool(PrefsKeys.firstTime), isFalse);
    expect(find.text('Layout'), findsOneWidget);
  });

  // Every step on a small phone with a large font, in both languages. An
  // overflow fails the test.
  for (final language in ['en', 'ar']) {
    testWidgets('every step fits a small phone in $language', (tester) async {
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await settings.setLocale(Locale(language));

      await tester.pumpWidget(_host(settings, fontScale: 1.3));
      await _settle(tester);
      for (var step = 0; step < 2; step++) {
        await tester.drag(
          find.byType(PageView),
          Offset(language == 'ar' ? 600 : -600, 0),
        );
        await _settle(tester);
      }
      expect(find.byType(SwitchListTile), findsWidgets);
    });
  }
}
