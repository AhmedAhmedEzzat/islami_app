import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/prefs_keys.dart';
import '../../../core/services/shared_prefs_helper.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/text_prompt_dialog.dart';
import '../../../core/utils/app_format.dart';
import '../../../core/utils/l10n_ext.dart';

class TasbehView extends StatefulWidget {
  const TasbehView({super.key, this.embedded = false});

  /// True inside another screen's tab, which supplies the page header.
  final bool embedded;

  /// Keys used by the widget tests, so they do not depend on layout or copy.
  static const counterKey = Key('tasbeh-counter');
  static const countValueKey = Key('tasbeh-count-value');
  static const roundsKey = Key('tasbeh-rounds');
  static const undoKey = Key('tasbeh-undo');
  static const resetKey = Key('tasbeh-reset');
  static const resetConfirmKey = Key('tasbeh-reset-confirm');

  @override
  State<TasbehView> createState() => _TasbehViewState();
}

class _TasbehViewState extends State<TasbehView> {
  /// The classic sequence after prayer, each said 33 times, one after the
  /// other.
  static const List<String> classic = [
    'سُبْحَانَ اللَّه',
    'الْـحَمْدُ لِلَّه',
    'اللَّهُ أَكْبَر',
  ];

  static const List<int> targetChoices = [33, 99, 100, 1000];

  int counter = 0;
  int index = 0;
  int rounds = 0;

  /// Counts in a round.
  int target = 33;

  /// Adhkar the user added, after the classic three.
  List<String> custom = [];

  /// Every count today, across all adhkar, and which day that is.
  int today = 0;
  String _day = _todayKey();

  /// The dhikr of the round just completed, so undo can step back into it.
  /// Cleared once the selection or target changes, when that round is no
  /// longer what "back" means.
  int? _lastRound;

  /// Starts a new day's total if midnight has passed. True if it did.
  bool _rollDay() {
    if (_todayKey() == _day) return false;
    _day = _todayKey();
    today = 0;
    return true;
  }

  List<String> get azkar => [...classic, ...custom];

  static String _todayKey() {
    final d = DateTime.now();
    return '${d.year}-${d.month}-${d.day}';
  }

  @override
  void initState() {
    super.initState();
    // The count used to be lost on every tab switch and every restart.
    counter = LocalStorageServices.getInt(PrefsKeys.tasbehCount) ?? 0;
    rounds = LocalStorageServices.getInt(PrefsKeys.tasbehRounds) ?? 0;
    target = LocalStorageServices.getInt(PrefsKeys.tasbehTarget) ?? 33;
    custom = LocalStorageServices.getStringList(PrefsKeys.tasbehCustom) ?? [];
    index = (LocalStorageServices.getInt(PrefsKeys.tasbehZikrIndex) ?? 0).clamp(
      0,
      azkar.length - 1,
    );
    today =
        LocalStorageServices.getString(PrefsKeys.tasbehTodayDate) == _todayKey()
        ? LocalStorageServices.getInt(PrefsKeys.tasbehToday) ?? 0
        : 0;
  }

  /// Saves at once, cancelling a save that was waiting.
  void _persist() {
    _saveTimer?.cancel();
    _saveTimer = null;
    LocalStorageServices.setInt(PrefsKeys.tasbehCount, counter);
    LocalStorageServices.setInt(PrefsKeys.tasbehZikrIndex, index);
    LocalStorageServices.setInt(PrefsKeys.tasbehRounds, rounds);
    LocalStorageServices.setInt(PrefsKeys.tasbehToday, today);
    LocalStorageServices.setString(PrefsKeys.tasbehTodayDate, _day);
  }

  Timer? _saveTimer;

