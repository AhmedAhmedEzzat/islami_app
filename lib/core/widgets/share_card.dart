import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/app_tokens.dart';
import '../utils/l10n_ext.dart';
import 'sakina_mark.dart';

/// How the text on a share card is set.
enum ShareCardFont {
  /// The mushaf's own typeface, for verses of the Quran.
  quran,

  /// The app's Arabic typeface, for adhkar, hadith and greetings.
  text,
}

/// Renders text onto a designed card and shares it as a PNG, the way people
/// post verses, adhkar and greetings: a preview first, then the share sheet.
///
/// The card always carries its source, so a shared hadith or dhikr can be
/// checked by whoever receives it.
abstract final class ShareCard {
  static Future<void> show(
    BuildContext context, {
    required String text,
    required String citation,
    String? heading,
    String? translation,
    ShareCardFont font = ShareCardFont.text,
    String fileName = 'sakina_card',
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => _PreviewDialog(
        card: ShareCardFace(
          text: text,
          citation: citation,
          heading: heading,
          translation: translation,
          font: font,
        ),
        citation: citation,
        fileName: fileName,
      ),
    );
  }
}

class _PreviewDialog extends StatefulWidget {
  const _PreviewDialog({
    required this.card,
    required this.citation,
    required this.fileName,
  });

  final ShareCardFace card;
  final String citation;
  final String fileName;

  @override
  State<_PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends State<_PreviewDialog> {
  final GlobalKey _boundary = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final render =
          _boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      // 3x so the image is crisp when posted.
      final image = await render.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${widget.fileName}.png');
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], text: widget.citation),
      );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // A long hadith scrolls in the preview; the image holds all of it.
            Flexible(
              child: SingleChildScrollView(
                child: RepaintBoundary(key: _boundary, child: widget.card),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.l10n.cancel),
                ),
                const SizedBox(width: AppSpacing.sm),
                FilledButton.icon(
                  onPressed: _busy ? null : _share,
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.share),
                  label: Text(context.l10n.shareVerse),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The card itself. Fixed colours rather than theme colours, so the image
/// looks the same whichever mode the sender's phone is in.
class ShareCardFace extends StatelessWidget {
  const ShareCardFace({
    super.key,
    required this.text,
    required this.citation,
    this.heading,
    this.translation,
    this.font = ShareCardFont.text,
  });

  final String text;
  final String citation;
  final String? heading;
  final String? translation;
  final ShareCardFont font;

  static const Color green = Color(0xFF1F6B57);
  static const Color paper = Color(0xFFFAF8F3);
  static const Color ink = Color(0xFF0F3328);

  @override
  Widget build(BuildContext context) {
    final quran = font == ShareCardFont.quran;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: green, width: 3),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (heading != null) ...[
            Text(
              heading!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Janna',
                fontSize: 20,
                color: green,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          Text(
            text,
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: quran ? 'AmiriQuran' : 'Janna',
              fontSize: quran ? 22 : 18,
              height: quran ? 2.0 : 1.8,
              color: ink,
            ),
          ),
          if (translation != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              translation!,
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 13, height: 1.5, color: ink),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Text(
            citation,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Janna',
              fontSize: 13,
              color: green,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 44,
                height: 18,
                child: CustomPaint(painter: SakinaMark(color: green)),
              ),
              SizedBox(width: AppSpacing.xs),
              Text(
                'Sakina',
                style: TextStyle(
                  fontFamily: 'Janna',
                  fontSize: 11,
                  color: green,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
