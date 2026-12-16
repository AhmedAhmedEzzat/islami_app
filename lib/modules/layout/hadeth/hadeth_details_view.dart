import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/services/hadeth_favourites.dart';
import '../../../core/services/hadeth_service.dart';
import '../../../core/services/shared_prefs_helper.dart';
import '../../../models/hadeth_data_model.dart';
import '../../../core/utils/l10n_ext.dart';
import '../../../core/widgets/share_card.dart';

/// One hadith, read on to the next or back to the one before in the same
/// collection, at the text size the reader chose last time.
class HadethDetailsView extends StatefulWidget {
  const HadethDetailsView({super.key, required this.hadeth, this.siblings});

  final HadethDataModel hadeth;

  /// The hadiths to step through with previous and next, when the caller
  /// already has them. Otherwise [hadeth]'s collection is loaded.
  final List<HadethDataModel>? siblings;

  static const Key previousKey = ValueKey('hadeth-previous');
  static const Key nextKey = ValueKey('hadeth-next');
  static const Key textSizeKey = ValueKey('hadeth-text-size');
  static const Key favouriteKey = ValueKey('hadeth-favourite');

  /// Saved text size, as a scale of the normal reading size.
  static const String fontScaleKey = 'hadeth.fontScale';
  static const double minScale = 0.8;
  static const double maxScale = 1.8;

  @override
  State<HadethDetailsView> createState() => _HadethDetailsViewState();
}

class _HadethDetailsViewState extends State<HadethDetailsView> {
  late HadethDataModel _hadeth = widget.hadeth;
  List<HadethDataModel> _collection = const [];
  final _scroll = ScrollController();
  double _scale =
      (LocalStorageServices.getDouble(HadethDetailsView.fontScaleKey) ?? 1)
          .clamp(HadethDetailsView.minScale, HadethDetailsView.maxScale)
          .toDouble();

  @override
  void initState() {
    super.initState();
    final given = widget.siblings;
    if (given != null) {
      _collection = _sameCollection(given);
    } else {
      HadethService.loadAll().then(
        (all) {
          if (mounted) setState(() => _collection = _sameCollection(all));
        },
        // Previous and next then stay off; the hadith itself still reads.
        onError: (Object e) => debugPrint('Hadith collection not loaded: $e'),
      );
    }
  }

  List<HadethDataModel> _sameCollection(List<HadethDataModel> all) => [
    for (final h in all)
      if (h.collection == widget.hadeth.collection) h,
  ];

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  int get _index => _collection.indexWhere((h) => h.number == _hadeth.number);

  void _goTo(int index) {
    if (index < 0 || index >= _collection.length) return;
    setState(() => _hadeth = _collection[index]);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _setScale(double value) {
    setState(() => _scale = value);
    LocalStorageServices.setDouble(HadethDetailsView.fontScaleKey, value);
  }

  Future<void> _showTextSize() {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) => SafeArea(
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
                  style: sheetContext.texts.titleMedium,
                ),
                Row(
                  children: [
                    const Icon(Icons.text_decrease),
                    Expanded(
                      child: Slider(
                        value: _scale,
                        min: HadethDetailsView.minScale,
                        max: HadethDetailsView.maxScale,
                        divisions: 10,
                        label: '${(_scale * 100).round()}%',
                        onChanged: (v) {
                          _setScale(v);
                          setSheet(() {});
                        },
                      ),
                    ),
                    const Icon(Icons.text_increase),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _source(BuildContext context) => switch (_hadeth.collection) {
    HadethCollection.nawawi => context.l10n.nawawiSection,
    HadethCollection.ibnRajab => context.l10n.ibnRajabSection,
    HadethCollection.qudsi => context.l10n.qudsiSection,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hadeth = _hadeth;
    final index = _index;
    final citation = '${_source(context)} · ${hadeth.numberInBook}';
    return Scaffold(
      appBar: AppBar(
        title: Text(hadeth.title, textDirection: TextDirection.rtl),
        actions: [
          IconButton(
            key: HadethDetailsView.textSizeKey,
            tooltip: l10n.azkarTextSize,
            icon: const Icon(Icons.format_size),
            onPressed: _showTextSize,
          ),
        ],
      ),
      body: ListView(
        controller: _scroll,
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(
            hadeth.title,
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: context.texts.headlineSmall?.copyWith(
              color: context.colors.primary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            citation,
            textAlign: TextAlign.center,
            style: context.texts.labelMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          for (final paragraph in hadeth.content)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Text(
                paragraph,
                textAlign: TextAlign.justify,
                textDirection: TextDirection.rtl,
                style: AppTheme.reading(context, size: 19 * _scale),
              ),
            ),
          if (hadeth.english case final english?) ...[
            const Divider(height: AppSpacing.xl),
            Text(
              l10n.translationTitle,
              style: context.texts.titleSmall?.copyWith(
                color: context.colors.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              english,
              textDirection: TextDirection.ltr,
              style: context.texts.bodyLarge?.copyWith(
                color: context.colors.onSurface,
                height: 1.6,
                fontSize: (context.texts.bodyLarge?.fontSize ?? 16) * _scale,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Text(
            switch (hadeth.collection) {
              HadethCollection.nawawi => l10n.hadethSourceNawawi,
              HadethCollection.ibnRajab => l10n.hadethSourceIbnRajab,
              HadethCollection.qudsi => l10n.hadethSourceQudsi,
            },
            style: context.texts.bodySmall?.copyWith(
              color: context.colors.outline,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          // Previous and next sit at the end of the text, where reading stops.
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: HadethDetailsView.previousKey,
                  onPressed: index > 0 ? () => _goTo(index - 1) : null,
                  child: Text(l10n.azkarPrevious),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: FilledButton.tonal(
                  key: HadethDetailsView.nextKey,
                  onPressed: index >= 0 && index < _collection.length - 1
                      ? () => _goTo(index + 1)
                      : null,
                  child: Text(l10n.azkarNext),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
      ),
      // The actions, within a thumb's reach rather than up in the corner.
      bottomNavigationBar: _ActionsBar(hadeth: hadeth, citation: citation),
    );
  }
}

class _ActionsBar extends StatelessWidget {
  const _ActionsBar({required this.hadeth, required this.citation});

  final HadethDataModel hadeth;
  final String citation;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Material(
      color: context.colors.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Row(
            children: [
              ValueListenableBuilder<Set<int>>(
                valueListenable: HadethFavourites.notifier,
                builder: (context, favourites, _) {
                  final fav = favourites.contains(hadeth.number);
                  return _Action(
                    key: HadethDetailsView.favouriteKey,
                    icon: fav ? Icons.favorite : Icons.favorite_border,
                    label: fav ? l10n.removeFavourite : l10n.addFavourite,
                    onPressed: () => HadethFavourites.toggle(hadeth.number),
                  );
                },
              ),
              _Action(
                icon: Icons.copy,
                label: l10n.copyVerse,
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: hadeth.fullText));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(l10n.copied)));
                },
              ),
              _Action(
                icon: Icons.image_outlined,
                label: l10n.shareAsImage,
                onPressed: () => ShareCard.show(
                  context,
                  heading: hadeth.title,
                  text: hadeth.content.join('\n'),
                  citation: citation,
                  fileName: 'sakina_hadith',
                ),
              ),
              _Action(
                icon: Icons.share_outlined,
                label: l10n.shareHadeth,
                onPressed: () => SharePlus.instance.share(
                  ShareParams(text: hadeth.fullText),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: AppRadius.cardRadius,
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: context.colors.primary),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: context.texts.labelSmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
