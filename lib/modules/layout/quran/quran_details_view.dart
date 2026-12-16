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
import 'widgets/mushaf_page.dart';
import '../../../core/utils/l10n_ext.dart';

/// Which failure occurred, so the message can be localized at render time
/// rather than baked into state as English.
enum _Err { noSura, loadFailed }

class QuranDetailsView extends StatefulWidget {
  static const String routeName = '/quran-details';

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

  /// Reading with every bar hidden, page alone on screen like the print.
  bool _focused = false;

  void _setFocused(bool on) {
    setState(() => _focused = on);
    FocusMode.on.value = on;
    SystemChrome.setEnabledSystemUIMode(
      on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  @override
  void dispose() {
    _pageShown.dispose();
    if (_focused) {
      FocusMode.on.value = false;
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  /// Tells the reader once that a tap on the page hides the bars.
  void _maybeShowFocusHint() {
    if (LocalStorageServices.getBool(PrefsKeys.focusHintShown) ?? false) return;
    LocalStorageServices.setBool(PrefsKeys.focusHintShown, true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.focusHint)));
    });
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
        _maybeShowFocusHint();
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

  /// The Quran text size, changed without leaving the page being read.
  Future<void> _pickTextSize() async {
    final cubit = context.read<SettingsCubit>();
    // On the page view anything under 100% looks the same as 100%, because a
    // page is always set to fill the screen, so the slider starts there.
    final mushaf = cubit.state.mushafView;
    final min = mushaf ? 1.0 : SettingsState.minFontScale;
    await showFittedSheet<void>(
      context,
      builder: (context) => BlocBuilder<SettingsCubit, SettingsState>(
        bloc: cubit,
        buildWhen: (a, b) => a.quranFontScale != b.quranFontScale,
        builder: (context, state) => SafeArea(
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
                  context.l10n.quranTextSize,
                  style: context.texts.titleMedium,
                ),
                if (mushaf) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    context.l10n.mushafTextSizeHint,
                    style: context.texts.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ],
                Row(
                  children: [
                    const Icon(Icons.text_decrease),
                    Expanded(
                      child: Slider(
                        value: state.quranFontScale.clamp(
                          min,
                          SettingsState.maxFontScale,
                        ),
                        min: min,
                        max: SettingsState.maxFontScale,
                        divisions: ((SettingsState.maxFontScale - min) * 10)
                            .round(),
                        label: '${(state.quranFontScale * 100).round()}%',
                        onChanged: cubit.setQuranFontScale,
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
                    if (ready && mushaf)
                      IconButton(
                        tooltip: context.l10n.goToPage,
                        icon: const Icon(Icons.find_in_page_outlined),
                        onPressed: _askForPage,
                      ),
                    if (ready)
                      IconButton(
                        tooltip: context.l10n.quranTextSize,
                        icon: const Icon(Icons.format_size),
                        onPressed: _pickTextSize,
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

    return BlocBuilder<SettingsCubit, SettingsState>(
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
              builder: (context, _) => MushafPage(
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
              ),
            );
          },
        );
      },
    );
  }
}
