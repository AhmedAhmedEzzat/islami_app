import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sakina/core/widgets/live_clock.dart';

void main() {
  test('minuteChanged tells a new minute from a new second', () {
    final at = DateTime(2026, 3, 1, 12, 30, 5);
    expect(minuteChanged(at, at.add(const Duration(seconds: 50))), isFalse);
    expect(minuteChanged(at, at.add(const Duration(seconds: 55))), isTrue);
    expect(minuteChanged(at, DateTime(2026, 3, 2, 12, 30, 5)), isTrue);
  });

  testWidgets('only the clock is rebuilt each second', (tester) async {
    var outer = 0;
    var inner = 0;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          outer++;
          return LiveClock(
            now: DateTime(2026),
            builder: (context, now) {
              inner++;
              return const SizedBox();
            },
          );
        },
      ),
    );
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(outer, 1);
    expect(inner, 4);
  });

  testWidgets('a hidden clock does not tick', (tester) async {
    var inner = 0;
    await tester.pumpWidget(
      TickerMode(
        enabled: false,
        child: LiveClock(
          now: DateTime(2026),
          builder: (context, now) {
            inner++;
            return const SizedBox();
          },
        ),
      ),
    );
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(inner, 1);
  });
}
