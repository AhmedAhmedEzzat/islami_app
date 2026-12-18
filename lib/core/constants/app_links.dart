import 'package:flutter/foundation.dart';

/// Addresses the app hands out.
///
/// The download links are not written in the code: each build is given them
/// with `--dart-define`, so a new tester link (a TestFlight public link, a
/// Google Play testing link, or later the store pages) needs no code change.
/// The Android and iOS workflows pass the repository variables
/// `SAKINA_ANDROID_LINK` and `SAKINA_IOS_LINK`:
///
/// ```sh
/// flutter build ipa --dart-define=SAKINA_IOS_LINK=https://testflight.apple.com/join/XXXXXXXX
/// ```
///
/// A build with no link for its platform hides Share Sakina rather than
/// sending a link that leads nowhere.
abstract final class AppLinks {
  /// Where Android users get Sakina, such as its Google Play page.
  static const String android = String.fromEnvironment('SAKINA_ANDROID_LINK');

  /// Where iPhone users get Sakina, such as its TestFlight public link.
  static const String ios = String.fromEnvironment('SAKINA_IOS_LINK');

  /// The link Share Sakina sends from [platform], or null when this build has
  /// none. Only https addresses count, and never a GitHub page: testers get
  /// the app from the store or TestFlight, not from the code's releases.
  static String? downloadFor(
    TargetPlatform platform, {
    String androidLink = android,
    String iosLink = ios,
  }) {
    final link = switch (platform) {
      TargetPlatform.android => androidLink,
      TargetPlatform.iOS => iosLink,
      _ => '',
    }.trim();
    return isShareable(link) ? link : null;
  }

  /// Whether [link] may be handed out: a full https address that is not on
  /// GitHub.
  static bool isShareable(String link) {
    final uri = Uri.tryParse(link);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
    final host = uri.host.toLowerCase();
    return host != 'github.com' && !host.endsWith('.github.com');
  }

  /// The link for the phone the app is running on, or null.
  static String? get download =>
      kIsWeb ? null : downloadFor(defaultTargetPlatform);
}