  /// Counting writes once the taps pause, not five values on every tap.
  void _persistSoon() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), _persist);
  }

  @override
  void dispose() {
    if (_saveTimer != null) _persist();
    super.dispose();
  }

  void _increment() {
    setState(() {
      // A new day starts a new total, even with the screen left open.
      _rollDay();
      counter++;
      today++;
      if (counter >= target) {
        counter = 0;
        rounds++;
        _lastRound = index;
        // The classic three follow one another; the user's own stay put.
        if (index < classic.length) index = (index + 1) % classic.length;
        HapticFeedback.heavyImpact();
      } else if (counter % 33 == 0) {
        // Every 33 within a longer round, as on a string of 33 beads.
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.selectionClick();
      }
    });
    _persistSoon();
  }

  /// Steps back one count, rolling back across a completed round if needed.
  void _undo() {
    if (counter == 0 && _lastRound == null) return;
    setState(() {
      // Yesterday's taps are not taken off today's total.
      if (!_rollDay() && today > 0) today--;
      if (counter > 0) {
        counter--;
      } else {
        rounds--;
        index = _lastRound!;
        _lastRound = null;
        counter = target - 1;
      }
    });
    _persistSoon();
  }

  Future<void> _pickTarget() async {
    final picked = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.tasbehTarget),
        children: [
          for (final t in targetChoices)
            ListTile(
              title: Text('$t'),
              trailing: t == target
                  ? Icon(Icons.check, color: context.colors.primary)
                  : null,
              onTap: () => Navigator.pop(context, t),
            ),
        ],
      ),
    );
    if (picked == null || picked == target) return;
    setState(() {
      target = picked;
      _lastRound = null;
      // Already at the new, lower target: that round is complete.
      if (counter >= target) {
        counter = 0;
        rounds++;
        if (index < classic.length) index = (index + 1) % classic.length;
      }
    });
    LocalStorageServices.setInt(PrefsKeys.tasbehTarget, target);
    _persist();
  }

  Future<void> _addZikr() async {
    final text = await showTextPrompt(
      context,
      title: context.l10n.tasbehAdd,
      confirm: context.l10n.qadaAdd,
      hint: context.l10n.tasbehAddHint,
      maxLength: 80,
      textDirection: TextDirection.rtl,
    );
    if (text == null || text.isEmpty || azkar.contains(text)) return;
    setState(() {
      _lastRound = null;
      custom = [...custom, text];
      index = azkar.length - 1;
      counter = 0;
    });
    LocalStorageServices.setStringList(PrefsKeys.tasbehCustom, custom);
    _persist();
  }

  Future<void> _removeZikr(int i) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(context.l10n.tasbehRemove(azkar[i])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _lastRound = null;
      custom = [...custom]..removeAt(i - classic.length);
      if (index == i) {
        index = 0;
        counter = 0;
      } else if (index > i) {
        index--;
      }
    });
    LocalStorageServices.setStringList(PrefsKeys.tasbehCustom, custom);
    _persist();
  }

  Future<void> _confirmReset() async {
    final shouldReset = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.resetTasbehTitle),
        content: Text(context.l10n.resetTasbehBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            key: TasbehView.resetConfirmKey,
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.reset),
          ),
        ],
      ),
    );

    if (shouldReset != true) return;
    setState(() {
      counter = 0;
      index = 0;
      rounds = 0;
      _lastRound = null;
    });
    _persist();
  }

  void _selectZikr(int value) {
    setState(() {
      _lastRound = null;
      index = value;
      counter = 0;
    });
    _persist();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final l10n = context.l10n;

    final body = Column(
      children: [
        // One row of adhkar that scrolls sideways, so the counter keeps the
        // rest of the screen however many the user adds.
        SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            children: [
              for (var i = 0; i < azkar.length; i++)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                  child: Center(
                    child: GestureDetector(
                      // The user's own adhkar can be removed with a long press.
                      onLongPress: i < classic.length
                          ? null
                          : () => _removeZikr(i),
                      child: ChoiceChip(
                        selected: i == index,
                        onSelected: (_) => _selectZikr(i),
                        label: Text(azkar[i], textDirection: TextDirection.rtl),
                      ),
                    ),
                  ),
                ),
              Center(
                child: ActionChip(
                  avatar: const Icon(Icons.add, size: 18),
                  label: Text(l10n.tasbehAdd),
                  onPressed: _addZikr,
                ),
              ),
            ],
          ),
        ),
        // Everything between the adhkar and the buttons counts a tap.
        Expanded(
          child: _CounterArea(
            key: TasbehView.counterKey,
            counter: counter,
            total: target,
            zikr: azkar[index],
            onTap: _increment,
            footer: [
              Text(
                key: TasbehView.roundsKey,
                l10n.roundsCompleted(rounds),
                textAlign: TextAlign.center,
                style: context.texts.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                l10n.tasbehToday(_todayKey() == _day ? today : 0),
                textAlign: TextAlign.center,
                style: context.texts.labelMedium?.copyWith(
                  color: scheme.primary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.tasbehTapAnywhere,
                textAlign: TextAlign.center,
                style: context.texts.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        // Wraps onto a second line on a narrow phone or with a large font.
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.md,
            children: [
              TextButton.icon(
                key: TasbehView.undoKey,
                onPressed: (counter == 0 && _lastRound == null) ? null : _undo,
                icon: const Icon(Icons.undo),
                label: Text(l10n.undo),
              ),
              TextButton.icon(
                onPressed: _pickTarget,
                icon: const Icon(Icons.flag_outlined),
                label: Text(l10n.tasbehTargetValue(target)),
              ),
              TextButton.icon(
                key: TasbehView.resetKey,
                onPressed: _confirmReset,
                icon: const Icon(Icons.refresh),
                label: Text(l10n.reset),
              ),
            ],
          ),
        ),
      ],
    );
    if (widget.embedded) return body;
    return AppBackground(title: l10n.tasbehTitle, child: body);
  }
}

