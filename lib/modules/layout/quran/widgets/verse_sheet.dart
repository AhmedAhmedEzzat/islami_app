import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/constants/prefs_keys.dart';
import '../../../../core/services/quran_meta.dart';
import '../../../../core/services/quran_service.dart';
import '../../../../core/services/shared_prefs_helper.dart';
import '../../../../core/services/reader_prefs.dart';
import '../../../../core/services/tafsir_service.dart';
import '../../../../core/state/bookmarks_cubit.dart';
import '../../../../core/state/quran_player_cubit.dart';
import '../../../../core/state/settings_cubit.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/l10n_ext.dart';
import '../../../../models/sura_data_model.dart';
import 'verse_image_share.dart';
import 'verse_note_section.dart';

/// Everything you can do with one verse: read its tafsir and translation,
/// play from it, bookmark, copy or share it, and step on to the next verse.
class VerseSheet extends StatefulWidget {
  const VerseSheet({
    super.key,
    required this.sura,
    required this.ayah,
    required this.text,
    this.scrollController,
  });

  final SuraDataModel sura;
  final ScrollController? scrollController;

  static const Key tafsirPickerKey = ValueKey('verse-sheet-tafsir-picker');
  static const Key tafsirTextKey = ValueKey('verse-sheet-tafsir-text');
  static const Key tafsirSourceKey = ValueKey('verse-sheet-tafsir-source');
  static const Key previousKey = ValueKey('verse-sheet-previous');
  static const Key nextKey = ValueKey('verse-sheet-next');

  /// 1-based.
  final int ayah;
  final String text;

  static Future<void> show(
    BuildContext context, {
    required SuraDataModel sura,
    required int ayah,
    required String text,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        minChildSize: 0.35,
        maxChildSize: 0.95,
        builder: (context, controller) => VerseSheet(
          sura: sura,
          ayah: ayah,
          text: text,
          scrollController: controller,
        ),
      ),
    );
  }

  /// The tafsir last picked here, which the text view shows too.
  static Tafsir savedTafsir() {
    final saved = LocalStorageServices.getString(PrefsKeys.lastTafsir);
    return Tafsir.available.firstWhere(
      (t) => t.name == saved,
      orElse: () => Tafsir.muyassar,
    );
  }

  @override
  State<VerseSheet> createState() => _VerseSheetState();
}

class _VerseSheetState extends State<VerseSheet> {
  late Tafsir _tafsir = VerseSheet.savedTafsir();
  late Future<List<String>?> _tafsirFuture;
  late Future<List<String>> _translation;

  /// The verse on show. Starts at the one opened and moves with the
  /// previous and next buttons, so a passage's tafsir reads on without
  /// closing the sheet.
  late int _ayah = widget.ayah;
  late String _text = widget.text;

  /// The sura's verses, for moving to the next one. Cached by the service.
  late final Future<List<String>> _verses = QuranService.loadSura(
    widget.sura.suraID,
  );

  int get _suraNumber => int.parse(widget.sura.suraID);
  VerseRef get _ref => VerseRef(_suraNumber, _ayah);
  int get _verseCount => int.tryParse(widget.sura.suraVersesNumber) ?? 0;


  @override
  void initState() {
    super.initState();
    _translation = QuranService.loadTranslation(widget.sura.suraID);
    _tafsirFuture = TafsirService.forSura(_tafsir, _suraNumber);
  }

  void _selectTafsir(Tafsir t) {
    LocalStorageServices.setString(PrefsKeys.lastTafsir, t.name);
    // The text view shows the same tafsir under its verses.
    ReaderPrefs.refresh();
    setState(() {
      _tafsir = t;
      _tafsirFuture = TafsirService.forSura(t, _suraNumber);
    });
  }

