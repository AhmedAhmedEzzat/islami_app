import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../../core/utils/l10n_ext.dart';

/// Page shell for the main tabs: the page colour and one header style, the
/// title at the start with any actions at the end. No photographs: plain
/// surfaces keep text readable and the screens calm.
class AppBackground extends StatelessWidget {
  const AppBackground({
    super.key,
    required this.child,
    this.title,
    this.actions,
  });

  /// Rendered as the page heading in the themed text style.
  final String? title;

  final List<Widget>? actions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;

    // Material rather than a plain coloured Container: ListTile and InkWell
    // paint their ripples on the nearest Material ancestor, and a ColoredBox
    // in between hides them (Flutter asserts on exactly this).
    return Material(
      color: scheme.surface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    // The same screen can be a tab root or a pushed page;
                    // only the pushed one needs a way back.
                    if (ModalRoute.of(context)?.canPop ?? false)
                      const BackButton(),
                    Expanded(
                      child: Text(
                        title!,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(color: scheme.onSurface),
                      ),
                    ),
                    ...?actions,
                  ],
                ),
              ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// A centred message used for empty and error states.
class AppStateMessage extends StatelessWidget {
  const AppStateMessage({
    super.key,
    required this.message,
    this.icon,
    this.onRetry,
    this.retryLabel,
  });

  final String message;
  final IconData? icon;
  final VoidCallback? onRetry;
  final String? retryLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 48, color: context.colors.outline),
              const SizedBox(height: AppSpacing.md),
            ],
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.texts.bodyLarge?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.lg),
              FilledButton.tonal(
                onPressed: onRetry,
                child: Text(retryLabel ?? context.l10n.tryAgain),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
