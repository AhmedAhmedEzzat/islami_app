import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/constants/constants.dart';
import '../../core/state/now_playing.dart';
import '../../core/state/quran_player_cubit.dart';
import '../../core/state/quran_player_state.dart';
import '../../core/state/radio_cubit.dart';
import '../../core/state/radio_state.dart';
import '../../models/quran_open_request.dart';
import '../../models/radio_channel.dart';
import '../../core/services/hadeth_service.dart';
import '../../core/services/recent_suras.dart';
import '../../models/sura_data_model.dart';
import '../home/home_view.dart';
import '../more/more_view.dart';
import '../../core/services/prayer_notification_service.dart';
import '../../models/zikr_model.dart';
import 'azkar/azkar_tab_view.dart';
import 'azkar/azkar_view.dart';
import 'hadeth/hadeth_details_view.dart';
import 'layout_scope.dart';
import 'quran/quran_details_view.dart';
import 'quran/quran_view.dart';
import 'radio/radio_view.dart';
import 'tab_navigator.dart';
import 'time/time_view.dart';
import 'widgets/now_playing_bar.dart';
import '../../core/utils/l10n_ext.dart';
import '../../core/widgets/beads_icon.dart';

class LayoutView extends StatefulWidget {
  static const String routeName = '/layout';

  const LayoutView({super.key});

  @override
  State<LayoutView> createState() => _LayoutViewState();
}