  Future<void> _goTo(int ayah) async {
    if (ayah < 1 || (_verseCount > 0 && ayah > _verseCount)) return;
    final verses = await _verses;
    if (!mounted || ayah > verses.length) return;
    setState(() {
      _ayah = ayah;
      _text = verses[ayah - 1];
    });
    // Back to the top, where the new verse is.
    final controller = widget.scrollController;
    if (controller != null && controller.hasClients) controller.jumpTo(0);
  }

  String get _citation =>
      '${widget.sura.suraNameAR} (${widget.sura.suraNameEN}) $_ayah';

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final l10n = context.l10n;
    final meta = QuranMeta.instance;
    final isSajda = meta?.isSajda(_ref) ?? false;
    // The size picked under Aa in the reader applies here too, so the tafsir
    // is never smaller than the page it was opened from.
    final scale = context
        .select<SettingsCubit, double>((c) => c.state.quranFontScale)
        .clamp(0.8, 2.0)
        .toDouble();
    final body = context.texts.bodyLarge;
    final bodySize = (body?.fontSize ?? 16) * scale;

    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.verseRef(
                  context.isArabic
                      ? widget.sura.suraNameAR
                      : widget.sura.suraNameEN,
                  _ayah,
                ),
                style: context.texts.titleMedium?.copyWith(
                  color: scheme.primary,
                ),
              ),
            ),
            if (meta != null)
              Text(
                '${l10n.juzLabel(meta.juzOf(_ref))} · ${l10n.hizbLabel(meta.hizbOf(_ref))}',
                style: context.texts.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        if (isSajda) ...[
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Chip(avatar: const Text('۩'), label: Text(l10n.sajdaVerse)),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: context.sakina.versePanel,
            borderRadius: AppRadius.cardRadius,
          ),
          child: Text(
            _text,
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: 22 * scale,
              height: 2.0,
              color: context.sakina.verseText,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _Actions(
          onPlay: () {
            context.read<QuranPlayerCubit>().playFrom(
              suraId: widget.sura.suraID,
              fromAyah: _ayah,
              totalAyahs: _verseCount,
              reciterId: context.read<SettingsCubit>().state.reciterId,
            );
            Navigator.pop(context);
          },
          isBookmarked: context.watch<BookmarksCubit>().isBookmarked(_ref),
          onBookmark: () async {
            final added = await context.read<BookmarksCubit>().toggle(_ref);
            if (!context.mounted || !added) return;
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(l10n.bookmarkAdded)));
          },
          onCopy: () async {
            await Clipboard.setData(
              ClipboardData(text: '$_text\n\n— $_citation'),
            );
            if (!context.mounted) return;
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(l10n.copied)));
          },
          onShare: () => SharePlus.instance.share(
            ShareParams(text: '$_text\n\n— $_citation'),
          ),
          onShareImage: () =>
              VerseImageShare.share(context, text: _text, citation: _citation),
        ),
        // Tafsir comes first: it is what a verse is most often opened for.
        const SizedBox(height: AppSpacing.xl),
        _SectionTitle(l10n.tafsirTitle),
        SegmentedButton<Tafsir>(
          key: VerseSheet.tafsirPickerKey,
          segments: [
            ButtonSegment(
              value: Tafsir.muyassar,
              label: Text(l10n.tafsirMuyassar),
            ),
            ButtonSegment(
              value: Tafsir.jalalayn,
              label: Text(l10n.tafsirJalalayn),
            ),
            // Al-Sa'di comes as one book to save, which the web can't keep.
            if (TafsirService.supported)
              ButtonSegment(
                value: Tafsir.saadi,
                label: Text(l10n.tafsirSaadi),
              ),
          ],
          // Three names don't fit beside a tick on a narrow phone.
          showSelectedIcon: false,
          selected: {_tafsir},
          onSelectionChanged: (s) => _selectTafsir(s.first),
        ),
        const SizedBox(height: AppSpacing.md),
        FutureBuilder<List<String>?>(
          future: _tafsirFuture,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const _Loading();
            }
            final list = snap.data;
            if (list == null || _ayah > list.length) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    // Saving it all for later is a phone feature.
                    TafsirService.supported
                        ? l10n.tafsirUnavailable
                        : l10n.tafsirUnavailableWeb,
                    style: context.texts.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  // Back online, the reader should not have to close the
                  // sheet and find the verse again.
                  TextButton.icon(
                    onPressed: () => _selectTafsir(_tafsir),
                    icon: const Icon(Icons.refresh),
                    label: Text(l10n.tryAgain),
                  ),
                ],
              );
            }
            final text = Text(
              list[_ayah - 1],
              key: VerseSheet.tafsirTextKey,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.justify,
              style: body?.copyWith(height: 1.9, fontSize: bodySize),
            );
            if (!_tafsir.wholeBook) return text;
            // Al-Sa'di explains verses in groups, and its licence asks for
            // the edition and source to be named with it.
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                text,
                const SizedBox(height: AppSpacing.sm),
                Text(
                  l10n.tafsirSaadiSource,
                  key: VerseSheet.tafsirSourceKey,
                  style: context.texts.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: VerseSheet.previousKey,
                onPressed: _ayah > 1 ? () => _goTo(_ayah - 1) : null,
                child: Text(l10n.previousVerse),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: FilledButton.tonal(
                key: VerseSheet.nextKey,
                onPressed: _verseCount == 0 || _ayah < _verseCount
                    ? () => _goTo(_ayah + 1)
                    : null,
                child: Text(l10n.nextVerse),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        _SectionTitle(l10n.translationTitle, subtitle: l10n.translationSource),
        FutureBuilder<List<String>>(
          future: _translation,
          builder: (context, snap) {
            final list = snap.data;
            if (list == null || _ayah > list.length) {
              return const _Loading();
            }
            return Text(
              list[_ayah - 1],
              textDirection: TextDirection.ltr,
              style: body?.copyWith(height: 1.6, fontSize: bodySize),
            );
          },
        ),
        const SizedBox(height: AppSpacing.xl),
        VerseNoteSection(
          key: ValueKey(_ref),
          verse: _ref,
          title: _SectionTitle(l10n.myNotesSection),
        ),
      ],
    );
  }
}

