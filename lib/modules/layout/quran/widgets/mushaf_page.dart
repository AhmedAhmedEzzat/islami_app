import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/prefs_keys.dart';
import '../../../../core/services/quran_meta.dart';
import '../../../../core/services/shared_prefs_helper.dart';
import '../../../../core/services/tafsir_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/arabic_text.dart';
import '../../../../core/utils/l10n_ext.dart';
import '../../../../models/sura_data_model.dart';
import 'madani_mushaf.dart';

/// The text view of a sura: one continuous column you scroll down, marked
/// where each printed page begins, so the place you are at is the same
/// sura, verse and page number as on the page view.
///
/// With [showTafsir] each verse stands on its own with a short tafsir under
/// it; otherwise a page's verses run on as one justified block that ends
/// each verse with its numbered rosette.
class MushafPage extends StatefulWidget {
  const MushafPage({
    super.key,
    required this.sura,
    required this.verses,
    required this.fontScale,
    this.onVerseTap,
    this.highlightVerse,
    this.bookmarkedVerses = const {},
    this.tintedVerses = const {},
    this.initialAyah,
    this.showTafsir = false,
    this.tafsir = Tafsir.muyassar,
    this.onPrintedPage,
  });

  final SuraDataModel sura;
  final List<String> verses;
  final double fontScale;

  /// Called with the zero-based verse index when a verse is tapped.
  final void Function(int index)? onVerseTap;

  /// Zero-based verse being recited right now, if this sura is playing. It is
  /// highlighted, and the text scrolls by itself to keep it in view.
  final int? highlightVerse;

  /// 1-based verses the reader has bookmarked; their rosettes are filled.
  final Set<int> bookmarkedVerses;

  /// 1-based verses the reader has highlighted, with their colours.
  final Map<int, Color> tintedVerses;

  /// Open at this 1-based verse instead of the saved reading position, e.g.
  /// when arriving from a juz, a bookmark or a search result.
  final int? initialAyah;

  /// A short tafsir under every verse.
  final bool showTafsir;

  /// Which tafsir [showTafsir] shows.
  final Tafsir tafsir;

  /// The printed page now at the top, each time scrolling stops there.
  final ValueChanged<int>? onPrintedPage;

  /// The basmala as written in the Uthmani text the verses come from.
  static const String basmala = 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ';

  /// At-Tawbah is the only sura that does not open with the basmala, and
  /// Al-Fatiha already carries it as its first verse.
  static bool showsBasmala(String suraId) {
    final id = int.tryParse(suraId);
    return id != 9 && id != 1;
  }

  /// Where the reader left this sura, as a verse index. 0 if never opened.
  static int savedPosition(String suraId) =>
      LocalStorageServices.getInt(PrefsKeys.suraPosition(suraId)) ?? 0;

  /// The marker over the verses of printed page [page].
  static Key pageMarkerKey(int page) => ValueKey('text-page-$page');

  /// The tafsir under 1-based verse [ayah].
  static Key tafsirKey(int ayah) => ValueKey('text-tafsir-$ayah');

  @override
  State<MushafPage> createState() => _MushafPageState();
}

/// The verses of one printed page, as zero-based indices [first, last].
@immutable
class _Group {
  const _Group(this.page, this.first, this.last);

  /// The printed page, or null when the page numbers are not loaded.
  final int? page;
  final int first;
  final int last;
}

class _MushafPageState extends State<MushafPage> {
  /// Verses per block when the page numbers are missing.
  static const int _fallbackGroup = 10;

  List<_Group> _groups = const [];

  /// The block the list opens at; it sits at the top of the screen, with the
  /// blocks before it above, out of sight.
  int _anchor = 0;

  /// The block whose top is on screen, last seen when scrolling stopped.
  int _top = 0;

  /// Bumped to rebuild the list at a new [_anchor].
  int _generation = 0;

  final Map<int, GlobalKey> _groupKeys = {};

  /// A block's paragraph, when its verses run on together.
  final Map<int, GlobalKey> _paragraphKeys = {};

