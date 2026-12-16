import '../constants/prefs_keys.dart';
import 'shared_prefs_helper.dart';

/// The radio stations someone starred, and the one they played last.
///
/// Kept by station name rather than list position, so a station added to or
/// removed from the list later does not move someone's star to another one.
/// This is only how the radio screen orders its list; playback never reads it.
abstract final class RadioPicks {
  static List<String> favourites() =>
      LocalStorageServices.getStringList(PrefsKeys.radioFavourites) ?? const [];

  static String? lastPlayed() =>
      LocalStorageServices.getString(PrefsKeys.radioLastPlayed);

  static Future<List<String>> toggleFavourite(String name) async {
    final list = [...favourites()];
    if (!list.remove(name)) list.add(name);
    await LocalStorageServices.setStringList(PrefsKeys.radioFavourites, list);
    return list;
  }

  static Future<void> rememberPlayed(String name) =>
      LocalStorageServices.setString(PrefsKeys.radioLastPlayed, name);

  /// Indices into [names]: starred stations first, then the last one played,
  /// then the rest, each group in the list's own order.
  static List<int> order(
    List<String> names,
    List<String> favourites,
    String? last,
  ) {
    final all = List<int>.generate(names.length, (i) => i);
    final starred = all.where((i) => favourites.contains(names[i])).toList();
    final recent = all
        .where((i) => names[i] == last && !favourites.contains(names[i]))
        .toList();
    final rest = all
        .where((i) => !starred.contains(i) && !recent.contains(i))
        .toList();
    return [...starred, ...recent, ...rest];
  }
}
