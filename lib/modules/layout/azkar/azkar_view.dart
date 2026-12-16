import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/services/azkar_favourites.dart';
import '../../../core/services/azkar_progress.dart';
import '../../../core/services/azkar_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/app_format.dart';
import '../../../core/utils/l10n_ext.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/fitted_sheet.dart';
import '../../../core/widgets/share_card.dart';
import '../../../models/zikr_model.dart';
import 'azkar_labels.dart';

/// Reads one Hisn al-Muslim chapter, counting each dhikr down to zero.
///
/// Counts are kept until the chapter is due again (see [AzkarProgress]), so
/// leaving the page midway does not lose them.
class AzkarView extends StatefulWidget {
  const AzkarView({
    super.key,
    required this.chapterId,
    this.clock = DateTime.now,
  });

  final int chapterId;

  /// Injectable for tests.
  final DateTime Function() clock;

  static Key cardKey(int zikrId) => ValueKey('zikr-card-$zikrId');
  static Key counterKey(int zikrId) => ValueKey('zikr-counter-$zikrId');
  static Key referenceKey(int zikrId) => ValueKey('zikr-reference-$zikrId');

  /// The tap area of the one-at-a-time reader.
  static const Key focusKey = ValueKey('zikr-focus');
  static const Key nextKey = ValueKey('zikr-next');
  static const Key previousKey = ValueKey('zikr-previous');

  @override
  State<AzkarView> createState() => _AzkarViewState();
}

class _AzkarViewState extends State<AzkarView> {
  AzkarChapter? _chapter;
  final Map<int, int> _remaining = {};
  bool _isLoading = true;
  bool _failed = false;
  double _fontScale = 1;
  bool _oneAtATime = AzkarProgress.oneAtATime();

  /// The dhikr showing in the one-at-a-time reader.
  int _current = 0;

  /// When the reading started: its counts belong to that session even if it
  /// runs past noon or midnight.
  late DateTime _openedAt = widget.clock();
  final ScrollController _scroll = ScrollController();
  final List<GlobalKey> _keys = [];

