import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/fitted_sheet.dart';
import '../../core/services/islamic_calendar.dart';
import '../../core/services/khatma.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/l10n_ext.dart';

/// The reader's khatma on the Home screen: today's portion and overall
/// progress, or an invitation to start one.
///
/// Near and during Ramadan the invitation offers a khatma that ends with the
/// month; in the first days after it, a page a day.
class KhatmaCard extends StatelessWidget {
  const KhatmaCard({super.key, required this.now, required this.onOpenPage, this.hijriOffset = 0});

  final DateTime now;

  /// The user's Hijri date adjustment, for the Ramadan offers.
  final int hijriOffset;

  /// Opens the mushaf at a 1-based page.
  final ValueChanged<int> onOpenPage;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<KhatmaPlan?>(
      valueListenable: Khatma.notifier,
      builder: (context, plan, _) {
        void start() => showStartSheet(context, now: now, hijriOffset: hijriOffset);
        if (plan == null) {
          return _Invite(
            now: now,
            ramadan: IslamicCalendar.ramadanKhatma(now, offset: hijriOffset),
            afterRamadan: afterRamadan(now, hijriOffset),
            onStart: start,
          );
        }
        return plan.isComplete
            ? _Complete(onRestart: start, pageADay: afterRamadan(now, hijriOffset))
            : _Progress(plan: plan, now: now, onOpenPage: onOpenPage);
      },
    );
  }

  /// The first days of Shawwal, when a gentle plan is offered after Ramadan.
  static bool afterRamadan(DateTime now, int hijriOffset) =>
      IslamicCalendar.afterRamadanYear(now, offset: hijriOffset) != null;

  /// Whether the card has a seasonal offer to show even when Home would
  /// otherwise show the sura last read.
  static bool hasSeasonalOffer(DateTime now, int hijriOffset) =>
      IslamicCalendar.ramadanKhatma(now, offset: hijriOffset) != null || afterRamadan(now, hijriOffset);

  /// Asks how many days to finish in, and starts the plan. Near Ramadan the
  /// sheet offers a Ramadan khatma first; after it, a page a day.
  static Future<void> showStartSheet(BuildContext context, {DateTime? now, int hijriOffset = 0}) async {
    final today = now ?? DateTime.now();
    final choice = await showFittedSheet<_Choice>(
      context,
      builder: (_) => _StartSheet(
        now: today,
        ramadan: IslamicCalendar.ramadanKhatma(today, offset: hijriOffset),
        pageADay: afterRamadan(today, hijriOffset),
      ),
    );
    if (choice != null) await Khatma.start(choice.days, now: today, startOn: choice.startOn);
  }
}

typedef _Choice = ({int days, DateTime? startOn});

/// A date as the reader writes it, such as "18 February".
String _day(BuildContext context, DateTime date) =>
    DateFormat.MMMMd(Localizations.localeOf(context).toString()).format(date);

class _Invite extends StatelessWidget {
  const _Invite({required this.now, required this.onStart, this.ramadan, this.afterRamadan = false});

  final DateTime now;
  final VoidCallback onStart;
  final ({DateTime start, int days})? ramadan;
  final bool afterRamadan;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ramadan = this.ramadan;
    final today = now;
    final (String title, String subtitle) = ramadan != null
        ? (
            l10n.khatmaRamadanInvite,
            ramadan.start.isAfter(DateTime(today.year, today.month, today.day))
                ? l10n.khatmaRamadanSoon(_day(context, ramadan.start))
                : l10n.khatmaRamadanNow(ramadan.days),
          )
        : afterRamadan
        ? (l10n.khatmaAfterRamadan, l10n.khatmaAfterRamadanSubtitle)
        : (l10n.khatmaStart, l10n.khatmaStartSubtitle);
    return Card(
      color: context.colors.surfaceContainer,
      child: ListTile(
        leading: Icon(ramadan != null ? Icons.nights_stay_outlined : Icons.flag_outlined, color: context.colors.primary),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onStart,
      ),
    );
  }
}

class _Complete extends StatelessWidget {
  const _Complete({required this.onRestart, this.pageADay = false});

  final VoidCallback onRestart;

