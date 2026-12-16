import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'sakina_word_path.dart';

/// The Sakina mark: the word سكينة in Kufi letters.
///
/// The launcher icon and the native splash are drawn from the same outline by
/// tool/generate_brand_assets.py, and this painter draws it in the app from
/// sakina_word_path.dart, so the word needs no font or image to load. That
/// matters for share cards, which are captured as soon as they are built.
class SakinaMark extends CustomPainter {
  const SakinaMark({required this.color});

  final Color color;

  /// Height of the word as a share of its width.
  static const double aspect = sakinaWordAspect;

  static final Path _unit = _build();

  static Path _build() {
    final p = Path();
    final v = sakinaWordPath;
    var i = 0;
    while (i < v.length) {
      switch (v[i++].toInt()) {
        case 0:
          p.moveTo(v[i], v[i + 1]);
          i += 2;
        case 1:
          p.lineTo(v[i], v[i + 1]);
          i += 2;
        case 2:
          p.quadraticBezierTo(v[i], v[i + 1], v[i + 2], v[i + 3]);
          i += 4;
        case 3:
          p.cubicTo(v[i], v[i + 1], v[i + 2], v[i + 3], v[i + 4], v[i + 5]);
          i += 6;
        default:
          p.close();
      }
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Fit the word inside the box and centre it.
    final width = size.height / aspect < size.width
        ? size.height / aspect
        : size.width;
    final dx = (size.width - width) / 2;
    final dy = (size.height - width * aspect) / 2;
    // Column-major scale by width, then move by (dx, dy).
    final matrix = Float64List.fromList([
      width, 0, 0, 0, //
      0, width, 0, 0, //
      0, 0, 1, 0, //
      dx, dy, 0, 1, //
    ]);
    canvas.drawPath(
      _unit.transform(matrix),
      Paint()
        ..color = color
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(SakinaMark old) => old.color != color;
}
