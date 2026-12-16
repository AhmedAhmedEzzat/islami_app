import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/services/hadeth_favourites.dart';
import '../../../models/hadeth_data_model.dart';
import '../../../core/utils/l10n_ext.dart';
import '../../../core/widgets/share_card.dart';

class HadethDetailsView extends StatelessWidget {
  const HadethDetailsView({super.key, required this.hadeth});

  final HadethDataModel hadeth;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(hadeth.title, textDirection: TextDirection.rtl),
        actions: [
          ValueListenableBuilder<Set<int>>(
            valueListenable: HadethFavourites.notifier,
            builder: (context, favourites, _) {
              final fav = favourites.contains(hadeth.number);
              return IconButton(
                tooltip: fav
                    ? context.l10n.removeFavourite
                    : context.l10n.addFavourite,
                icon: Icon(fav ? Icons.favorite : Icons.favorite_border),
                onPressed: () => HadethFavourites.toggle(hadeth.number),
              );
            },
          ),
          IconButton(
            tooltip: context.l10n.copyVerse,
            icon: const Icon(Icons.copy),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: hadeth.fullText));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(context.l10n.copied)));
            },
          ),
          IconButton(
            tooltip: context.l10n.shareAsImage,
            icon: const Icon(Icons.image_outlined),
            onPressed: () => ShareCard.show(
              context,
              heading: hadeth.title,
              text: hadeth.content.join('\n'),
              citation:
                  '${switch (hadeth.collection) {
                    HadethCollection.nawawi => context.l10n.nawawiSection,
                    HadethCollection.ibnRajab => context.l10n.ibnRajabSection,
                    HadethCollection.qudsi => context.l10n.qudsiSection,
                  }} · ${hadeth.numberInBook}',
              fileName: 'sakina_hadith',
            ),
          ),
          IconButton(
            tooltip: context.l10n.shareHadeth,
            icon: const Icon(Icons.share_outlined),
            onPressed: () =>
                SharePlus.instance.share(ShareParams(text: hadeth.fullText)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(
            hadeth.title,
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: context.texts.headlineSmall?.copyWith(
              color: context.colors.primary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          for (final paragraph in hadeth.content)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Text(
                paragraph,
                textAlign: TextAlign.justify,
                textDirection: TextDirection.rtl,
                style: AppTheme.reading(context),
              ),
            ),
          if (hadeth.english case final english?) ...[
            const Divider(height: AppSpacing.xl),
            Text(
              context.l10n.translationTitle,
              style: context.texts.titleSmall?.copyWith(
                color: context.colors.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              english,
              textDirection: TextDirection.ltr,
              style: context.texts.bodyLarge?.copyWith(
                color: context.colors.onSurface,
                height: 1.6,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Text(
            switch (hadeth.collection) {
              HadethCollection.nawawi => context.l10n.hadethSourceNawawi,
              HadethCollection.ibnRajab => context.l10n.hadethSourceIbnRajab,
              HadethCollection.qudsi => context.l10n.hadethSourceQudsi,
            },
            style: context.texts.bodySmall?.copyWith(
              color: context.colors.outline,
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}
