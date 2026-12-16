import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/prefs_keys.dart';
import '../../../../core/services/mushaf_layout.dart';
import '../../../../core/services/shared_prefs_helper.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_format.dart';
import '../../../../core/utils/l10n_ext.dart';
import '../../../../models/sura_data_model.dart';

/// The sura last read, and the mushaf page the reader stopped on when it is
/// in that sura.
class ContinueReadingTile extends StatelessWidget {
  const ContinueReadingTile({
    super.key,
    required this.sura,
    required this.onOpen,
  });

  final SuraDataModel sura;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final l10n = context.l10n;
    final name = context.isArabic ? sura.suraNameAR : sura.suraNameEN;
    final page = LocalStorageServices.getInt(PrefsKeys.lastMushafPage);
    return FutureBuilder<MushafLayout>(
      future: page == null ? null : MushafLayout.load(),
      builder: (context, snap) {
        final layout = snap.data;
        final onPage =
            page != null &&
            layout != null &&
            page >= 1 &&
            page <= MushafLayout.pageCount &&
            layout.surasOn(page).contains(int.parse(sura.suraID));
        return Card(
          color: scheme.surfaceContainer,
          child: ListTile(
            leading: Icon(Icons.auto_stories_outlined, color: scheme.primary),
            title: Text(l10n.continueWhereLeft),
            subtitle: Text(
              onPage
                  ? AppFormat.digits(
                      context,
                      l10n.continueReadingPage(name, page),
                    )
                  : name,
            ),
            trailing: Icon(Icons.play_circle_fill, color: scheme.primary),
            onTap: onOpen,
          ),
        );
      },
    );
  }
}