  /// Just after Ramadan: offer a page a day first.
  final bool pageADay;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colors;
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.celebration_outlined, color: scheme.onPrimaryContainer),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    l10n.khatmaComplete,
                    style: context.texts.titleMedium?.copyWith(color: scheme.onPrimaryContainer),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(l10n.khatmaCompleteBody, style: context.texts.bodyMedium?.copyWith(color: scheme.onPrimaryContainer)),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                if (pageADay)
                  FilledButton(
                    onPressed: () => Khatma.start(Khatma.onePageADay),
                    child: Text(l10n.khatmaPageADay),
                  ),
                if (pageADay)
                  TextButton(onPressed: onRestart, child: Text(l10n.khatmaStartAgain))
                else
                  FilledButton(onPressed: onRestart, child: Text(l10n.khatmaStartAgain)),
                TextButton(onPressed: Khatma.stop, child: Text(l10n.khatmaDismiss)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.plan, required this.now, required this.onOpenPage});

  final KhatmaPlan plan;
  final DateTime now;
  final ValueChanged<int> onOpenPage;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colors;
    final today = plan.today(now);
    final left = plan.pagesLeftToday(now);
    final later = plan.startsLater(now);
    final begins = _day(context, plan.start);

    return Card(
      color: scheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(AppSpacing.lg, AppSpacing.md, AppSpacing.xs, AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.menu_book_outlined, color: scheme.primary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(l10n.khatmaTitle, style: context.texts.titleMedium)),
                Text(
                  later ? l10n.khatmaBeginsOn(begins) : l10n.khatmaDayOf(plan.dayIndex(now) + 1, plan.days),
                  style: context.texts.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
                // onSelected runs after the menu closes; an item's onTap would
                // open the sheet only for the closing menu to dismiss it.
                PopupMenuButton<bool>(
                  tooltip: l10n.moreOptions,
                  onSelected: (change) => change ? KhatmaCard.showStartSheet(context) : Khatma.stop(),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: true, child: Text(l10n.khatmaChangePlan)),
                    PopupMenuItem(value: false, child: Text(l10n.khatmaEnd)),
                  ],
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: AppSpacing.xs),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: LinearProgressIndicator(value: plan.progress, minHeight: 8),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    l10n.khatmaProgress(plan.furthest, KhatmaPlan.pages, (plan.progress * 100).floor()),
                    style: context.texts.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          later
                              ? l10n.khatmaBeginsOnBody(begins)
                              : left == 0
                              ? l10n.khatmaTodayDone
                              : l10n.khatmaToday(today.from, today.to, left),
                          style: context.texts.bodyMedium,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      FilledButton.tonalIcon(
                        onPressed: () => onOpenPage(plan.furthest + 1),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(left == 0 || later ? l10n.khatmaReadAhead : l10n.khatmaRead),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StartSheet extends StatefulWidget {
  const _StartSheet({required this.now, this.ramadan, this.pageADay = false});

  final DateTime now;

  /// A khatma that ends with Ramadan, when one fits now.
  final ({DateTime start, int days})? ramadan;

  /// Whether to offer a page a day, just after Ramadan.
  final bool pageADay;

  @override
  State<_StartSheet> createState() => _StartSheetState();
}

class _StartSheetState extends State<_StartSheet> {
  // The seasonal offer comes first and is picked to begin with.
  late _Choice _choice = widget.ramadan != null
      ? (days: widget.ramadan!.days, startOn: widget.ramadan!.start)
      : widget.pageADay
      ? (days: Khatma.onePageADay, startOn: null)
      : (days: 30, startOn: null);

  bool get _isRamadan => widget.ramadan != null && _choice.startOn == widget.ramadan!.start;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final days = _choice.days;
    final perDay = (KhatmaPlan.pages / days).ceil();
    final ramadan = widget.ramadan;
    final now = widget.now;
    final ramadanLater = ramadan != null && ramadan.start.isAfter(DateTime(now.year, now.month, now.day));

    Widget chip(String label, _Choice value) => ChoiceChip(
      label: Text(label),
      selected: value == _choice,
      onSelected: (_) => setState(() => _choice = value),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.khatmaStart, style: context.texts.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(l10n.khatmaFinishIn, style: context.texts.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant)),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                if (ramadan != null) chip(l10n.khatmaRamadanChoice, (days: ramadan.days, startOn: ramadan.start)),
                if (widget.pageADay) chip(l10n.khatmaPageADay, (days: Khatma.onePageADay, startOn: null)),
                for (final d in KhatmaPlan.dayChoices) chip(l10n.daysCount(d), (days: d, startOn: null)),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(l10n.khatmaPerDay(perDay), style: context.texts.bodyLarge),
            if (_isRamadan) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                ramadanLater ? l10n.khatmaRamadanStarts(_day(context, ramadan!.start)) : l10n.khatmaRamadanEnds,
                style: context.texts.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: () => Navigator.pop(context, _choice), child: Text(l10n.khatmaBegin)),
            ),
          ],
        ),
      ),
    );
  }
}
