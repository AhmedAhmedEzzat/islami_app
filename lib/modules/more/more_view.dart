import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/app_links.dart';
import '../../core/services/prayer_times_service.dart';
import '../../core/services/review_prompt.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/l10n_ext.dart';
import '../../core/widgets/app_background.dart';
import '../layout/hadeth/hadeth_view.dart';
import '../layout/radio/radio_view.dart';
import '../layout/time/qibla_view.dart';
import '../layout/time/tracker_view.dart';
import '../settings/settings_view.dart';
import 'calendar_view.dart';
import 'date_converter_view.dart';
import 'hifz_view.dart';
import 'listen_view.dart';
import 'duas_view.dart';
import 'names_view.dart';
import 'privacy_view.dart';
import 'today_views.dart';

/// Everything that is not a daily destination of its own.
class MoreView extends StatelessWidget {
  const MoreView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    void push(Widget page, {String? name}) => Navigator.push(
      context,
      MaterialPageRoute<void>(
        settings: RouteSettings(name: name),
        builder: (_) => page,
      ),
    );

    // Grouped by what people come for: something to read each day,
    // something they keep track of, and tools they reach for now and then.
    final groups = <(String, List<(IconData, String, VoidCallback)>)>[
      (
        l10n.moreGroupDaily,
        [
          (
            Icons.format_quote_outlined,
            l10n.hadethTitle,
            () => push(const HadethView()),
          ),
          (
            Icons.volunteer_activism_outlined,
            l10n.duasTitle,
            () => push(const DuasView()),
          ),
          (
            Icons.auto_awesome_outlined,
            l10n.namesTitle,
            () => push(const NamesView()),
          ),
        ],
      ),
      (
        l10n.moreGroupTrack,
        [
          (
            Icons.check_circle_outline,
            l10n.prayerTracker,
            () => push(const TrackerView()),
          ),
          (
            Icons.flag_outlined,
            l10n.khatmaTitle,
            () => push(const KhatmaView()),
          ),
          (Icons.task_alt, l10n.deedsTitle, () => push(const DailyDeedsView())),
          (
            Icons.psychology_outlined,
            l10n.hifzTitle,
            () => push(const HifzView()),
          ),
        ],
      ),
      (
        l10n.moreGroupTools,
        [
          (
            Icons.calendar_month_outlined,
            l10n.calendarTitle,
            () => push(const CalendarView()),
          ),
          (
            Icons.swap_horiz_rounded,
            l10n.dateConverter,
            () => push(const DateConverterView()),
          ),
          (
            Icons.headphones_outlined,
            l10n.listenTitle,
            () => push(const ListenView()),
          ),
          (
            Icons.radio_outlined,
            l10n.radioTitle,
            () => push(const RadioView(), name: RadioView.routeName),
          ),
          (
            Icons.explore_outlined,
            l10n.qiblaTitle,
            () =>
                push(QiblaView(location: PrayerTimesService.currentLocation())),
          ),
        ],
      ),
    ];

    return AppBackground(
      title: l10n.tabMore,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        children: [
          for (final (heading, tiles) in groups) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.sm,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  heading,
                  style: context.texts.titleSmall?.copyWith(
                    color: context.colors.primary,
                  ),
                ),
              ),
            ),
            GridView(
              // An icon and up to two lines of label: as tall as the phone's
              // font size needs, not a fixed share of the width.
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: AppSpacing.sm,
                crossAxisSpacing: AppSpacing.sm,
                mainAxisExtent: 56 + MediaQuery.textScalerOf(context).scale(40),
              ),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final (icon, label, onTap) in tiles)
                  _MoreTile(icon: icon, label: label, onTap: onTap),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Card(
            color: context.colors.surfaceContainerLow,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.settings_outlined),
                  title: Text(l10n.settings),
                  onTap: () => Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsView(),
                    ),
                  ),
                ),
                // The store page needs an App Store id on iOS, which the app
                // does not have yet; Google Play needs none.
                if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
                  ListTile(
                    leading: const Icon(Icons.star_outline_rounded),
                    title: Text(l10n.rateApp),
                    subtitle: Text(l10n.rateAppSubtitle),
                    onTap: ReviewPrompt.openStore,
                  ),
                ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: Text(l10n.shareApp),
                  subtitle: Text(l10n.shareAppSubtitle),
                  // The link opens the newest test build, so it stays
                  // current as new versions come out.
                  onTap: () => SharePlus.instance.share(
                    ShareParams(text: l10n.shareAppText(AppLinks.download)),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: Text(l10n.privacyTitle),
                  subtitle: Text(l10n.privacySubtitle),
                  onTap: () => push(const PrivacyView()),
                ),
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: Text(l10n.aboutTitle),
                  onTap: () => push(const _AboutView()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MoreTile extends StatelessWidget {
  const _MoreTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: context.colors.surfaceContainer,
      child: InkWell(
        borderRadius: AppRadius.cardRadius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 26, color: context.colors.primary),
              const SizedBox(height: AppSpacing.sm),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.texts.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AboutView extends StatelessWidget {
  const _AboutView();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colors;
    const sources = [
      (
        'Quran text',
        'Tanzil Project (tanzil.net), Uthmani — via api.alquran.cloud',
      ),
      ('Translation', 'Saheeh International — via api.alquran.cloud'),
      ('Tafsir', 'Al-Muyassar, Al-Jalalayn — via api.alquran.cloud'),
      (
        "Tafsir al-Sa'di",
        "Taysir al-Karim al-Rahman, ed. al-Luwayhiq, Mu'assasat al-Risalah "
            '(1st ed. 2000) — via quranpedia.net',
      ),
      ('Recitation', 'everyayah.com'),
      ('Radio', 'mp3quran.net (Qurango)'),
      ('Adhkar', 'Hisn al-Muslim — hisnmuslim.com'),
      ('99 Names', 'api.aladhan.com'),
      ('Prayer times', 'adhan (computed on the device)'),
      ('Quran font', 'Amiri Quran — SIL Open Font License'),
      ('Adhan', 'Beautiful adhan.ogg by Adam-synagda and Adhan.ogg — CC0, Wikimedia Commons'),
      ('Adhan downloads', 'Asim Javed — CC0 1.0; Doha, Qatar recordings — Public Domain Mark 1.0; both via archive.org'),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.aboutTitle)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Center(
            child: Text(
              'Sakina · سكينة',
              style: context.texts.headlineSmall?.copyWith(
                color: scheme.primary,
              ),
            ),
          ),
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snap) => Center(
              child: Text(
                snap.hasData
                    ? l10n.version(
                        '${snap.data!.version}+${snap.data!.buildNumber}',
                      )
                    : '',
                style: context.texts.bodySmall,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(l10n.aboutSources, style: context.texts.titleMedium),
          for (final (what, from) in sources)
            ListTile(
              dense: true,
              title: Text(what),
              subtitle: Text(from, textDirection: TextDirection.ltr),
            ),
        ],
      ),
    );
  }
}