/// Five ways to act on the verse, in one row of round buttons so the tafsir
/// below starts high on the sheet.
class _Actions extends StatelessWidget {
  const _Actions({
    required this.onPlay,
    required this.isBookmarked,
    required this.onBookmark,
    required this.onCopy,
    required this.onShare,
    required this.onShareImage,
  });

  final VoidCallback onPlay;
  final bool isBookmarked;
  final VoidCallback onBookmark;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onShareImage;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Action(
          icon: Icons.play_arrow,
          label: l10n.playFromHere,
          onPressed: onPlay,
          filled: true,
        ),
        _Action(
          icon: isBookmarked ? Icons.bookmark : Icons.bookmark_border,
          label: isBookmarked ? l10n.removeBookmark : l10n.addBookmark,
          onPressed: onBookmark,
        ),
        _Action(icon: Icons.copy, label: l10n.copyVerse, onPressed: onCopy),
        _Action(
          icon: Icons.share_outlined,
          label: l10n.shareVerse,
          onPressed: onShare,
        ),
        _Action(
          icon: Icons.image_outlined,
          label: l10n.shareAsImage,
          onPressed: onShareImage,
        ),
      ],
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          filled
              ? IconButton.filled(
                  onPressed: onPressed,
                  icon: Icon(icon),
                  tooltip: label,
                )
              : IconButton.filledTonal(
                  onPressed: onPressed,
                  icon: Icon(icon),
                  tooltip: label,
                ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.texts.labelMedium,
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Text(
            title,
            style: context.texts.titleSmall?.copyWith(
              color: context.colors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Text(
                subtitle!,
                overflow: TextOverflow.ellipsis,
                style: context.texts.labelSmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(AppSpacing.lg),
    child: Center(child: CircularProgressIndicator()),
  );
}