class _LayoutViewState extends State<LayoutView>
    with SingleTickerProviderStateMixin {
  int _selectedIndex = AppTab.home;

  /// A short fade as one tab gives way to another, so the switch feels soft
  /// rather than a hard cut.
  late final AnimationController _tabFade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );

  /// Made once: a CurvedAnimation listens to [_tabFade] until disposed, so
  /// one made in build was a listener left behind on every rebuild.
  late final CurvedAnimation _tabOpacity = CurvedAnimation(
    parent: _tabFade,
    curve: Curves.easeOut,
  );

  void _fadeInTab() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    _tabFade.forward(from: 0);
  }

  // Order must match AppTab.
  static const List<Widget> _roots = [
    HomeView(),
    QuranView(),
    TimeView(),
    AzkarTabView(),
    MoreView(),
  ];

  late final List<GlobalKey<NavigatorState>> _navKeys = List.generate(
    _roots.length,
    (_) => GlobalKey<NavigatorState>(),
  );

  late final List<TabRouteObserver> _observers = List.generate(
    _roots.length,
    (_) => TabRouteObserver(),
  );

  /// A tab is built the first time it is opened and kept alive afterwards.
  ///
  /// IndexedStack alone would build all five at launch, which would start the
  /// prayer-times ticker and ask for location before the user ever opens the
  /// Time tab.
  late final List<bool> _visited = List.generate(
    _roots.length,
    (i) => i == AppTab.home,
  );

  @override
  void initState() {
    super.initState();
    // canPop below is read by the framework before a predictive-back gesture
    // starts, so it must never be stale.
    for (final observer in _observers) {
      observer.addListener(_onRouteChanged);
    }
    PrayerNotificationService.tapped.addListener(_onNotificationTap);
    // A tap that launched the app arrived before this screen existed.
    WidgetsBinding.instance.addPostFrameCallback((_) => _onNotificationTap());
  }

  /// Opens the screen that goes with a tapped notification.
  void _onNotificationTap() {
    final tap = PrayerNotificationService.tapped.value;
    if (tap == null || !mounted) return;
    PrayerNotificationService.tapped.value = null;
    switch (tap.kind) {
      case AlertKind.morningAdhkar || AlertKind.eveningAdhkar:
        _selectTab(AppTab.azkar);
        _withNavigator(AppTab.azkar, (navigator) {
          navigator
            ..popUntil((route) => route.isFirst)
            ..push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    const AzkarView(chapterId: FeaturedAzkar.morningEvening),
              ),
            );
        });
      case AlertKind.kahf:
        _openSura(Constants.suraDataLists[17]);
      case AlertKind.prayer:
        // The adhan's own adhkar, with the dua after it, over the prayer times.
        _selectTab(AppTab.prayer);
        _withNavigator(AppTab.prayer, (navigator) {
          navigator
            ..popUntil((route) => route.isFirst)
            ..push(
              MaterialPageRoute<void>(
                builder: (_) => const AzkarView(chapterId: FeaturedAzkar.adhan),
              ),
            );
        });
      case AlertKind.reminder:
        _selectTab(AppTab.prayer);
      case AlertKind.dhikr:
        _selectTab(AppTab.azkar);
      case AlertKind.dailyHadith:
        // The hadith the notification showed, over Home. Tapped the same
        // day, that is the one Home shows too.
        _selectTab(AppTab.home);
        HadethService.loadAll().then((all) {
          final hadeth = HadethService.ofDay(all, tap.day ?? DateTime.now());
          if (hadeth == null || !mounted) return;
          _withNavigator(AppTab.home, (navigator) {
            navigator
              ..popUntil((route) => route.isFirst)
              ..push(
                MaterialPageRoute<void>(
                  builder: (_) => HadethDetailsView(hadeth: hadeth),
                ),
              );
          });
        });
      case AlertKind.khatma:
        // Home holds the khatma card, with today's pages and a Read button.
        _selectTab(AppTab.home);
      default:
        _selectTab(AppTab.home);
    }
  }

  @override
  void dispose() {
    _tabOpacity.dispose();
    _tabFade.dispose();
    PrayerNotificationService.tapped.removeListener(_onNotificationTap);
    for (final observer in _observers) {
      observer
        ..removeListener(_onRouteChanged)
        ..dispose();
    }
    super.dispose();
  }

  void _onRouteChanged() {
    if (!mounted) return;
    // The observers fire didPush while the tab navigators are building their
    // initial routes, so a bare setState here would run during build.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      return;
    }
    setState(() {});
  }

  NavigatorState? get _activeNavigator => _navKeys[_selectedIndex].currentState;

  /// Only let the app close from Home with nothing pushed on it.
  bool get _canPopApp =>
      _selectedIndex == AppTab.home &&
      !(_navKeys[AppTab.home].currentState?.canPop() ?? false);

  void _handlePop(bool didPop) {
    if (didPop) return;
    final navigator = _activeNavigator;
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
      return;
    }
    _fadeInTab();
    setState(() => _selectedIndex = AppTab.home);
  }

  void _selectTab(int index) {
    if (index == _selectedIndex) return;
    _fadeInTab();
    setState(() {
      _visited[index] = true;
      _selectedIndex = index;
    });
  }

  /// Runs [action] on [tab]'s navigator, waiting a frame if the tab is being
  /// built for the first time and its navigator does not exist yet.
  void _withNavigator(int tab, void Function(NavigatorState navigator) action) {
    final navigator = _navKeys[tab].currentState;
    if (navigator != null) {
      action(navigator);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = _navKeys[tab].currentState;
      if (navigator != null) action(navigator);
    });
  }

  /// Opens [sura] in the Quran tab, from wherever the request came from.
  void _openSura(SuraDataModel sura, {int? ayah, int? page}) {
    _selectTab(AppTab.quran);
    // Already looking at it — pushing again would stack a duplicate.
    if (ayah == null &&
        page == null &&
        _observers[AppTab.quran].showsSura(sura.suraID)) {
      return;
    }
    RecentSuras.remember(sura);
    _withNavigator(AppTab.quran, (navigator) {
      navigator
        ..popUntil((route) => route.isFirst)
        ..pushNamed(
          QuranDetailsView.routeName,
          arguments: QuranOpenRequest(sura, ayah: ayah, page: page),
        );
    });
  }

  void _onDestinationSelected(int index) {
    if (index == _selectedIndex) {
      // Re-tapping the active tab returns it to its root.
      _navKeys[index].currentState?.popUntil((route) => route.isFirst);
      return;
    }
    _selectTab(index);
  }

  void _openNowPlaying(NowPlaying playing) {
    if (playing.source == NowPlayingSource.radio) {
      // Radio lives under More. If it is open on another tab, go there.
      for (var tab = 0; tab < _roots.length; tab++) {
        if (_observers[tab].showsRoute(RadioView.routeName)) {
          _selectTab(tab);
          return;
        }
      }
      _selectTab(AppTab.more);
      _withNavigator(AppTab.more, (navigator) {
        navigator
          ..popUntil((route) => route.isFirst)
          ..push(
            MaterialPageRoute<void>(
              settings: const RouteSettings(name: RadioView.routeName),
              builder: (_) => const RadioView(),
            ),
          );
      });
      return;
    }

    final id = int.tryParse(playing.suraId ?? '');
    if (id == null || id < 1 || id > Constants.suraDataLists.length) return;
    final sura = Constants.suraDataLists[id - 1];
    if (_observers[AppTab.quran].showsSura(sura.suraID)) {
      _selectTab(AppTab.quran);
      return;
    }
    final ayah = playing.ayah;
    _openSura(sura, ayah: (ayah ?? 0) > 0 ? ayah : null);
  }

  @override
  Widget build(BuildContext context) {
    // Read above the Scaffold, which hides them from its body.
    final systemBottom = MediaQuery.paddingOf(context).bottom;
    final systemViewBottom = MediaQuery.viewPaddingOf(context).bottom;
    return PopScope(
      // A single PopScope for the whole layout: IndexedStack keeps offstage
      // tabs mounted, so one per tab would all register at once and a hidden
      // tab could swallow the back gesture.
      canPop: _canPopApp,
      onPopInvokedWithResult: (didPop, _) => _handlePop(didPop),
      child: LayoutScope(
        selectTab: _selectTab,
        openSura: _openSura,
        child: Scaffold(
          body: _FocusBuilder(
            selectedTab: _selectedIndex,
            // With a bottom bar set, the Scaffold takes the system navigation
            // bar's inset away from the body. While reading with nothing at
            // the bottom, give the inset back, or the reader's own bottom
            // bar would sit under the phone's back and home buttons.
            builder: (context, bottom, body) {
              final data = MediaQuery.of(context);
              return MediaQuery(
                data: bottom == _Bottom.nothing
                    ? data.copyWith(
                        padding: data.padding.copyWith(bottom: systemBottom),
                        viewPadding: data.viewPadding.copyWith(
                          bottom: systemViewBottom,
                        ),
                      )
                    : data,
                child: body!,
              );
            },
            child: FadeTransition(
              opacity: _tabOpacity,
              child: IndexedStack(
                index: _selectedIndex,
                children: [
                  for (var i = 0; i < _roots.length; i++)
                    if (_visited[i])
                      // Hidden tabs stay built but still: no animations, and
                      // their listeners know they are not the one on screen.
                      TickerMode(
                        enabled: i == _selectedIndex,
                        child: TabNavigator(
                          navigatorKey: _navKeys[i],
                          observer: _observers[i],
                          root: _roots[i],
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                ],
              ),
            ),
          ),
          bottomNavigationBar: _FocusBuilder(
            selectedTab: _selectedIndex,
            builder: (context, bottom, bar) => AnimatedSize(
              duration: AppDurations.normal,
              curve: Curves.easeInOut,
              child: switch (bottom) {
                _Bottom.tabs => bar!,
                // The radio keeps its controls while the tabs step aside;
                // recitation has its own in the reader.
                _Bottom.nowPlaying => SafeArea(
                  top: false,
                  child: _buildNowPlaying(),
                ),
                _Bottom.nothing => const SizedBox(width: double.infinity),
              },
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildNowPlaying(),
                NavigationBar(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: _onDestinationSelected,
                  destinations: [
                    NavigationDestination(
                      icon: const Icon(Icons.home_outlined),
                      selectedIcon: const Icon(Icons.home),
                      label: context.l10n.tabHome,
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.menu_book_outlined),
                      selectedIcon: const Icon(Icons.menu_book),
                      label: context.l10n.tabQuran,
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.access_time_outlined),
                      selectedIcon: const Icon(Icons.access_time_filled),
                      label: context.l10n.tabPrayer,
                    ),
                    NavigationDestination(
                      icon: const BeadsIcon(),
                      selectedIcon: const BeadsIcon(filled: true),
                      label: context.l10n.tabAzkar,
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.apps_outlined),
                      selectedIcon: const Icon(Icons.apps),
                      label: context.l10n.tabMore,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNowPlaying() {
    return BlocBuilder<QuranPlayerCubit, QuranPlayerState>(
      builder: (context, quran) {
        return BlocBuilder<RadioCubit, RadioState>(
          builder: (context, radio) {
            final playing = deriveNowPlaying(
              quran: quran,
              radio: radio,
              suraTitle: (id) {
                final index = int.tryParse(id);
                if (index == null ||
                    index < 1 ||
                    index > Constants.suraDataLists.length) {
                  return context.l10n.quranTitle;
                }
                final sura = Constants.suraDataLists[index - 1];
                return context.isArabic ? sura.suraNameAR : sura.suraNameEN;
              },
              stationTitle: (index) => RadioChannel.channels[index].name,
            );

            // Hide it when the page already on screen owns this player, so
            // the sura's own seek bar is not duplicated.
            final visible = _observers[_selectedIndex];
            final alreadyVisible =
                (playing?.source == NowPlayingSource.recitation &&
                    visible.showsSura(playing?.suraId)) ||
                (playing?.source == NowPlayingSource.radio &&
                    visible.showsRoute(RadioView.routeName));

            return NowPlayingBar(
              nowPlaying: alreadyVisible ? null : playing,
              onTap: () => playing == null ? null : _openNowPlaying(playing),
              onTogglePlay: () {
                if (playing == null) return;
                if (playing.source == NowPlayingSource.radio) {
                  final index = radio.currentIndex;
                  if (index != null) context.read<RadioCubit>().toggle(index);
                } else {
                  context.read<QuranPlayerCubit>().togglePlayPause();
                }
              },
              onStop: () {
                if (playing == null) return;
                if (playing.source == NowPlayingSource.radio) {
                  context.read<RadioCubit>().stop();
                } else {
                  context.read<QuranPlayerCubit>().stop();
                }
              },
            );
          },
        );
      },
    );
  }
}

/// What the bottom of the layout shows.
enum _Bottom { tabs, nowPlaying, nothing }

/// Works out [_Bottom] from the reading mode, the tab on screen and the radio.
class _FocusBuilder extends StatelessWidget {
  const _FocusBuilder({
    required this.selectedTab,
    required this.builder,
    required this.child,
  });

  final int selectedTab;
  final Widget Function(BuildContext context, _Bottom bottom, Widget? child)
  builder;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radioOn = context.select<RadioCubit, bool>(
      (c) => c.state.currentIndex != null,
    );
    return ListenableBuilder(
      listenable: Listenable.merge([FocusMode.on, FocusMode.immersive]),
      child: child,
      builder: (context, child) {
        // A reader left open on the Quran tab must not hide the tabs of
        // another tab, e.g. one a notification opened.
        final reading = FocusMode.on.value && selectedTab == AppTab.quran;
        final bottom = !reading
            ? _Bottom.tabs
            : radioOn && !FocusMode.immersive.value
            ? _Bottom.nowPlaying
            : _Bottom.nothing;
        return builder(context, bottom, child);
      },
    );
  }
}
