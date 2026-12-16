import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/prefs_keys.dart';
import '../../../core/services/battery_check.dart';
import '../../../core/services/notification_refresh.dart';
import '../../../core/services/prayer_config.dart';
import '../../../core/services/prayer_notification_service.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../core/services/shared_prefs_helper.dart';
import '../../../core/state/settings_cubit.dart';
import '../../../core/state/settings_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/l10n_ext.dart';
import '../../../core/widgets/sakina_mark.dart';
import '../../settings/prayer_notifications_prompt.dart';
import '../layout_view.dart';
import '../time/next_prayer_card.dart';
import 'dot_indicator.dart';

/// First-time setup in three steps: a welcome with the language, prayer times
/// and the adhan, then the reminders. Every choice is live, so leaving at any
/// point keeps what was already set.
class OnBoardingScreen extends StatefulWidget {
  static const String routeName = '/onboarding';

  const OnBoardingScreen({super.key});

  @override
  State<OnBoardingScreen> createState() => _OnBoardingScreenState();
}

class _OnBoardingScreenState extends State<OnBoardingScreen> {
  static const int _steps = 3;

  final PageController _pageController = PageController();
  int _currentIndex = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await LocalStorageServices.setBool(PrefsKeys.firstTime, false);
    if (!mounted) return;
    // pushReplacement, so Back cannot return to onboarding.
    Navigator.pushReplacementNamed(context, LayoutView.routeName);
  }

  void _goTo(int index) => _pageController.animateToPage(
    index,
    duration: AppDurations.slow,
    curve: Curves.easeInOut,
  );

  void _next() {
    if (_currentIndex == _steps - 1) {
      _finish();
    } else {
      _goTo(_currentIndex + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final welcome = _currentIndex == 0;

    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: PageView(
              controller: _pageController,
              // Driven from onPageChanged rather than a scroll listener that
              // called setState on every pixel of the drag.
              onPageChanged: (index) => setState(() => _currentIndex = index),
              children: [
                const _WelcomePage(),
                _StepFrame(onSkip: _finish, child: const _SetupPage()),
                _StepFrame(onSkip: _finish, child: const RemindersGuide()),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: welcome
                  ? SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton(
                        onPressed: _next,
                        child: Text(l10n.onboardStart),
                      ),
                    )
                  : Row(
                      children: [
                        SizedBox(
                          width: 88,
                          child: TextButton(
                            onPressed: () => _goTo(_currentIndex - 1),
                            child: Text(l10n.back),
                          ),
                        ),
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(
                              _steps,
                              (i) => DotIndicator(isActive: i == _currentIndex),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 88,
                          child: FilledButton(
                            onPressed: _next,
                            child: Text(
                              _currentIndex == _steps - 1
                                  ? l10n.finish
                                  : l10n.next,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Steps two and three: below the status bar, with Skip at the top.
class _StepFrame extends StatelessWidget {
  const _StepFrame({required this.onSkip, required this.child});

  final VoidCallback onSkip;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: onSkip,
              child: Text(context.l10n.skip),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Step one: the Kufi wordmark on the brand green, what Sakina is for, and the
/// language, chosen before anything else has to be read.
class _WelcomePage extends StatelessWidget {
  const _WelcomePage();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colors;
    final top = MediaQuery.paddingOf(context).top;
    final cubit = context.read<SettingsCubit>();
    final language = context.select<SettingsCubit, String>(
      (c) => c.state.locale?.languageCode ?? '',
    );
    final shown = language.isEmpty
        ? Localizations.localeOf(context).languageCode
        : language;

    return SingleChildScrollView(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              AppSpacing.xl,
              top + AppSpacing.xxl,
              AppSpacing.xl,
              AppSpacing.xl,
            ),
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(32),
              ),
            ),
            child: Column(
              children: [
                Semantics(
                  label: 'سكينة',
                  child: SizedBox(
                    width: 200,
                    height: 200 * SakinaMark.aspect,
                    child: CustomPaint(
                      painter: SakinaMark(color: scheme.onPrimary),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  l10n.onboardTagline,
                  textAlign: TextAlign.center,
                  style: context.texts.titleMedium?.copyWith(
                    color: scheme.onPrimary,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              children: [
                _Feature(
                  icon: Icons.menu_book_outlined,
                  title: l10n.onboardQuranTitle,
                  body: l10n.onboardQuranBody,
                ),
                _Feature(
                  icon: Icons.access_time,
                  title: l10n.onboardTimesTitle,
                  body: l10n.onboardTimesBody,
                ),
                _Feature(
                  icon: Icons.blur_circular_outlined,
                  title: l10n.onboardDhikrTitle,
                  body: l10n.onboardDhikrBody,
                ),
                const SizedBox(height: AppSpacing.lg),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: 'ar',
                      label: Text(l10n.languageArabic),
                    ),
                    ButtonSegment(
                      value: 'en',
                      label: Text(l10n.languageEnglish),
                    ),
                  ],
                  selected: {shown == 'ar' ? 'ar' : 'en'},
                  onSelectionChanged: (picked) =>
                      cubit.setLocale(Locale(picked.first)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: scheme.primaryContainer,
            child: Icon(icon, color: scheme.onPrimaryContainer),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.texts.titleSmall),
                Text(
                  body,
                  style: context.texts.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The last onboarding page: the two things without which prayer times are
/// wrong and the adhan never sounds. Both are optional and can be done later
/// from Settings and the Prayer tab.
class _SetupPage extends StatefulWidget {
  const _SetupPage();

  @override
  State<_SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<_SetupPage> with WidgetsBindingObserver {
  bool _locating = false;
  PrayerLocation _location = PrayerTimesService.currentLocation();
  BatteryStatus? _battery;
  bool _batteryOpened =
      LocalStorageServices.getBool(PrefsKeys.setupBatteryOpened) ?? false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkBattery();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Coming back from the battery screen, see whether it took.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkBattery();
  }

  /// Shown once the phone turned out to need it, and kept, ticked, after.
  bool _showBattery = false;
  bool get _batteryDone => _batteryOpened || (_battery?.exempt ?? false);

  Future<void> _checkBattery() async {
    final status = await BatteryCheck.status();
    if (!mounted) return;
    setState(() {
      _battery = status;
      if (status != null && status.needsHelp) _showBattery = true;
    });
  }

  Future<void> _openBattery() async {
    await BatteryCheck.openSettings();
    await LocalStorageServices.setBool(PrefsKeys.setupBatteryOpened, true);
    if (mounted) setState(() => _batteryOpened = true);
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final fresh = await PrayerTimesService.refreshLocation();
    if (!mounted) return;
    setState(() {
      _location = fresh;
      _locating = false;
    });
    // The times move with the place, and so does the adhan if it is on.
    final settings = context.read<SettingsCubit>().state;
    NotificationRefresh.reschedule(settings, Localizations.localeOf(context));
    if (fresh.isFallback && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.setupLocationFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colors;
    final notificationsOn = context.select<SettingsCubit, bool>(
      (c) => c.state.prayerNotifications,
    );
    final located = !_location.isFallback;
    final config = context.select<SettingsCubit, PrayerConfig>(
      (c) => c.state.prayerConfig,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.xl,
      ),
      child: Column(
        children: [
          Text(
            l10n.setupTitle,
            textAlign: TextAlign.center,
            style: context.texts.headlineSmall?.copyWith(color: scheme.primary),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.setupBody,
            textAlign: TextAlign.center,
            style: context.texts.bodyLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          _SetupStep(
            icon: Icons.my_location,
            title: l10n.setupLocationTitle,
            body: located
                ? (_location.name ?? l10n.setupLocationDone)
                : l10n.setupLocationBody,
            done: located,
            busy: _locating,
            action: l10n.setupLocationAction,
            onPressed: _locate,
          ),
          const SizedBox(height: AppSpacing.md),
          _SetupStep(
            icon: Icons.notifications_active_outlined,
            title: l10n.setupAdhanTitle,
            body: notificationsOn ? l10n.setupAdhanDone : l10n.setupAdhanBody,
            done: notificationsOn,
            action: l10n.setupAdhanAction,
            onPressed: () => turnOnPrayerNotifications(context),
          ),
          // Only on phones known to stop apps in the background that still
          // do so for Sakina; ticked once their screen has been opened.
          if (_showBattery) ...[
            const SizedBox(height: AppSpacing.md),
            _SetupStep(
              icon: Icons.battery_saver_outlined,
              title: l10n.setupBatteryTitle,
              body: _batteryDone
                  ? l10n.setupBatteryDone
                  : l10n.setupBatteryBody,
              done: _batteryDone,
              action: l10n.setupBatteryAction,
              onPressed: _openBattery,
            ),
          ],
          // Once the place is known, show what it gave, so the step is seen
          // to have worked.
          if (located) ...[
            const SizedBox(height: AppSpacing.lg),
            NextPrayerCard(
              result: PrayerTimesService.computeFor(
                coordinates: _location.coordinates,
                date: DateTime.now(),
                config: config,
              ),
              now: DateTime.now(),
              subtitle: _location.name,
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Text(
            l10n.setupLater,
            textAlign: TextAlign.center,
            style: context.texts.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SetupStep extends StatelessWidget {
  const _SetupStep({
    required this.icon,
    required this.title,
    required this.body,
    required this.done,
    required this.action,
    required this.onPressed,
    this.busy = false,
  });

  final IconData icon;
  final String title;
  final String body;
  final bool done;
  final bool busy;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Card(
      color: done ? scheme.primaryContainer : scheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Icon(
              done ? Icons.check_circle : icon,
              color: scheme.primary,
              size: 28,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.texts.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    style: context.texts.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (!done) ...[
              const SizedBox(width: AppSpacing.sm),
              busy
                  ? const SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : FilledButton.tonal(
                      onPressed: onPressed,
                      child: Text(action),
                    ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The reminders step on a page of its own, for anyone who skipped it at
/// the start. Home's reminders card opens it.
class RemindersGuideView extends StatelessWidget {
  const RemindersGuideView({super.key});

  static const Key pageKey = ValueKey('reminders-guide');

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const RemindersGuideView()));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: pageKey,
      appBar: AppBar(),
      body: const SafeArea(top: false, child: RemindersGuide()),
    );
  }
}

/// Step three: what a reminder looks like, and the five most people want,
/// each a live switch. The rest wait in Settings.
class RemindersGuide extends StatelessWidget {
  const RemindersGuide({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colors;
    final cubit = context.read<SettingsCubit>();

    return BlocBuilder<SettingsCubit, SettingsState>(
      builder: (context, state) => ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        children: [
          Text(
            l10n.remindersStepTitle,
            textAlign: TextAlign.center,
            style: context.texts.headlineSmall?.copyWith(color: scheme.primary),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.remindersStepBody,
            textAlign: TextAlign.center,
            style: context.texts.bodyLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const _SampleNotification(),
          const SizedBox(height: AppSpacing.md),
          Card(
            color: scheme.surfaceContainer,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SwitchListTile(
                  value: state.prayerNotifications,
                  title: Text(l10n.setupAdhanTitle),
                  subtitle: Text(l10n.setupAdhanBody),
                  secondary: const Icon(Icons.notifications_active_outlined),
                  // Turning it on asks the phone first.
                  onChanged: (on) => on
                      ? turnOnPrayerNotifications(context)
                      : cubit.setPrayerNotifications(false),
                ),
                SwitchListTile(
                  value: state.adhkarReminders,
                  title: Text(l10n.adhkarRemindersSetting),
                  subtitle: Text(l10n.adhkarRemindersSubtitle),
                  secondary: const Icon(Icons.wb_twilight),
                  onChanged: cubit.setAdhkarReminders,
                ),
                SwitchListTile(
                  value: state.khatmaReminders,
                  title: Text(l10n.khatmaReminderSetting),
                  subtitle: Text(l10n.khatmaReminderSubtitle),
                  secondary: const Icon(Icons.flag_outlined),
                  onChanged: cubit.setKhatmaReminders,
                ),
                SwitchListTile(
                  value: state.fridayKahf,
                  title: Text(l10n.fridayKahfSetting),
                  subtitle: Text(l10n.remindersKahfSubtitle),
                  secondary: const Icon(Icons.menu_book_outlined),
                  onChanged: cubit.setFridayKahf,
                ),
                SwitchListTile(
                  value: state.fastingAlerts.contains(
                    FastingAlert.mondayThursday,
                  ),
                  title: Text(l10n.remindersFastingTitle),
                  subtitle: Text(l10n.fastMondayThursdaySubtitle),
                  secondary: const Icon(Icons.event_repeat_outlined),
                  onChanged: (_) =>
                      cubit.toggleFastingAlert(FastingAlert.mondayThursday),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.remindersStepMore,
            textAlign: TextAlign.center,
            style: context.texts.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// A picture of a reminder as the phone shows it, so the switches below mean
/// something before the first one arrives.
class _SampleNotification extends StatelessWidget {
  const _SampleNotification();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colors;
    return ExcludeSemantics(
      child: Card(
        color: scheme.surfaceContainerHighest,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: CustomPaint(
                  painter: SakinaMark(color: scheme.onPrimary),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.remindersSampleApp,
                      style: context.texts.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.remindersSampleTitle,
                      style: context.texts.titleSmall,
                    ),
                    Text(
                      l10n.remindersSampleBody,
                      style: context.texts.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
