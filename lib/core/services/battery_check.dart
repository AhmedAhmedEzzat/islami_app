import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What the phone says about battery saving for Sakina.
@immutable
class BatteryStatus {
  const BatteryStatus({required this.maker, required this.exempt});

  /// The maker in lower case, as Android reports it.
  final String maker;

  /// Whether Android already leaves Sakina out of battery optimization.
  final bool exempt;

  /// Phones whose own battery saving is known to stop apps in the
  /// background, so the adhan can go silent until the user allows Sakina.
  static const Set<String> strictMakers = {
    'xiaomi',
    'redmi',
    'poco',
    'oppo',
    'realme',
    'oneplus',
    'vivo',
    'iqoo',
    'huawei',
    'honor',
    'samsung',
    'tecno',
    'infinix',
    'itel',
  };

  /// Whether to ask the user to let Sakina run.
  bool get needsHelp => !exempt && strictMakers.contains(maker);
}

/// Finds out whether the phone's battery saving may stop the adhan, and
/// opens the screen that lets Sakina run. Nothing is changed for the user.
abstract final class BatteryCheck {
  static const _channel = MethodChannel('sakina/battery');

  /// Only Android phones have these screens.
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Null off Android, or when the phone does not answer.
  static Future<BatteryStatus?> status() async {
    if (!supported) return null;
    try {
      final map = await _channel.invokeMapMethod<String, Object?>('status');
      if (map == null) return null;
      return BatteryStatus(
        maker: (map['maker'] as String? ?? '').toLowerCase(),
        exempt: map['exempt'] as bool? ?? true,
      );
    } catch (_) {
      return null;
    }
  }

  /// Opens the maker's own screen where there is one, otherwise Android's
  /// battery screen. False when no screen could be opened.
  static Future<bool> openSettings() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('open') ?? false;
    } catch (_) {
      return false;
    }
  }
}