  @override
  void initState() {
    super.initState();
    _fontScale = AzkarProgress.fontScale();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _failed = false;
    });
    try {
      final chapter = await AzkarService.chapter(widget.chapterId);
      if (!mounted) return;
      setState(() {
        _chapter = chapter;
        _failed = chapter == null;
        _isLoading = false;
        _openedAt = widget.clock();
        if (chapter != null) {
          _remaining
            ..clear()
            ..addAll(AzkarProgress.remaining(chapter, _openedAt));
          _keys
            ..clear()
            ..addAll(List.generate(chapter.items.length, (_) => GlobalKey()));
          // Open on the first one not yet read this session.
          final next = chapter.items.indexWhere(
            (z) => (_remaining[z.id] ?? z.count) > 0,
          );
          _current = next < 0 ? 0 : next;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _isLoading = false;
      });
    }
  }

  bool get _started {
    final chapter = _chapter;
    if (chapter == null) return false;
    return chapter.items.any((z) => (_remaining[z.id] ?? z.count) < z.count);
  }

  Future<void> _confirmReset() async {
    final chapter = _chapter;
    if (chapter == null || !_started) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(context.l10n.azkarResetConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.reset),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _remaining
        ..clear()
        ..addEntries(chapter.items.map((z) => MapEntry(z.id, z.count)));
    });
    AzkarProgress.clear(chapter.id);
  }

  void _persist() =>
      AzkarProgress.save(_chapter!.id, _openedAt, Map.of(_remaining));

  void _tap(int index) {
    final chapter = _chapter!;
    final zikr = chapter.items[index];
    final left = _remaining[zikr.id] ?? 0;
    if (left == 0) return;
    setState(() => _remaining[zikr.id] = left - 1);
    _persist();
    if (left - 1 > 0) {
      HapticFeedback.selectionClick();
      return;
    }
    HapticFeedback.mediumImpact();
    if (_doneCount == chapter.items.length) {
      AzkarProgress.recordFinished(chapter.id, _openedAt);
      return;
    }
    if (_oneAtATime) {
      // On to the next one still to read, after a moment to see it done.
      final next = _nextUnfinished(index);
      if (next != null) {
        Future<void>.delayed(const Duration(milliseconds: 350), () {
          if (mounted && _current == index) setState(() => _current = next);
        });
      }
      return;
    }
    // Finished this one: bring the next unfinished dhikr into view.
    for (var i = index + 1; i < chapter.items.length; i++) {
      if ((_remaining[chapter.items[i].id] ?? 0) > 0) {
        final ctx = _keys[i].currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: AppDurations.slow,
            curve: Curves.easeInOut,
            alignment: 0.1,
          );
        }
        break;
      }
    }
  }

  /// The first dhikr after [index] still to read, wrapping round.
  int? _nextUnfinished(int index) {
    final items = _chapter!.items;
    for (var k = 1; k < items.length; k++) {
      final i = (index + k) % items.length;
      if ((_remaining[items[i].id] ?? 0) > 0) return i;
    }
    return null;
  }

  void _go(int index) {
    final n = _chapter!.items.length;
    if (index < 0 || index >= n) return;
    setState(() => _current = index);
  }

  void _toggleLayout() {
    setState(() => _oneAtATime = !_oneAtATime);
    AzkarProgress.setOneAtATime(_oneAtATime);
  }

  void _undo(ZikrModel zikr) {
    final left = _remaining[zikr.id] ?? zikr.count;
    if (left >= zikr.count) return;
    setState(() => _remaining[zikr.id] = left + 1);
    HapticFeedback.selectionClick();
    _persist();
  }

  Future<void> _showActions(ZikrModel zikr) async {
    final l10n = context.l10n;
    final canUndo = (_remaining[zikr.id] ?? zikr.count) < zikr.count;
    final favourite = AzkarFavourites.contains(zikr.id);
    final picked = await showFittedSheet<String>(
      context,
      builder: (context) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.undo),
              title: Text(l10n.azkarUndoOne),
              enabled: canUndo,
              onTap: () => Navigator.pop(context, 'undo'),
            ),
            ListTile(
              leading: Icon(favourite ? Icons.favorite : Icons.favorite_border),
              title: Text(favourite ? l10n.removeFavourite : l10n.addFavourite),
              onTap: () => Navigator.pop(context, 'favourite'),
            ),
            ListTile(
              leading: const Icon(Icons.copy),
              title: Text(l10n.copyVerse),
              onTap: () => Navigator.pop(context, 'copy'),
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: Text(l10n.azkarShare),
              onTap: () => Navigator.pop(context, 'share'),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: Text(l10n.shareAsImage),
              onTap: () => Navigator.pop(context, 'image'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    final text = _shareText(zikr);
    switch (picked) {
      case 'undo':
        _undo(zikr);
      case 'favourite':
        await AzkarFavourites.toggle(zikr.id);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: text));
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.copied)));
      case 'share':
        await SharePlus.instance.share(ShareParams(text: text));
      case 'image':
        await ShareCard.show(
          context,
          text: zikr.text,
          citation: _citation(zikr),
          fileName: 'sakina_dhikr',
        );
    }
  }

  /// The chapter, where there is one, and the dhikr's place in Hisn al-Muslim.
  String _citation(ZikrModel zikr) {
    final title = _chapter!.title;
    final reference = context.l10n.zikrReference(zikr.id);
    return title.isEmpty ? reference : '$title · $reference';
  }

  String _shareText(ZikrModel zikr) {
    // The favourites gather adhkar from many chapters and have no title of
    // their own in the book.
    final title = _chapter!.title;
    final source = title.isEmpty ? '' : '$title · ';
    return '${zikr.text}\n\n$source${context.l10n.zikrReference(zikr.id)}';
  }

  Future<void> _pickFontScale() async {
    await showFittedSheet<void>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.l10n.azkarTextSize,
                  style: context.texts.titleMedium,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.center,
                  style: _zikrStyle(context, _fontScale),
                ),
                Row(
                  children: [
                    const Icon(Icons.text_decrease, size: 18),
                    Expanded(
                      child: Slider(
                        value: _fontScale,
                        min: AzkarProgress.minFontScale,
                        max: AzkarProgress.maxFontScale,
                        divisions: 10,
                        label: '${(_fontScale * 100).round()}%',
                        onChanged: (v) {
                          setSheet(() {});
                          setState(() => _fontScale = v);
                        },
                        onChangeEnd: AzkarProgress.setFontScale,
                      ),
                    ),
                    const Icon(Icons.text_increase, size: 22),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  int get _doneCount => _remaining.values.where((r) => r == 0).length;

  @override
  Widget build(BuildContext context) {
    final chapter = _chapter;
    final l10n = context.l10n;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          chapter == null ? l10n.hisnTitle : azkarTitle(context, chapter),
        ),
        actions: [
          IconButton(
            tooltip: _oneAtATime ? l10n.azkarShowList : l10n.azkarShowOne,
            icon: Icon(
              _oneAtATime ? Icons.view_agenda_outlined : Icons.crop_portrait,
            ),
            onPressed: chapter == null ? null : _toggleLayout,
          ),
          IconButton(
            tooltip: l10n.azkarTextSize,
            icon: const Icon(Icons.format_size),
            onPressed: chapter == null ? null : _pickFontScale,
          ),
          IconButton(
            tooltip: l10n.resetCounts,
            icon: const Icon(Icons.refresh),
            onPressed: chapter == null || !_started ? null : _confirmReset,
          ),
        ],
        bottom: chapter == null || chapter.items.isEmpty
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(4),
                child: Semantics(
                  label: l10n.azkarChapterProgress(
                    _doneCount,
                    chapter.items.length,
                  ),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: _doneCount / chapter.items.length),
                    duration: AppDurations.normal,
                    builder: (context, v, _) =>
                        LinearProgressIndicator(value: v),
                  ),
                ),
              ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final l10n = context.l10n;
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_failed || _chapter == null) {
      return AppStateMessage(
        icon: Icons.error_outline,
        message: l10n.azkarLoadError,
        onRetry: _load,
      );
    }
    final chapter = _chapter!;
    if (chapter.items.isEmpty) {
      return AppStateMessage(
        icon: Icons.favorite_border,
        message: l10n.azkarNoFavourites,
      );
    }
    final allDone = _doneCount == chapter.items.length;
    final twiceDaily = chapter.id == FeaturedAzkar.morningEvening;
    if (_oneAtATime) return _buildOne(chapter, twiceDaily, allDone);

    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.all(AppSpacing.lg),
      itemCount: chapter.items.length + (twiceDaily ? 2 : 1),
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, i) {
        if (twiceDaily) {
          if (i == 0) {
            final morning = AzkarProgress.isMorning(_openedAt);
            return _SessionBanner(
              icon: morning
                  ? Icons.wb_sunny_outlined
                  : Icons.nights_stay_outlined,
              text: morning ? l10n.azkarMorningNow : l10n.azkarEveningNow,
            );
          }
          i--;
        }
        if (i == chapter.items.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: Column(
              children: [
                if (allDone)
                  Text(
                    l10n.azkarCompleted,
                    textAlign: TextAlign.center,
                    style: context.texts.titleMedium?.copyWith(
                      color: context.colors.primary,
                    ),
                  ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  l10n.azkarSource,
                  textAlign: TextAlign.center,
                  style: context.texts.labelSmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          );
        }
        final zikr = chapter.items[i];
        return KeyedSubtree(
          key: _keys[i],
          child: _ZikrCard(
            key: AzkarView.cardKey(zikr.id),
            zikr: zikr,
            remaining: _remaining[zikr.id] ?? zikr.count,
            fontScale: _fontScale,
            onTap: () => _tap(i),
            onMore: () => _showActions(zikr),
          ),
        );
      },
    );
  }

  /// One dhikr at a time: the whole card counts a tap, and Previous, Undo
  /// and Next sit below it.
  Widget _buildOne(AzkarChapter chapter, bool twiceDaily, bool allDone) {
    final l10n = context.l10n;
    final scheme = context.colors;
    final n = chapter.items.length;
    final index = _current.clamp(0, n - 1);
    final zikr = chapter.items[index];
    final left = _remaining[zikr.id] ?? zikr.count;
    final done = left == 0;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (twiceDaily) ...[
              _SessionBanner(
                icon: AzkarProgress.isMorning(_openedAt)
                    ? Icons.wb_sunny_outlined
                    : Icons.nights_stay_outlined,
                text: AzkarProgress.isMorning(_openedAt)
                    ? l10n.azkarMorningNow
                    : l10n.azkarEveningNow,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            Text(
              AppFormat.digits(context, l10n.azkarOneOf(index + 1, n)),
              style: context.texts.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: AnimatedSwitcher(
                duration: reduceMotion ? Duration.zero : AppDurations.fast,
                child: Card(
                  key: ValueKey(zikr.id),
                  color: done
                      ? scheme.surfaceContainerHighest
                      : scheme.surfaceContainerLow,
                  clipBehavior: Clip.antiAlias,
                  child: Semantics(
                    hint: l10n.azkarCardHint,
                    child: InkWell(
                      key: AzkarView.focusKey,
                      onTap: () => _tap(index),
                      onLongPress: () => _showActions(zikr),
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Center(
                                child: SingleChildScrollView(
                                  child: Text(
                                    zikr.text,
                                    textDirection: TextDirection.rtl,
                                    textAlign: TextAlign.center,
                                    style: _zikrStyle(context, _fontScale),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              l10n.zikrReference(zikr.id),
                              key: AzkarView.referenceKey(zikr.id),
                              textAlign: TextAlign.center,
                              style: context.texts.labelMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              children: [
                                IconButton(
                                  tooltip: l10n.azkarCardActions,
                                  icon: const Icon(Icons.more_horiz),
                                  onPressed: () => _showActions(zikr),
                                ),
                                const Spacer(),
                                _BigCounter(zikr: zikr, remaining: left),
                                const Spacer(),
                                _FavouriteButton(id: zikr.id),
                              ],
                            ),
                            if (allDone) ...[
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                l10n.azkarCompleted,
                                textAlign: TextAlign.center,
                                style: context.texts.titleMedium?.copyWith(
                                  color: scheme.primary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: AzkarView.previousKey,
                    onPressed: index == 0 ? null : () => _go(index - 1),
                    child: Text(
                      l10n.azkarPrevious,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: OutlinedButton(
                    onPressed: left < zikr.count ? () => _undo(zikr) : null,
                    child: Text(
                      l10n.undo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: FilledButton(
                    key: AzkarView.nextKey,
                    onPressed: index == n - 1 ? null : () => _go(index + 1),
                    child: Text(
                      l10n.azkarNext,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The count in the one-at-a-time reader: a ring that fills as it goes down.
class _BigCounter extends StatelessWidget {
  const _BigCounter({required this.zikr, required this.remaining});

  final ZikrModel zikr;
  final int remaining;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final l10n = context.l10n;
    final total = zikr.count;
    final done = remaining == 0;
    return Semantics(
      label: done ? l10n.azkarDone : l10n.azkarRemaining(remaining),
      excludeSemantics: true,
      child: SizedBox.square(
        key: AzkarView.counterKey(zikr.id),
        dimension: 72,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: (total - remaining) / total,
                strokeWidth: 6,
                strokeCap: StrokeCap.round,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
            done
                ? Icon(Icons.check, color: scheme.primary, size: 32)
                : Text(
                    AppFormat.number(context, remaining),
                    style: context.texts.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

TextStyle? _zikrStyle(BuildContext context, double scale) =>
    AppTheme.reading(context, size: 18 * scale);

class _SessionBanner extends StatelessWidget {
  const _SessionBanner({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Row(
      children: [
        Icon(icon, size: 18, color: scheme.primary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            text,
            style: context.texts.labelLarge?.copyWith(color: scheme.primary),
          ),
        ),
      ],
    );
  }
}

class _ZikrCard extends StatelessWidget {
  const _ZikrCard({
    super.key,
    required this.zikr,
    required this.remaining,
    required this.fontScale,
    required this.onTap,
    required this.onMore,
  });

  final ZikrModel zikr;
  final int remaining;
  final double fontScale;
  final VoidCallback onTap;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final l10n = context.l10n;
    final done = remaining == 0;

    return AnimatedOpacity(
      duration: AppDurations.normal,
      opacity: done ? 0.6 : 1,
      child: Card(
        color: done
            ? scheme.surfaceContainerHighest
            : scheme.surfaceContainerLow,
        child: Semantics(
          hint: l10n.azkarCardHint,
          child: InkWell(
            borderRadius: AppRadius.cardRadius,
            onTap: onTap,
            onLongPress: onMore,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    zikr.text,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.justify,
                    style: _zikrStyle(context, fontScale),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  // Where it comes from, by its number in the book, so anyone
                  // can look it up and check it.
                  Text(
                    l10n.zikrReference(zikr.id),
                    key: AzkarView.referenceKey(zikr.id),
                    style: context.texts.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      IconButton(
                        tooltip: l10n.azkarCardActions,
                        icon: const Icon(Icons.more_horiz),
                        onPressed: onMore,
                      ),
                      _FavouriteButton(id: zikr.id),
                      const Spacer(),
                      // Wraps rather than overflows with a large font.
                      Flexible(
                        flex: 8,
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: AnimatedSwitcher(
                            duration: AppDurations.fast,
                            transitionBuilder: (child, a) =>
                                ScaleTransition(scale: a, child: child),
                            child: _Counter(
                              key: ValueKey(remaining),
                              zikr: zikr,
                              remaining: remaining,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How many are left, with a ring that fills as the count goes down.
class _Counter extends StatelessWidget {
  const _Counter({super.key, required this.zikr, required this.remaining});

  final ZikrModel zikr;
  final int remaining;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final l10n = context.l10n;
    final done = remaining == 0;
    final total = zikr.count;
    return Chip(
      key: AzkarView.counterKey(zikr.id),
      avatar: done
          ? Icon(Icons.check_circle, size: 18, color: scheme.primary)
          : total > 1
          ? SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                value: (total - remaining) / total,
                strokeWidth: 2.5,
                backgroundColor: scheme.onSecondaryContainer.withValues(
                  alpha: 0.15,
                ),
              ),
            )
          : const Icon(Icons.touch_app_outlined, size: 18),
      label: Text(done ? l10n.azkarDone : l10n.azkarRemaining(remaining)),
      backgroundColor: done
          ? scheme.primaryContainer
          : scheme.secondaryContainer,
    );
  }
}

/// A heart that keeps the dhikr in the reader's favourites.
class _FavouriteButton extends StatelessWidget {
  const _FavouriteButton({required this.id});

  final int id;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ValueListenableBuilder<Set<int>>(
      valueListenable: AzkarFavourites.notifier,
      builder: (context, ids, _) {
        final on = ids.contains(id);
        return IconButton(
          tooltip: on ? l10n.removeFavourite : l10n.addFavourite,
          isSelected: on,
          icon: const Icon(Icons.favorite_border),
          selectedIcon: Icon(Icons.favorite, color: context.colors.error),
          onPressed: () => AzkarFavourites.toggle(id),
        );
      },
    );
  }
}
