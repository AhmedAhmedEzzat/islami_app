import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/core/constants/app_links.dart';
import 'package:sakina/l10n/gen/app_localizations.dart';

void main() {
  const testFlight = 'https://testflight.apple.com/join/AbCdEf12';
  const play = 'https://play.google.com/store/apps/details?id=com.ahmedezzat.sakina';

  test('a plain build has no download link, so Share Sakina stays hidden', () {
    // The test run passes no --dart-define, like a build with no link set.
    expect(AppLinks.android, isEmpty);
    expect(AppLinks.ios, isEmpty);
    expect(AppLinks.download, isNull);
  });

  test('each phone gets its own link', () {
    expect(
      AppLinks.downloadFor(TargetPlatform.iOS, androidLink: play, iosLink: testFlight),
      testFlight,
    );
    expect(
      AppLinks.downloadFor(TargetPlatform.android, androidLink: play, iosLink: testFlight),
      play,
    );
    expect(
      AppLinks.downloadFor(TargetPlatform.iOS, androidLink: play, iosLink: ''),
      isNull,
    );
    expect(
      AppLinks.downloadFor(TargetPlatform.linux, androidLink: play, iosLink: testFlight),
      isNull,
    );
  });

  test('GitHub pages and non-https addresses are never handed out', () {
    for (final link in [
      'https://github.com/AhmedAhmedEzzat/islami_app/releases/tag/sakina-test',
      'https://GitHub.com/x',
      'https://objects.github.com/x.apk',
      'http://testflight.apple.com/join/AbCdEf12',
      'testflight.apple.com/join/AbCdEf12',
      '',
    ]) {
      expect(AppLinks.isShareable(link), isFalse, reason: link);
      expect(
        AppLinks.downloadFor(TargetPlatform.iOS, iosLink: link),
        isNull,
        reason: link,
      );
    }
    expect(AppLinks.downloadFor(TargetPlatform.iOS, iosLink: ' $testFlight '), testFlight);
  });

  for (final code in ['en', 'ar']) {
    test('the share message carries the link and names no platform in $code', () {
      final l10n = lookupAppLocalizations(Locale(code));
      final text = l10n.shareAppText(testFlight);
      expect(text, contains(testFlight));
      expect(text.toLowerCase(), isNot(contains('android')));
      expect(text, isNot(contains('أندرويد')));
    });
  }
}
