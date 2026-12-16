import 'package:material_ui/material_ui.dart';

import '../../../core/services/azkar_favourites.dart';
import '../../../core/services/azkar_progress.dart';
import '../../../core/services/azkar_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/app_format.dart';
import '../../../core/utils/arabic_text.dart';
import '../../../core/utils/l10n_ext.dart';
import '../../../models/zikr_model.dart';
import 'azkar_labels.dart';
import 'azkar_view.dart';

/// Every chapter of Hisn al-Muslim: the daily ones up front, the rest
/// searchable below.
class AzkarIndexView extends StatefulWidget {
  const AzkarIndexView({super.key, this.embedded = false});

  /// True when shown inside a tab, where the tab supplies the page chrome.
  final bool embedded;

  @override
  State<AzkarIndexView> createState() => _AzkarIndexViewState();
}

class _AzkarIndexViewState extends State<AzkarIndexView> {
  late final Future<List<AzkarChapter>> _chapters = AzkarService.loadAll();
  String _query = '';

  void _open(AzkarChapter c) => _openId(c.id);

  void _openId(int id) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => AzkarView(chapterId: id)),
  );

  @override
  Widget build(BuildContext context) {
    final body = FutureBuilder<List<AzkarChapter>>(
      future: _chapters,
      builder: (context, snap) {
        final all = snap.data;
        if (all == null) {
          return const Center(child: CircularProgressIndicator());
        }
        // Counts saved in a chapter show here when the reader comes back.
        return ListenableBuilder(
          listenable: Listenable.merge([
            AzkarProgress.changes,
            AzkarFavourites.notifier,
          ]),
          builder: (context, _) => _content(all),
        );
      },
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.hisnTitle)),
      body: body,
    );
  }

  Widget _content(List<AzkarChapter> all) {
    final l10n = context.l10n;
    final scheme = context.colors;
    final byId = {for (final c in all) c.id: c};
    final featured = [for (final id in FeaturedAzkar.all) ?byId[id]];
    final now = DateTime.now();
    final favourites = AzkarService.favourites(
      all,
      AzkarFavourites.notifier.value,
    );
    // Two lines of label plus padding, at whatever size the reader set, so
    // the cards grow with a large font instead of clipping it.
    final labelLine = MediaQuery.textScalerOf(context).scale(14) * 1.45;
    final featuredExtent = (labelLine * 2 + AppSpacing.lg * 2).clamp(
      64.0,
      double.infinity,
    );

    final q = ArabicText.normalizeForSearch(_query);
    final filtered = q.isEmpty
        ? all
        : all.where((c) {
            return ArabicText.normalizeForSearch(c.title).contains(q) ||
                azkarTitle(
                  context,
                  c,
                ).toLowerCase().contains(_query.toLowerCase()) ||
                c.items.any(
                  (z) => ArabicText.normalizeForSearch(z.text).contains(q),
                );
          }).toList();

    final daily = byId[FeaturedAzkar.morningEvening];
    return CustomScrollView(
      slivers: [
        // The set that is due now comes first, ready to start.
        if (daily != null && q.isEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              0,
            ),
            sliver: SliverToBoxAdapter(
              child: _DueNow(
                chapter: daily,
                now: now,
                onOpen: () => _open(daily),
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          sliver: SliverToBoxAdapter(
            child: SearchBar(
              hintText: l10n.searchAzkarHint,
              leading: const Icon(Icons.search),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
        ),
        if (q.isEmpty) ...[
          if (favourites.items.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              sliver: SliverToBoxAdapter(
                child: Card(
                  color: scheme.surfaceContainer,
                  child: ListTile(
                    leading: Icon(Icons.favorite, color: scheme.error),
                    title: Text(l10n.favourites),
                    trailing: Text(
                      '${favourites.items.length}',
                      style: context.texts.labelLarge?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                    onTap: () => _openId(AzkarService.favouritesId),
                  ),
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            sliver: SliverToBoxAdapter(
              child: Text(l10n.featuredAzkar, style: context.texts.titleMedium),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: AppSpacing.sm,
                crossAxisSpacing: AppSpacing.sm,
                mainAxisExtent: featuredExtent,
              ),
              delegate: SliverChildListDelegate([
                for (final c in featured)
                  Card(
                    color: scheme.secondaryContainer,
                    child: InkWell(
                      borderRadius: AppRadius.cardRadius,
                      onTap: () => _open(c),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              azkarIcon(c.id),
                              color: scheme.onSecondaryContainer,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                azkarTitle(context, c),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: context.texts.labelLarge?.copyWith(
                                  color: scheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                            if (AzkarProgress.doneCount(c, now) ==
                                c.items.length)
                              Icon(
                                Icons.check_circle,
                                size: 18,
                                color: scheme.primary,
                                semanticLabel: l10n.azkarSessionDone,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            sliver: SliverToBoxAdapter(
              child: Text(l10n.allChapters, style: context.texts.titleMedium),
            ),
          ),
        ],
        SliverList.separated(
          itemCount: filtered.length,
          separatorBuilder: (_, _) =>
              const Divider(height: 1, indent: 16, endIndent: 16),
          itemBuilder: (context, i) {
            final c = filtered[i];
            final done = AzkarProgress.doneCount(c, now);
            final total = c.items.length;
            final title = azkarTitle(context, c);
            return ListTile(
              title: Text(title),
              // In English the book's own Arabic title stays in view.
              subtitle: title == c.title
                  ? null
                  : Text(c.title, textDirection: TextDirection.rtl),
              trailing: done == total
                  ? Icon(
                      Icons.check_circle,
                      color: scheme.primary,
                      semanticLabel: l10n.azkarSessionDone,
                    )
                  : Text(
                      done == 0 ? '$total' : '$done/$total',
                      semanticsLabel: done == 0
                          ? null
                          : l10n.azkarChapterProgress(done, total),
                      style: context.texts.labelMedium?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
              onTap: () => _open(c),
            );
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xl)),
      ],
    );
  }
}

/// Morning or evening adhkar, by the clock, with how far the reader got.
class _DueNow extends StatelessWidget {
  const _DueNow({
    required this.chapter,
    required this.now,
    required this.onOpen,
  });

  final AzkarChapter chapter;
  final DateTime now;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colors;
    final morning = AzkarProgress.isMorning(now);
    final done = AzkarProgress.doneCount(chapter, now);
    final total = chapter.items.length;
    final finished = done == total;
    return Card(
      key: const ValueKey('azkar-due-now'),
      color: scheme.primaryContainer,
      child: InkWell(
        borderRadius: AppRadius.cardRadius,
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Icon(
                morning ? Icons.wb_sunny_outlined : Icons.nights_stay_outlined,
                color: scheme.onPrimaryContainer,
                size: 32,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      morning ? l10n.morningAzkarNow : l10n.eveningAzkarNow,
                      style: context.texts.titleMedium?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      finished
                          ? l10n.homeAdhkarDone
                          : AppFormat.digits(
                              context,
                              l10n.azkarChapterProgress(done, total),
                            ),
                      style: context.texts.bodySmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    ClipRRect(
                      borderRadius: AppRadius.pillRadius,
                      child: LinearProgressIndicator(
                        value: total == 0 ? 0 : done / total,
                        minHeight: 6,
                        color: scheme.onPrimaryContainer,
                        backgroundColor: scheme.onPrimaryContainer.withValues(
                          alpha: 0.15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              if (!finished)
                FilledButton(
                  onPressed: onOpen,
                  child: Text(
                    done == 0 ? l10n.homeAdhkarStart : l10n.homeAdhkarOpen,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