  /// Each verse, when it stands on its own over its tafsir.
  final Map<int, GlobalKey> _verseKeys = {};
  final Map<int, TapGestureRecognizer> _recognizers = {};
  final GlobalKey _viewportKey = GlobalKey();
  final GlobalKey _centerKey = GlobalKey();

  Future<List<String>?>? _tafsirFuture;

  // The paper's colours, read once per build: the list builds its blocks
  // later, from contexts that cannot look them up.
  Color _ink = Colors.black;
  Color _frame = Colors.black;
  ScaffoldMessengerState? _messenger;

  int get _suraNumber => int.parse(widget.sura.suraID);

  @override
  void initState() {
    super.initState();
    _groups = _groupVerses();

    final requested = widget.initialAyah;
    final asked =
        requested != null &&
        requested >= 1 &&
        requested <= widget.verses.length;
    final verse = asked
        ? requested - 1
        : MushafPage.savedPosition(widget.sura.suraID);
    _anchor = _top = _groupOf(verse);
    if (widget.showTafsir) _loadTafsir();

    // The reader asked for this place; "continuing from page N" would be
    // wrong then.
    if (!asked && _anchor > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _announceResume());
    }
  }

  @override
  void didUpdateWidget(MushafPage old) {
    super.didUpdateWidget(old);
    if (!identical(old.verses, widget.verses) ||
        old.sura.suraID != widget.sura.suraID) {
      _groups = _groupVerses();
      _anchor = _top = _groupOf(MushafPage.savedPosition(widget.sura.suraID));
      _clearKeys();
      _generation++;
    }
    if (widget.showTafsir && (!old.showTafsir || old.tafsir != widget.tafsir)) {
      _loadTafsir();
    }
    final verse = widget.highlightVerse;
    if (verse != null && verse != old.highlightVerse) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _follow(verse));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  @override
  void dispose() {
    // The resume message belongs to this sura; do not leave it hanging over
    // whatever screen the reader goes to next.
    _messenger?.hideCurrentSnackBar();
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    super.dispose();
  }

  void _loadTafsir() {
    _tafsirFuture = TafsirService.forSura(widget.tafsir, _suraNumber);
  }

  /// The verses cut where the printed pages turn.
  List<_Group> _groupVerses() {
    final count = widget.verses.length;
    final meta = QuranMeta.instance;
    final groups = <_Group>[];
    var start = 0;
    int? page;
    for (var v = 0; v < count; v++) {
      final p = meta?.pageOf(VerseRef(_suraNumber, v + 1));
      final cut =
          v > start && (meta == null ? v - start == _fallbackGroup : p != page);
      if (cut) {
        groups.add(_Group(page, start, v - 1));
        start = v;
      }
      page = p;
    }
    if (count > 0) groups.add(_Group(page, start, count - 1));
    return groups;
  }

  int _groupOf(int verse) {
    for (var g = 0; g < _groups.length; g++) {
      if (verse <= _groups[g].last) return g;
    }
    return _groups.isEmpty ? 0 : _groups.length - 1;
  }

  /// Opens the list afresh with [group] at the top.
  void _jumpTo(int group) {
    setState(() {
      _anchor = _top = group;
      _clearKeys();
      _generation++;
    });
    _save(group);
  }

  void _announceResume() {
    if (!mounted) return;
    final page = _groups[_anchor].page ?? _anchor + 1;
    _messenger?.showSnackBar(
      SnackBar(
        // A snackbar with an action otherwise stays until dismissed.
        persist: false,
        duration: const Duration(seconds: 5),
        content: Text(context.l10n.resumedAtPage(page)),
        action: SnackBarAction(
          label: context.l10n.startFromBeginning,
          onPressed: () {
            if (mounted) _jumpTo(0);
          },
        ),
      ),
    );
  }

  void _clearKeys() {
    _groupKeys.clear();
    _paragraphKeys.clear();
    _verseKeys.clear();
  }

  /// Keeps zero-based [verse] in view while it is recited: the verse itself,
  /// not only its page, which can run to several screens.
  void _follow(int verse) {
    if (!mounted || verse < 0 || verse >= widget.verses.length) return;
    final group = _groupOf(verse);
    final key = widget.showTafsir ? _verseKeys[verse] : _paragraphKeys[group];
    final target = key?.currentContext;
    final box = target?.findRenderObject();
    if (target == null || box is! RenderBox || !box.attached) {
      _jumpTo(group);
      return;
    }
    Rect? rect;
    if (box is RenderParagraph) {
      final g = _groups[group];
      var start = 0;
      for (var v = g.first; v < verse; v++) {
        start += _verseLength(v);
      }
      final boxes = box.getBoxesForSelection(
        TextSelection(
          baseOffset: start,
          extentOffset: start + _verseLength(verse),
        ),
      );
      if (boxes.isNotEmpty) {
        rect = boxes
            .map((b) => b.toRect())
            .reduce((a, b) => a.expandToInclude(b));
      }
    }
    final viewport = RenderAbstractViewport.of(box);
    final position = Scrollable.of(target).position;
    // Scrolled so the verse's top is at the top, or its end at the bottom.
    final atTop = viewport.getOffsetToReveal(box, 0, rect: rect).offset;
    final atBottom = viewport.getOffsetToReveal(box, 1, rect: rect).offset;
    _top = group;
    if (position.pixels <= atTop && position.pixels >= atBottom) return;
    // A little of the verse before stays above it.
    final to = (atTop - position.viewportDimension * 0.15).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    position.animateTo(
      to,
      duration: AppDurations.slow,
      curve: Curves.easeInOut,
    );
  }

  /// How many characters verse [v] takes in its block's paragraph.
  int _verseLength(int v) => _verseSpans(context, v).fold(
    0,
    (sum, span) => sum + span.toPlainText(includePlaceholders: true).length,
  );

  /// Notes which block is at the top once the list comes to rest. Measured
  /// after the next layout: the scroll may have ended before the frame that
  /// draws its last step.
  bool _onScroll(ScrollNotification n) {
    if (n is! ScrollEndNotification || n.depth != 0) return false;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _noteTop())
      ..ensureVisualUpdate();
    return false;
  }

  void _noteTop() {
    if (!mounted) return;
    final viewport =
        _viewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (viewport == null || !viewport.attached) return;
    final top = viewport.localToGlobal(Offset.zero).dy + 1;
    int? below;
    for (final MapEntry(key: group, value: key) in _groupKeys.entries) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) continue;
      final y = box.localToGlobal(Offset.zero).dy;
      // The block that covers the top edge, or failing that the first below.
      if (y <= top && y + box.size.height > top) {
        below = group;
        break;
      }
      if (y > top && (below == null || group < below)) below = group;
    }
    if (below != null && below != _top) {
      _top = below;
      _save(below);
    }
  }

  void _save(int group) {
    if (group >= _groups.length) return;
    final g = _groups[group];
    // The verse feeds "Continue reading" and the page view's opening page.
    LocalStorageServices.setInt(
      PrefsKeys.suraPosition(widget.sura.suraID),
      g.first,
    );
    if (g.page case final page?) widget.onPrintedPage?.call(page);
  }

  TapGestureRecognizer _recognizerFor(int verse) => _recognizers.putIfAbsent(
    verse,
    () => TapGestureRecognizer()..onTap = () => widget.onVerseTap?.call(verse),
  );

  // Amiri Quran: a mushaf typeface that carries every Uthmani mark.
  TextStyle _bodyStyle(BuildContext context) => TextStyle(
    fontFamily: 'AmiriQuran',
    fontSize: 21 * widget.fontScale,
    height: 2.0,
    fontWeight: FontWeight.w500,
    color: _ink,
  );

  bool _isSajda(int verse) {
    final meta = QuranMeta.instance;
    return meta != null && meta.isSajda(VerseRef(_suraNumber, verse + 1));
  }

  /// "Page 5 · Juz 1 · Hizb 2" over the verses of a printed page.
  String _marker(BuildContext context, _Group g) {
    final l10n = context.l10n;
    final meta = QuranMeta.instance;
    final page = g.page;
    if (meta == null || page == null) return '';
    final ref = VerseRef(_suraNumber, g.first + 1);
    return '${l10n.textPageMarker(page)} · ${l10n.juzLabel(meta.juzOf(ref))} · '
        '${l10n.hizbLabel(meta.hizbOf(ref))}';
  }

  /// Verse [v] with its rosette, as spans to run on in a paragraph.
  List<InlineSpan> _verseSpans(BuildContext context, int v) {
    final highlighted = v == widget.highlightVerse;
    final tint = widget.tintedVerses[v + 1];
    return [
      TextSpan(
        text: '${widget.verses[v].trim()} ',
        recognizer: _recognizerFor(v),
        style: highlighted
            ? TextStyle(backgroundColor: _frame.withValues(alpha: 0.22))
            : tint != null
            ? TextStyle(backgroundColor: tint.withValues(alpha: 0.35))
            : null,
      ),
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: _VerseRosette(
          label: ArabicText.digits(v + 1),
          size: 26 * widget.fontScale,
          filled: widget.bookmarkedVerses.contains(v + 1),
        ),
      ),
      if (_isSajda(v))
        TextSpan(
          text: ' ۩',
          style: TextStyle(color: _frame),
        ),
      const TextSpan(text: '  '),
    ];
  }

  Widget _block(BuildContext context, int group) {
    final g = _groups[group];
    final body = _bodyStyle(context);
    final marker = _marker(context, g);

    return Column(
      key: _groupKeys.putIfAbsent(group, GlobalKey.new),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (marker.isNotEmpty)
          _PageMarker(key: MushafPage.pageMarkerKey(g.page!), label: marker),
        if (group == 0) _SuraHeader(sura: widget.sura, body: body),
        if (!widget.showTafsir)
          Text.rich(
            key: _paragraphKeys.putIfAbsent(group, GlobalKey.new),
            TextSpan(
              style: body,
              children: [
                for (var v = g.first; v <= g.last; v++)
                  ..._verseSpans(context, v),
              ],
            ),
            textAlign: TextAlign.justify,
            textDirection: TextDirection.rtl,
          )
        else
          for (var v = g.first; v <= g.last; v++) ...[
            Text.rich(
              key: _verseKeys.putIfAbsent(v, GlobalKey.new),
              TextSpan(style: body, children: _verseSpans(context, v)),
              textAlign: TextAlign.justify,
              textDirection: TextDirection.rtl,
            ),
            _TafsirLine(
              key: MushafPage.tafsirKey(v + 1),
              future: _tafsirFuture,
              verse: v,
              scale: widget.fontScale,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.verses.isEmpty || _groups.isEmpty) {
      return const SizedBox.shrink();
    }
    _ink = mushafInkColor(context);
    _frame = mushafFrameColor(context);
    const padding = EdgeInsets.symmetric(horizontal: AppSpacing.lg);

    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: ColoredBox(
        key: _viewportKey,
        color: mushafPaperColor(context),
        // The blocks before the one it opens at are built upward from it, so
        // it opens exactly there without measuring what comes first.
        child: CustomScrollView(
          key: ValueKey(_generation),
          center: _centerKey,
          slivers: [
            SliverPadding(
              padding: padding,
              sliver: SliverList.builder(
                itemCount: _anchor,
                itemBuilder: (context, i) => _block(context, _anchor - 1 - i),
              ),
            ),
            SliverPadding(
              key: _centerKey,
              padding: padding.copyWith(bottom: AppSpacing.xxl),
              sliver: SliverList.builder(
                itemCount: _groups.length - _anchor,
                itemBuilder: (context, i) => _block(context, _anchor + i),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where a printed page begins: a thin rule with the page, juz and hizb.
class _PageMarker extends StatelessWidget {
  const _PageMarker({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final frame = mushafFrameColor(context);
    final rule = Expanded(child: Divider(color: frame.withValues(alpha: 0.35)));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          rule,
          Flexible(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: context.texts.labelMedium?.copyWith(color: frame),
              ),
            ),
          ),
          rule,
        ],
      ),
    );
  }
}

/// The tafsir of one verse, in smaller type under it.
class _TafsirLine extends StatelessWidget {
  const _TafsirLine({
    super.key,
    required this.future,
    required this.verse,
    required this.scale,
  });

  final Future<List<String>?>? future;
  final int verse;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final frame = mushafFrameColor(context);
    final ink = mushafInkColor(context);
    final base = context.texts.bodyMedium;
    final style = base?.copyWith(
      fontSize: (base.fontSize ?? 14) * scale.clamp(1.0, 1.6),
      color: ink.withValues(alpha: 0.75),
      height: 1.7,
    );
    return FutureBuilder<List<String>?>(
      future: future,
      builder: (context, snap) {
        final String text;
        if (snap.connectionState != ConnectionState.done) {
          text = '…';
        } else if (snap.data case final list? when verse < list.length) {
          // Al-Sa'di explains a group of verses at once: show it once, after
          // the last verse of the group.
          if (!TafsirService.isPassageEnd(list, verse)) {
            return const SizedBox.shrink();
          }
          text = list[verse];
        } else {
          text = TafsirService.supported
              ? context.l10n.tafsirUnavailable
              : context.l10n.tafsirUnavailableWeb;
        }
        return Container(
          margin: const EdgeInsets.only(top: AppSpacing.xs),
          padding: const EdgeInsetsDirectional.only(start: AppSpacing.md),
          decoration: BoxDecoration(
            border: BorderDirectional(
              start: BorderSide(color: frame.withValues(alpha: 0.4), width: 3),
            ),
          ),
          child: Text(text, textDirection: TextDirection.rtl, style: style),
        );
      },
    );
  }
}

class _SuraHeader extends StatelessWidget {
  const _SuraHeader({required this.sura, required this.body});

  final SuraDataModel sura;
  final TextStyle body;

  @override
  Widget build(BuildContext context) {
    final frame = mushafFrameColor(context);
    final ink = mushafInkColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.sm,
            horizontal: AppSpacing.lg,
          ),
          decoration: BoxDecoration(
            color: frame.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: frame.withValues(alpha: 0.5)),
          ),
          child: Column(
            children: [
              Text(
                'سُورَةُ ${sura.suraNameAR}',
                textDirection: TextDirection.rtl,
                style: context.texts.titleLarge?.copyWith(color: frame),
              ),
              const SizedBox(height: 2),
              Text(
                '${sura.suraNameEN} · ${sura.suraVersesNumber}',
                style: context.texts.labelMedium?.copyWith(
                  color: ink.withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
        ),
        if (MushafPage.showsBasmala(sura.suraID)) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(
            MushafPage.basmala,
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: body.copyWith(
              color: frame,
              fontWeight: FontWeight.w700,
              height: 1.8,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
      ],
    );
  }
}

/// The numbered rosette that closes each verse.
class _VerseRosette extends StatelessWidget {
  const _VerseRosette({
    required this.label,
    required this.size,
    this.filled = false,
  });

  final String label;
  final double size;

  /// Filled for a bookmarked verse.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final frame = mushafFrameColor(context);

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? frame : frame.withValues(alpha: 0.12),
        border: Border.all(color: frame, width: 1.2),
      ),
      child: Text(
        label,
        textDirection: TextDirection.rtl,
        style: TextStyle(
          fontFamily: 'Plex',
          // Never under 11, even at the smallest text size.
          fontSize: (size * 0.44).clamp(11, double.infinity),
          fontWeight: FontWeight.w700,
          color: filled ? mushafPaperColor(context) : frame,
          height: 1,
        ),
      ),
    );
  }
}
