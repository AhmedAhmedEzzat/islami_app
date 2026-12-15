/// Addresses the app hands out.
abstract final class AppLinks {
  /// Where testers download Sakina for now: the "sakina-test" pre-release,
  /// which the Android APK workflow refreshes from master and from hand-run
  /// builds, so a shared link always opens the newest test version. Switch
  /// to the Google Play page once the app is listed there.
  static const String download =
      'https://github.com/AhmedAhmedEzzat/islami_app/releases/tag/sakina-test';
}
