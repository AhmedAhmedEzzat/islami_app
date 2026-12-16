import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/l10n_ext.dart';

/// What the app does and does not do with the reader's data, in plain words.
///
/// Every line here has to stay true of the code: no ads, no analytics, no
/// account, prayer times worked out on the phone. Adding a library that
/// reports anything means changing this page first.
class PrivacyView extends StatelessWidget {
  const PrivacyView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = context.colors;
    final points = [
      (Icons.block_outlined, l10n.privacyNoAds),
      (Icons.visibility_off_outlined, l10n.privacyNoTracking),
      (Icons.calculate_outlined, l10n.privacyOnDevice),
      (Icons.location_on_outlined, l10n.privacyLocation),
      (Icons.phone_android_outlined, l10n.privacyYourData),
      (Icons.wifi_outlined, l10n.privacyInternet),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(l10n.privacyTitle)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Icon(Icons.shield_outlined, size: 48, color: scheme.primary),
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.privacyIntro,
            textAlign: TextAlign.center,
            style: context.texts.titleMedium?.copyWith(color: scheme.primary),
          ),
          const SizedBox(height: AppSpacing.lg),
          for (final (icon, text) in points)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 22, color: scheme.primary),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: Text(text, style: context.texts.bodyMedium?.copyWith(height: 1.6))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
