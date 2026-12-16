import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/constants.dart';
import '../../../core/constants/prefs_keys.dart';
import '../../../core/services/khatma.dart';
import '../../../core/services/mushaf_layout.dart';
import '../../../core/services/quran_meta.dart';
import '../../../core/services/quran_service.dart';
import '../../../core/services/reading_stats.dart';
import '../../../core/services/recent_suras.dart';
import '../../../core/services/review_prompt.dart';
import '../../../core/services/shared_prefs_helper.dart';
import '../../../core/state/bookmarks_cubit.dart';
import '../../../core/state/verse_notes_cubit.dart';
import '../../../core/state/quran_player_cubit.dart';
import '../../../core/state/quran_player_state.dart';
import '../../../core/state/settings_cubit.dart';
import '../../../core/state/settings_state.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/fitted_sheet.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/text_prompt_dialog.dart';
import '../../../models/quran_open_request.dart';
import '../../../models/sura_data_model.dart';
import '../layout_scope.dart';
import 'widgets/madani_mushaf.dart';
import 'widgets/verse_sheet.dart';
import 'widgets/quran_player_bar.dart';
import 'widgets/reading_sheet.dart';
import 'widgets/mushaf_page.dart';
import '../../../core/utils/app_format.dart';
import '../../../core/utils/l10n_ext.dart';
import '../../../core/services/reader_prefs.dart';

import 'package:flutter/rendering.dart' show RenderProxyBox;

/// Which failure occurred, so the message can be localized at render time
/// rather than baked into state as English.
enum _Err { noSura, loadFailed }

class QuranDetailsView extends StatefulWidget {
  static const String routeName = '/quran-details';

  /// The "Aa" button that opens the reading sheet.
  static const Key readingKey = Key('quran-reading-settings');

  /// The Tafsir button in the reader's top bar.
  static const Key tafsirKey = Key('quran-reader-tafsir');

  /// The guide to reading the tafsir, shown once and from the menu.
  static const Key guideKey = Key('quran-reader-guide');

  const QuranDetailsView({super.key});

  @override
  State<QuranDetailsView> createState() => _QuranDetailsViewState();
}

class _QuranDetailsViewState extends State<QuranDetailsView> {
  List<String> _verses = [];
  bool _isLoading = true;
  _Err? _error;

  /// The sura on screen. In the mushaf it follows the pages as they turn.
  SuraDataModel? _sura;
  int? _initialAyah;
  int? _initialPage;

  final GlobalKey<MadaniMushafState> _mushafKey = GlobalKey();
  MushafLayout? _layout;

  /// The mushaf page on screen, 1-based.
  int _page = 1;

  /// [_page] for the title bar alone: turning a page updates the page number
  /// there without rebuilding the reader and the page it shows.
  final ValueNotifier<int> _pageShown = ValueNotifier(1);

  /// Reading with the floating bars hidden, page alone on screen like the
  /// print.
  bool _focused = false;

  /// How tall the floating bars are, so the page sits between them and no
  /// line is hidden. Kept while the bars are hidden, so tapping the page
  /// does not move the text.
  double? _topBarHeight;
  double? _bottomBarHeight;

  void _onBarSize(bool top, Size size) {
    if (_focused) return;
    final old = top ? _topBarHeight : _bottomBarHeight;
    if (old != null && (old - size.height).abs() < 0.5) return;
    setState(() {
      if (top) {
        _topBarHeight = size.height;
      } else {
        _bottomBarHeight = size.height;
      }
    });
  }

