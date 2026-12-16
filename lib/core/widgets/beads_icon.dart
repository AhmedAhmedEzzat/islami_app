import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Prayer beads, for the Adhkar tab: a ring of beads closed by a tassel.
/// Takes its size and colour from the surrounding [IconTheme], like an [Icon].
class BeadsIcon extends StatelessWidget {
  const BeadsIcon({super.key, this.filled = false});

  /// Solid beads for the selected tab, outlined otherwise.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final size = theme.size ?? 24;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _BeadsPainter(
          color: theme.color ?? DefaultTextStyle.of(context).style.color!,
          filled: filled,
        ),
      ),
    );
  }
}

class _BeadsPainter extends CustomPainter {
  const _BeadsPainter({required this.color, required this.filled});

  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.07
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final bead = Paint()
      ..color = color
      ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = s * 0.07
      ..isAntiAlias = true;

    final centre = Offset(s * 0.5, s * 0.42);
    final ring = s * 0.3;
    final r = s * 0.075;
    // Ten beads round the ring, with a gap at the bottom where it is tied.
    const count = 10;
    for (var i = 0; i < count; i++) {
      final a = math.pi / 2 + (i + 1) * (2 * math.pi / (count + 2));
      final p = centre + Offset(math.cos(a), math.sin(a)) * ring;
      canvas.drawCircle(p, r, bead);
    }
    // The knot, the tassel line and the end bead.
    final knot = centre + Offset(0, ring);
    canvas.drawCircle(knot, r * 1.15, bead);
    canvas.drawLine(
      knot + Offset(0, r * 1.15),
      Offset(s * 0.5, s * 0.86),
      stroke,
    );
    canvas.drawCircle(Offset(s * 0.5, s * 0.9), r * 0.8, bead);
  }

  @override
  bool shouldRepaint(_BeadsPainter old) =>
      old.color != color || old.filled != filled;
}
