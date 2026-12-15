import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/share_card.dart';

/// Renders a verse onto a designed card and shares it as a PNG, the way
/// people post verses to social media.
abstract final class VerseImageShare {
  static Future<void> share(
    BuildContext context, {
    required String text,
    required String citation,
  }) => ShareCard.show(
    context,
    text: text,
    citation: citation,
    font: ShareCardFont.quran,
    fileName: 'sakina_verse',
  );
}