  void _setFocused(bool on) {
    setState(() => _focused = on);
    FocusMode.immersive.value = on;
    SystemChrome.setEnabledSystemUIMode(
      on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  /// The tab bar steps aside while a mushaf page is open, so the page has
  /// the whole screen; the floating bar's back button brings it back.
  bool _navHidden = false;

  void _syncNav(bool hide) {
    if (hide == _navHidden) return;
    _navHidden = hide;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) FocusMode.on.value = _navHidden;
    });
  }

  /// Night after Isha follows the clock while the reader stays open: once a
  /// minute it checks whether Isha or Fajr has come, and redraws if so.
  Timer? _nightClock;
  bool? _wasNight;

  @override
  void initState() {
    super.initState();
    _watchNight();
  }

  void _watchNight() {
    _nightClock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted || !ReaderPrefs.autoNight) {
        _wasNight = null;
        return;
      }
      final night = ReaderPrefs.isNight(
        context.read<SettingsCubit>().state,
        DateTime.now(),
      );
      if (_wasNight != null && night != _wasNight) ReaderPrefs.refresh();
      _wasNight = night;
    });
  }

  @override
  void dispose() {
    _nightClock?.cancel();
    _pageShown.dispose();
    if (_navHidden) FocusMode.on.value = false;
    if (_focused) {
      FocusMode.immersive.value = false;
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  /// Shows the reader's guide the first time a mushaf page opens: how to
  /// read the tafsir and how to read full screen.
  void _maybeShowGuide() {
    if (LocalStorageServices.getBool(PrefsKeys.readerGuideShown) ?? false) {
      return;
    }
    LocalStorageServices.setBool(PrefsKeys.readerGuideShown, true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showGuide();
    });
  }

  Future<void> _showGuide() async {
    final tryIt = await showDialog<bool>(
      context: context,
      builder: (context) => const _ReaderGuide(),
    );
    if (tryIt == true && mounted) await _openPageTafsir();
  }

  /// The tafsir of the verse being recited when it is on this page, or else
  /// of the page's first verse; the sheet then steps on verse by verse.
  Future<void> _openPageTafsir() async {
    final layout = _layout;
    if (layout == null) return;
    final player = context.read<QuranPlayerCubit>().state;
    final playing = int.tryParse(player.suraId ?? '');
    final ayah = player.ayah ?? 0;
    if (playing != null && ayah > 0) {
      final ref = VerseRef(playing, ayah);
      if (layout.pageOf(ref) == _page) return _openVerse(ref);
    }
    return _openVerse(layout.firstWord(_page).verse);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The sura arrives as a route argument, so this is the earliest point we
    // can read it. It used to be loaded from build(), which fired a setState
    // during a build pass on every rebuild.
    if (_sura != null) return;

    final args = ModalRoute.of(context)?.settings.arguments;
    final sura = QuranOpenRequest.suraOf(args);
    if (sura == null) {
      setState(() {
        _error = _Err.noSura;
        _isLoading = false;
      });
      return;
    }
    _sura = sura;
    _initialAyah = QuranOpenRequest.ayahOf(args);
    _initialPage = QuranOpenRequest.pageOf(args);
    _load(sura.suraID);
  }

  Future<void> _load(String suraId) async {
    try {
      final (verses, layout, _) = await (
        QuranService.loadSura(suraId),
        MushafLayout.load(),
        QuranMeta.load(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _verses = verses;
        _layout = layout;
        final ayah = (_initialAyah ?? MushafPage.savedPosition(suraId) + 1)
            .clamp(1, verses.length);
        _page =
            _initialPage ??
            _resumePage(layout, int.parse(suraId)) ??
            layout.pageOf(VerseRef(int.parse(suraId), ayah));
        _pageShown.value = _page;
        // The flowing view has no pages; it opens at the page's first verse.
        if (_initialPage != null && _initialAyah == null) {
          final first = layout.firstWord(_page);
          if ('${first.sura}' == suraId) _initialAyah = first.ayah;
        }
        _isLoading = false;
      });
      // The opening page is read as much as any page turned to.
      if (context.read<SettingsCubit>().state.mushafView) {
        _noteKhatma(_page, null);
        _maybeShowGuide();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _Err.loadFailed;
        _isLoading = false;
      });
    }
  }

  static SuraDataModel _model(int sura) => Constants.suraDataLists[sura - 1];

  /// Counts [page] (and [facing]) towards the khatma. True when that
  /// completes it. Finishing today's portion is a good moment to ask for a
  /// rating.
  bool _noteKhatma(int page, int? facing) {
    // One after the other: both write the same day's list.
    unawaited(
      ReadingStats.notePage(page)
          .then((_) => facing == null ? null : ReadingStats.notePage(facing)),
    );
    final leftBefore =
        Khatma.notifier.value?.pagesLeftToday(DateTime.now()) ?? 0;
    final completed =
        Khatma.notePage(page) || (facing != null && Khatma.notePage(facing));
    if (leftBefore > 0 &&
        Khatma.notifier.value?.pagesLeftToday(DateTime.now()) == 0) {
      unawaited(ReviewPrompt.noteGoodMoment());
    }
    return completed;
  }

  /// The page last read, if [sura] is on it and no verse was asked for. More
  /// exact than the saved verse, which may have begun on the page before.
  int? _resumePage(MushafLayout layout, int sura) {
    if (_initialAyah != null) return null;
    final last = LocalStorageServices.getInt(PrefsKeys.lastMushafPage);
    if (last == null || last < 1 || last > MushafLayout.pageCount) return null;
    return layout.surasOn(last).contains(sura) ? last : null;
  }

  void _onPageChanged(int page, [int? facing]) {
    final layout = _layout;
    if (layout == null) return;
    final suras = layout.surasOn(page);
    final current = int.parse(_sura!.suraID);
    // Stay with the sura being read while it is still on the page, so a page
    // shared by two suras does not flip the title back and forth.
    final shown = suras.contains(current) ? current : suras.first;

    LocalStorageServices.setInt(PrefsKeys.lastMushafPage, page);
    if (_noteKhatma(page, facing)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${context.l10n.khatmaComplete}. ${context.l10n.khatmaCompleteBody}',
          ),
        ),
      );
    }
    // Each sura on the page remembers its first verse here, for "continue
    // reading" and for reopening the sura at this page. A sura always starts
    // on a fresh line, so no line holds two.
    final seen = <int>{};
    for (final line in layout.page(page)) {
      final first = line.first;
      if (first == null || !seen.add(first.sura)) continue;
      LocalStorageServices.setInt(
        PrefsKeys.suraPosition('${first.sura}'),
        first.ayah - 1,
      );
    }

    _page = page;
    _pageShown.value = page;
    // Only a new sura changes anything beyond the page number in the title.
    if (shown != current) {
      final model = _model(shown);
      RecentSuras.remember(model);
      QuranService.loadSura('$shown').then((v) {
        if (mounted) setState(() => _verses = v);
      });
      setState(() => _sura = model);
    }
  }

  /// The text view scrolled to printed page [page]: the page view, the
  /// title and "Continue reading" go on from the same place.
  void _onTextPage(int page) {
    LocalStorageServices.setInt(PrefsKeys.lastMushafPage, page);
    _page = page;
    _pageShown.value = page;
  }

  Future<void> _openVerse(VerseRef verse) async {
    final verses = await QuranService.loadSura('${verse.sura}');
    if (!mounted || verse.ayah > verses.length) return;
    VerseSheet.show(
      context,
      sura: _model(verse.sura),
      ayah: verse.ayah,
      text: verses[verse.ayah - 1],
    );
  }

  void _openFlowingVerse(int index) {
    final sura = _sura;
    if (sura == null || index < 0 || index >= _verses.length) return;
    VerseSheet.show(context, sura: sura, ayah: index + 1, text: _verses[index]);
  }

  Future<void> _switchView(bool mushaf) async {
    final layout = _layout;
    final sura = _sura;
    if (layout == null || sura == null) return;
    if (mushaf) {
      // Open the mushaf where the flowing text was left.
      final ayah = (MushafPage.savedPosition(sura.suraID) + 1).clamp(
        1,
        _verses.length,
      );
      _page = layout.pageOf(VerseRef(int.parse(sura.suraID), ayah));
      _pageShown.value = _page;
    } else {
      // And the flowing text at the top of the page that was showing.
      final first = layout
          .page(_page)
          .firstWhere(
            (l) => l.sura == int.parse(sura.suraID) && l.first != null,
          )
          .first!;
      _initialAyah = first.ayah;
    }
    context.read<SettingsCubit>().setMushafView(mushaf);
  }

  /// Everything about how the page looks, without leaving it: paper,
  /// brightness, night after Isha, and the text size.
  Future<void> _openReadingSheet() async {
    final cubit = context.read<SettingsCubit>();
    final guide = await showFittedSheet<bool>(
      context,
      builder: (context) => ReadingSheet(
        cubit: cubit,
        onShowGuide: () => Navigator.pop(context, true),
      ),
    );
    if (guide == true && mounted) await _showGuide();
  }

  Future<void> _askForPage() async {
    final text = await showTextPrompt(
      context,
      title: context.l10n.goToPage,
      confirm: context.l10n.go,
      hint: context.l10n.goToPageHint,
      numeric: true,
      maxLength: 3,
    );
    final page = int.tryParse(text ?? '');
    if (page == null || page < 1 || page > MushafLayout.pageCount) return;
    _mushafKey.currentState?.goTo(page);
  }

  @override
  Widget build(BuildContext context) {
    final sura = _sura;
    final mushaf = context.select<SettingsCubit, bool>(
      (c) => c.state.mushafView,
    );
    final ready = sura != null && !_isLoading && _error == null;

    final focused = _focused && mushaf && ready;
    _syncNav(mushaf && ready);
    if (mushaf && ready) return _buildReader(sura);

    return BlocListener<QuranPlayerCubit, QuranPlayerState>(
      // Recitation that plays on into the next sura takes the screen with it,
      // so the player bar, the title and the flowing text follow.
      listenWhen: (a, b) =>
          b.suraId != null && a.suraId != b.suraId && a.suraId == _sura?.suraID,
      listener: (context, player) => _followRecitation(player.suraId!),
      child: PopScope(
        // Back leaves focus mode before it leaves the page.
        canPop: !focused,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && focused) _setFocused(false);
        },
        child: Scaffold(
          appBar: focused
              ? null
              : AppBar(
                  title: sura == null
                      ? Text(context.l10n.quranTitle)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.isArabic
                                  ? sura.suraNameAR
                                  : sura.suraNameEN,
                            ),
                            if (ready && mushaf)
                              ValueListenableBuilder<int>(
                                valueListenable: _pageShown,
                                builder: (context, page, _) => Text(
                                  context.l10n.mushafPageTitle(page),
                                  style: context.texts.labelMedium?.copyWith(
                                    color: context.colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                  actions: [
                    if (ready)
                      IconButton(
                        key: QuranDetailsView.readingKey,
                        tooltip: context.l10n.readingSettings,
                        icon: const _AaIcon(),
                        onPressed: _openReadingSheet,
                      ),
                    if (ready)
                      IconButton(
                        tooltip: mushaf
                            ? context.l10n.flowingViewTooltip
                            : context.l10n.mushafViewTooltip,
                        icon: Icon(
                          mushaf
                              ? Icons.text_fields
                              : Icons.auto_stories_outlined,
                        ),
                        onPressed: () => _switchView(!mushaf),
                      ),
                    if (ready)
                      IconButton(
                        tooltip: context.l10n.shareSura,
                        icon: const Icon(Icons.share_outlined),
                        onPressed: () => SharePlus.instance.share(
                          ShareParams(
                            text:
                                '${sura.suraNameAR} (${sura.suraNameEN})\n\n'
                                '${_verses.join('\n')}',
                          ),
                        ),
                      ),
                  ],
                ),
          body: Column(
            children: [
              Expanded(
                child: focused
                    ? SafeArea(bottom: false, child: _buildBody(mushaf))
                    : _buildBody(mushaf),
              ),
              if (sura != null && _error == null && !focused)
                QuranPlayerBar(sura: sura),
            ],
          ),
        ),
      ),
    );
  }

  /// The page view: the page fills the screen and the bars float over it,
  /// shown or hidden with a tap anywhere on the page.
  Widget _buildReader(SuraDataModel sura) {
    final l10n = context.l10n;
    final shown = !_focused;
    return BlocListener<QuranPlayerCubit, QuranPlayerState>(
      listenWhen: (a, b) =>
          b.suraId != null && a.suraId != b.suraId && a.suraId == _sura?.suraID,
      listener: (context, player) => _followRecitation(player.suraId!),
      child: PopScope(
        // Back shows the bars again before it leaves the page.
        canPop: !_focused,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _focused) _setFocused(false);
        },
        child: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: _Dimmed(
                  child: ValueListenableBuilder<int>(
                    // Night after Isha can change the paper too.
                    valueListenable: ReaderPrefs.changes,
                    builder: (context, _, page) => ColoredBox(
                      color: mushafPaperColor(context),
                      child: page,
                    ),
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: _topBarHeight ?? _barEstimate(context, true),
                        bottom:
                            _bottomBarHeight ?? _barEstimate(context, false),
                      ),
                      child: SafeArea(
                        top: false,
                        bottom: false,
                        child: MushafPaperScope(child: _buildMushaf()),
                      ),
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                top: 0,
                start: 0,
                end: 0,
                child: _FloatingBar(
                  shown: shown,
                  fromTop: true,
                  onSize: (size) => _onBarSize(true, size),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: MaterialLocalizations.of(context)
                            .backButtonTooltip,
                        icon: const BackButtonIcon(),
                        onPressed: () => Navigator.maybePop(context),
                      ),
                      Expanded(
                        child: ValueListenableBuilder<int>(
                          valueListenable: _pageShown,
                          builder: (context, page, _) => Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                context.isArabic
                                    ? sura.suraNameAR
                                    : sura.suraNameEN,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.texts.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _pageLine(page),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.texts.labelMedium?.copyWith(
                                  color: context.colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Tooltip(
                        message: l10n.tafsirButtonTooltip,
                        child: TextButton.icon(
                          key: QuranDetailsView.tafsirKey,
                          onPressed: _openPageTafsir,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                            ),
                          ),
                          icon: const Icon(Icons.menu_book_outlined, size: 20),
                          label: Text(l10n.tafsirButton),
                        ),
                      ),
                      IconButton(
                        key: QuranDetailsView.readingKey,
                        tooltip: l10n.readingSettings,
                        icon: const _AaIcon(),
                        onPressed: _openReadingSheet,
                      ),
                      PopupMenuButton<int>(
                        tooltip: l10n.moreOptions,
                        onSelected: (choice) => switch (choice) {
                          0 => _switchView(false),
                          2 => _askForPage(),
                          3 => _showGuide(),
                          _ => _sharePage(sura),
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 2,
                            child: ListTile(
                              leading: const Icon(Icons.find_in_page_outlined),
                              title: Text(l10n.goToPage),
                            ),
                          ),
                          PopupMenuItem(
                            value: 0,
                            child: ListTile(
                              leading: const Icon(Icons.text_fields),
                              title: Text(l10n.flowingViewTooltip),
                            ),
                          ),
                          PopupMenuItem(
                            value: 1,
                            child: ListTile(
                              leading: const Icon(Icons.share_outlined),
                              title: Text(l10n.sharePage),
                            ),
                          ),
                          PopupMenuItem(
                            value: 3,
                            child: ListTile(
                              leading: const Icon(Icons.help_outline),
                              title: Text(l10n.readerGuideMenu),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              PositionedDirectional(
                bottom: 0,
                start: 0,
                end: 0,
                child: _FloatingBar(
                  shown: shown,
                  fromTop: false,
                  onSize: (size) => _onBarSize(false, size),
                  padding: EdgeInsets.zero,
                  child: QuranPlayerBar(sura: sura, floating: true),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A first guess at a bar's height, for the frame before it is measured.
  double _barEstimate(BuildContext context, bool top) {
    final insets = MediaQuery.viewPaddingOf(context);
    return top ? insets.top + 72 : insets.bottom + 80;
  }

  /// "Page 293 · Juz 15" for the floating bar.
  String _pageLine(int page) {
    final l10n = context.l10n;
    final meta = QuranMeta.instance;
    final layout = _layout;
    final pageText = AppFormat.digits(context, l10n.mushafPageTitle(page));
    if (meta == null || layout == null) return pageText;
    final juz = meta.juzOf(layout.firstWord(page).verse);
    return '$pageText · ${AppFormat.digits(context, l10n.juzLabel(juz))}';
  }

  /// Shares the verses of the open sura that are on the page in view, not
  /// the whole sura.
  void _sharePage(SuraDataModel sura) {
    final layout = _layout;
    if (layout == null) return;
    final number = int.parse(sura.suraID);
    final ayahs = <int>{
      for (final line in layout.page(_page))
        if (line.sura == number && line.first != null)
          for (var a = line.first!.ayah; a <= line.last!.ayah; a++) a,
    }.toList()..sort();
    if (ayahs.isEmpty) return;
    final text = [
      for (final a in ayahs)
        if (a <= _verses.length) '${_verses[a - 1]} ﴿$a﴾',
    ].join(' ');
    SharePlus.instance.share(
      ShareParams(
        text:
            '$text\n\n${sura.suraNameAR} ${ayahs.first}-${ayahs.last} · '
            '${context.l10n.mushafPageTitle(_page)}',
      ),
    );
  }

  Future<void> _followRecitation(String suraId) async {
    final number = int.tryParse(suraId);
    if (number == null ||
        number < 1 ||
        number > Constants.suraDataLists.length) {
      return;
    }
    final verses = await QuranService.loadSura(suraId);
    if (!mounted) return;
    final model = _model(number);
    setState(() {
      _sura = model;
      _verses = verses;
      _initialAyah = 1;
    });
    RecentSuras.remember(model);
  }

  Widget _buildBody(bool mushaf) {
    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(color: context.colors.primary),
      );
    }

    if (_error != null) {
      return AppStateMessage(
        icon: Icons.error_outline,
        message: _error == _Err.noSura
            ? context.l10n.noSuraSelected
            : context.l10n.suraLoadError,
        onRetry: _sura == null
            ? null
            : () {
                setState(() {
                  _isLoading = true;
                  _error = null;
                });
                _load(_sura!.suraID);
              },
      );
    }

    if (_verses.isEmpty) {
      return AppStateMessage(
        icon: Icons.menu_book_outlined,
        message: context.l10n.noSuraText,
      );
    }

    return mushaf ? _buildMushaf() : _buildFlowing();
  }

  Widget _buildMushaf() {
    return BlocBuilder<QuranPlayerCubit, QuranPlayerState>(
      // Only the verse matters here; position ticks would rebuild the whole
      // page several times a second.
      buildWhen: (a, b) => a.suraId != b.suraId || a.ayah != b.ayah,
      builder: (context, player) {
        final sura = int.tryParse(player.suraId ?? '');
        final ayah = player.ayah ?? 0;
        return BlocBuilder<BookmarksCubit, List<Bookmark>>(
          builder: (context, _) {
            final bookmarks = context.read<BookmarksCubit>();
            final tints = {
              for (final n in context.watch<VerseNotesCubit>().state)
                if (n.color != null) n.verse: n.color!.color,
            };
            return MadaniMushaf(
              key: _mushafKey,
              layout: _layout!,
              initialPage: _page,
              onPageChanged: _onPageChanged,
              onVerseTap: _openVerse,
              highlight: sura != null && ayah > 0 ? VerseRef(sura, ayah) : null,
              isBookmarked: bookmarks.isBookmarked,
              verseTint: (verse) => tints[verse],
              onTapPage: () => _setFocused(!_focused),
            );
          },
        );
      },
    );
  }

  Widget _buildFlowing() {
    final sura = _sura!;
    final suraNumber = int.parse(sura.suraID);

    // Paper, brightness and night after Isha apply here as on the page view.
    return _Dimmed(
      child: MushafPaperScope(
        child: BlocBuilder<SettingsCubit, SettingsState>(
          buildWhen: (a, b) => a.quranFontScale != b.quranFontScale,
          builder: (context, settings) {
            return BlocBuilder<QuranPlayerCubit, QuranPlayerState>(
              // Only the verse matters here; position ticks would rebuild the
              // whole page several times a second.
              buildWhen: (a, b) => a.suraId != b.suraId || a.ayah != b.ayah,
              builder: (context, player) {
                final playingAyah = player.isLoaded(sura.suraID)
                    ? player.ayah
                    : null;
                return BlocBuilder<BookmarksCubit, List<Bookmark>>(
                  builder: (context, _) => ValueListenableBuilder<int>(
                    valueListenable: ReaderPrefs.changes,
                    builder: (context, _, _) => MushafPage(
                      key: ValueKey(sura.suraID),
                      sura: sura,
                      verses: _verses,
                      fontScale: settings.quranFontScale,
                      onVerseTap: _openFlowingVerse,
                      highlightVerse: (playingAyah ?? 0) > 0
                          ? playingAyah! - 1
                          : null,
                      bookmarkedVerses: context.read<BookmarksCubit>().versesIn(
                        suraNumber,
                      ),
                      tintedVerses: context.watch<VerseNotesCubit>().tintsIn(
                        suraNumber,
                      ),
                      initialAyah: _initialAyah,
                      showTafsir: ReaderPrefs.textTafsir,
                      tafsir: VerseSheet.savedTafsir(),
                      onPrintedPage: _onTextPage,
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// The bar over the page: a rounded card that slides away when the reader
/// taps the page, and back on the next tap.
class _FloatingBar extends StatelessWidget {
  const _FloatingBar({
    required this.shown,
    required this.fromTop,
    required this.child,
    this.onSize,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
  });

  final bool shown;
  final bool fromTop;
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// The bar's full height, system inset included, after each layout.
  final ValueChanged<Size>? onSize;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final bar = SafeArea(
      top: fromTop,
      bottom: !fromTop,
      child: IgnorePointer(
        ignoring: !shown,
        child: AnimatedSlide(
          offset: shown ? Offset.zero : Offset(0, fromTop ? -1.4 : 1.4),
          duration: reduce ? Duration.zero : AppDurations.normal,
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: shown ? 1 : 0,
            duration: reduce ? Duration.zero : AppDurations.normal,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Material(
                color: context.colors.surfaceContainerHigh.withValues(
                  alpha: 0.96,
                ),
                elevation: 3,
                shadowColor: Colors.black26,
                borderRadius: BorderRadius.circular(AppRadius.md),
                clipBehavior: Clip.antiAlias,
                child: Padding(padding: padding, child: child),
              ),
            ),
          ),
        ),
      ),
    );
    final report = onSize;
    return report == null ? bar : _SizeReporter(onSize: report, child: bar);
  }
}

/// Tells its owner its size after layout, when it changes.
class _SizeReporter extends SingleChildRenderObjectWidget {
  const _SizeReporter({required this.onSize, required super.child});

  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReporter(onSize);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSizeReporter renderObject,
  ) => renderObject.onSize = onSize;
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onSize);

  ValueChanged<Size> onSize;
  Size? _last;

  @override
  void performLayout() {
    super.performLayout();
    if (size == _last) return;
    _last = size;
    final reported = size;
    WidgetsBinding.instance.addPostFrameCallback((_) => onSize(reported));
  }
}

/// How to read the tafsir and how to read full screen, in three lines.
class _ReaderGuide extends StatelessWidget {
  const _ReaderGuide();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget step(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: context.colors.primaryContainer,
            foregroundColor: context.colors.onPrimaryContainer,
            child: Icon(icon, size: 20),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(text, style: context.texts.bodyMedium)),
        ],
      ),
    );
    return AlertDialog(
      key: QuranDetailsView.guideKey,
      icon: const Icon(Icons.menu_book_outlined),
      title: Text(l10n.readerGuideTitle),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          step(Icons.touch_app_outlined, l10n.readerGuideHold),
          step(Icons.auto_stories_outlined, l10n.readerGuideButton),
          step(Icons.fullscreen, l10n.readerGuideTap),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.readerGuideDone),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.readerGuideTry),
        ),
      ],
    );
  }
}

/// Dims the page by the reader's brightness choice, for reading at night.
class _Dimmed extends StatelessWidget {
  const _Dimmed({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: ReaderPrefs.changes,
    builder: (context, _, page) {
      final dim = 1 - ReaderPrefs.brightness;
      return Stack(
        fit: StackFit.passthrough,
        children: [
          page!,
          if (dim > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(color: Colors.black.withValues(alpha: dim)),
              ),
            ),
        ],
      );
    },
    child: child,
  );
}

/// The "Aa" mark the plan uses for the reading sheet.
class _AaIcon extends StatelessWidget {
  const _AaIcon();

  @override
  Widget build(BuildContext context) => Text(
    'Aa',
    textDirection: TextDirection.ltr,
    style: TextStyle(
      fontFamily: 'Plex',
      fontSize: 18,
      fontWeight: FontWeight.w600,
      color: IconTheme.of(context).color,
      height: 1,
    ),
  );
}
