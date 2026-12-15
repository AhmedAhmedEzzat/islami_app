import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/core/constants/app_links.dart';
import 'package:sakina/l10n/gen/app_localizations.dart';

void main() {
  test('the download link is the releases page, newest build first', () {
    expect(AppLinks.download, 'https://github.com/AhmedAhmedEzzat/islami_app/releases');
  });

  for (final code in ['en', 'ar']) {
    test('the share message carries the download link in $code', () {
      final l10n = lookupAppLocalizations(Locale(code));
      expect(l10n.shareAppText(AppLinks.download), contains(AppLinks.download));
    });
  }
}
