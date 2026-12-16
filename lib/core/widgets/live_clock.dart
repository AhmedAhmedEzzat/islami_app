import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Rebuilds only [builder]'s part of the screen once a second, with the time.
///
/// A countdown in seconds used to tick the whole screen around it: every
/// card on Home and the Prayer tab was rebuilt sixty times a minute. Wrapped
/// in this, only the countdown is, and the screen itself can move on once a
/// minute. It pauses while its tab is hidden (TickerMode off), as the tabs
/// did.
class LiveClock extends StatefulWidget {
  const LiveClock({super.key, required this.now, required this.builder});

  /// The time to show until the first tick, normally the time the screen
  /// around it was built with, so both agree on the first frame.
  final DateTime now;
  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  State<LiveClock> createState() => _LiveClockState();
}

class _LiveClockState extends State<LiveClock> {
  late DateTime _now = widget.now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !TickerMode.valuesOf(context).enabled) return;
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void didUpdateWidget(LiveClock old) {
    super.didUpdateWidget(old);
    if (widget.now.isAfter(_now)) _now = widget.now;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _now);
}

/// Whether [a] and [b] fall in different minutes, which is as often as a
/// screen that shows times to the minute needs to rebuild.
bool minuteChanged(DateTime a, DateTime b) =>
    a.minute != b.minute ||
    a.hour != b.hour ||
    a.day != b.day ||
    a.month != b.month ||
    a.year != b.year;