/// The tap target: the whole middle of the screen, with the ring drawn as
/// large as the space allows. The adhkar above and the buttons below stay
/// outside it, so they are never swallowed by a count.
class _CounterArea extends StatefulWidget {
  const _CounterArea({
    super.key,
    required this.counter,
    required this.total,
    required this.zikr,
    required this.onTap,
    required this.footer,
  });

  final int counter;
  final int total;
  final String zikr;
  final VoidCallback onTap;
  final List<Widget> footer;

  @override
  State<_CounterArea> createState() => _CounterAreaState();
}

class _CounterAreaState extends State<_CounterArea> {
  /// The ring sinks a little under the finger, like a real bead being moved.
  bool _pressed = false;

  void _press(bool down) {
    if (_pressed != down) setState(() => _pressed = down);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final counter = widget.counter;
    final total = widget.total;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      button: true,
      label: context.l10n.countOf(counter, total),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final side = (constraints.maxWidth * 0.78)
                .clamp(140.0, 340.0)
                .clamp(0.0, constraints.maxHeight * 0.66)
                .toDouble();
            final ring = AnimatedScale(
              scale: _pressed && !reduceMotion ? 0.97 : 1,
              duration: const Duration(milliseconds: 90),
              curve: Curves.easeOut,
              child: SizedBox.square(
                dimension: side,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // A soft disc behind the numbers that deepens under the
                    // finger.
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 90),
                      margin: EdgeInsets.all(side * 0.08),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _pressed
                            ? scheme.primaryContainer
                            : scheme.primaryContainer.withValues(alpha: 0.35),
                      ),
                    ),
                    SizedBox.expand(
                      child: TweenAnimationBuilder<double>(
                        duration: reduceMotion
                            ? Duration.zero
                            : AppDurations.fast,
                        curve: Curves.easeOut,
                        tween: Tween(begin: 0, end: counter / total),
                        builder: (context, value, _) =>
                            CircularProgressIndicator(
                              value: value,
                              strokeWidth: 14,
                              strokeCap: StrokeCap.round,
                              backgroundColor: scheme.surfaceContainerHighest,
                            ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.all(side * 0.18),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.zikr,
                              textDirection: TextDirection.rtl,
                              style: context.texts.titleMedium?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              key: TasbehView.countValueKey,
                              AppFormat.number(context, counter),
                              style: context.texts.displayMedium?.copyWith(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              context.l10n.ofTotal(total),
                              style: context.texts.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
            return Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ring,
                    const SizedBox(height: AppSpacing.md),
                    SizedBox(
                      width: constraints.maxWidth,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: widget.footer,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
