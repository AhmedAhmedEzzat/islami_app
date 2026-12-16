import 'package:flutter/foundation.dart';

/// A recording the user chose from their own phone.
@immutable
class CustomSound {
  const CustomSound(this.uri, this.title);

  /// A content:// URI the system can play as a notification sound.
  final String uri;
  final String title;

  Map<String, String> toJson() => {'uri': uri, 'title': title};

  static CustomSound? fromJson(Object? json) {
    if (json is! Map || json['uri'] is! String || (json['uri'] as String).isEmpty) return null;
    return CustomSound(json['uri'] as String, json['title'] as String? ?? '');
  }

  @override
  bool operator ==(Object other) => other is CustomSound && other.uri == uri && other.title == title;

  @override
  int get hashCode => Object.hash(uri, title);
}

/// An adhan recording the prayer notification can play.
///
/// A bundled muezzin is two raw resources in android/app/src/main/res/raw:
/// [sound] for four prayers and [fajrSound] for Fajr (see README). A missing
/// Fajr file falls back to the muezzin's own adhan and then the default, so a
/// muezzin never loses an alert. The user's own recording ([Muezzins.custom])
/// is a URI instead.
class Muezzin {
  const Muezzin({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.sound,
    this.uri,
    this.fajrUri,
    this.downloaded = false,
  });

  final String id;
  final String nameEn;
  final String nameAr;

  /// The raw resource name, without its extension.
  final String sound;

  /// For the user's own recording: what to play for four prayers, and for
  /// Fajr if they chose a separate one.
  final String? uri;
  final String? fajrUri;

  bool get isCustom => uri != null;

  /// One of [Muezzins.downloads], saved on the phone. It plays from [uri]
  /// like the user's own recording, but keeps its own name.
  final bool downloaded;

  String get fajrSound => '${sound}_fajr';

  /// Android fixes a channel's sound when it is created, so each recording
  /// has a channel of its own; a new recording of the user's gets a new one.
  String get channel => isCustom ? '$customChannelPrefix${_fnv(uri!)}' : 'prayer_$sound';
  String get fajrChannel => isCustom
      ? (fajrUri == null ? channel : '$customChannelPrefix${_fnv(fajrUri!)}')
      : 'prayer_${sound}_fajr';

  /// What the user's own recordings' channels start with, so old ones can be
  /// cleared away.
  static const String customChannelPrefix = 'prayer_custom_';

  /// FNV-1a, so a URI always maps to the same channel from one run to the next.
  static String _fnv(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }
}

abstract final class Muezzins {
  static const Muezzin standard = Muezzin(
    id: 'default',
    nameEn: 'Default adhan',
    nameAr: 'الأذان الافتراضي',
    sound: 'adhan',
  );

  /// The muezzins Settings offers: only those whose recording ships with the
  /// app, so picking one always plays what its name says.
  static const List<Muezzin> all = [
    standard,
    Muezzin(id: 'short', nameEn: 'Short adhan', nameAr: 'أذان قصير', sound: 'adhan_short'),
  ];

  /// Muezzins with no recording bundled yet. Once both files are in res/raw
  /// (see README), move the entry into [all]. A user who chose one of them in
  /// an earlier version now gets the default adhan, which is what they were
  /// already hearing.
  static const List<Muezzin> unbundled = [
    Muezzin(id: 'makkah', nameEn: 'Makkah', nameAr: 'أذان مكة', sound: 'adhan_makkah'),
    Muezzin(id: 'madinah', nameEn: 'Madinah', nameAr: 'أذان المدينة', sound: 'adhan_madinah'),
    Muezzin(id: 'aqsa', nameEn: 'Al-Aqsa', nameAr: 'أذان الأقصى', sound: 'adhan_aqsa'),
    Muezzin(id: 'egypt', nameEn: 'Egypt', nameAr: 'أذان مصر', sound: 'adhan_egypt'),
  ];

  static Muezzin byId(String id) => all.firstWhere((m) => m.id == id, orElse: () => standard);

  /// Voices offered as a download, so the app stays small. Each one's licence
  /// was read on its own source page; see README, "Adhan recordings". Only
  /// add a voice whose page gives a licence that allows use in an app.
  static const List<DownloadableVoice> downloads = [
    DownloadableVoice(
      id: 'dl_asim_javed',
      nameEn: 'Asim Javed',
      nameAr: 'عاصم جاويد',
      url:
          'https://archive.org/download/icr-friday-prayer-1st-adhan-17th-may-2024-9th-dhul-qadah-1445-by-asim-javed/'
          'ICR_Friday_Prayer_1st_Adhan_17th_May_2024_9th_Dhul_Qadah_1445_by_Asim_Javed.mp3',
      bytes: 2184121,
      fileName: 'sakina_adhan_asim_javed.mp3',
      mime: 'audio/mpeg',
      author: 'Asim Javed',
      licence: 'CC0 1.0',
      source: 'https://archive.org/details/icr-friday-prayer-1st-adhan-17th-may-2024-9th-dhul-qadah-1445-by-asim-javed',
    ),
    DownloadableVoice(
      id: 'dl_doha',
      nameEn: 'Doha, Qatar',
      nameAr: 'أذان الدوحة',
      url: 'https://archive.org/download/adhan.recordings.from.doha.qatar/Adhan_Doha_Qatar_02_Dhuhr_Adhan.ogg',
      bytes: 1754488,
      fileName: 'sakina_adhan_doha.ogg',
      mime: 'audio/ogg',
      fajrUrl: 'https://archive.org/download/adhan.recordings.from.doha.qatar/Adhan_Doha_Qatar_01_Fajr_Adhan.ogg',
      fajrBytes: 2185699,
      fajrFileName: 'sakina_adhan_doha_fajr.ogg',
      author: 'Recorded in Doha, 2013–2014',
      licence: 'Public Domain Mark 1.0',
      source: 'https://archive.org/details/adhan.recordings.from.doha.qatar',
    ),
  ];

  static DownloadableVoice? downloadById(String id) {
    for (final v in downloads) {
      if (v.id == id) return v;
    }
    return null;
  }

  /// A downloaded voice as a muezzin the alert can play.
  static Muezzin downloadedMuezzin(DownloadableVoice voice, SavedVoice saved) => Muezzin(
    id: voice.id,
    nameEn: voice.nameEn,
    nameAr: voice.nameAr,
    sound: '',
    uri: saved.uri,
    fajrUri: saved.fajrUri,
    downloaded: true,
  );

  /// The id Settings stores when the user's own recording is chosen.
  static const String customId = 'custom';

  /// The user's own recording, with [fajr] for Fajr if they chose one.
  static Muezzin custom(CustomSound adhan, [CustomSound? fajr]) => Muezzin(
    id: customId,
    nameEn: adhan.title,
    nameAr: adhan.title,
    sound: '',
    uri: adhan.uri,
    fajrUri: fajr?.uri,
  );
}

/// A voice the app can download when it is picked, with the credit its
/// licence asks for.
@immutable
class DownloadableVoice {
  const DownloadableVoice({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.url,
    required this.bytes,
    required this.fileName,
    required this.mime,
    required this.author,
    required this.licence,
    required this.source,
    this.fajrUrl,
    this.fajrBytes,
    this.fajrFileName,
  });

  final String id;
  final String nameEn;
  final String nameAr;

  /// The recording for four prayers, its size and the name it is saved as.
  final String url;
  final int bytes;
  final String fileName;
  final String mime;

  /// A separate Fajr recording, if the source has one.
  final String? fajrUrl;
  final int? fajrBytes;
  final String? fajrFileName;

  /// Shown under the voice: who made it, its licence and where it is from.
  final String author;
  final String licence;
  final String source;

  int get totalBytes => bytes + (fajrBytes ?? 0);
}

/// Where a downloaded voice was saved on this phone.
@immutable
class SavedVoice {
  const SavedVoice(this.uri, [this.fajrUri]);

  final String uri;
  final String? fajrUri;

  Map<String, String> toJson() => {'uri': uri, 'fajrUri': ?fajrUri};

  static SavedVoice? fromJson(Object? json) {
    if (json is! Map || json['uri'] is! String || (json['uri'] as String).isEmpty) return null;
    final fajr = json['fajrUri'];
    return SavedVoice(json['uri'] as String, fajr is String && fajr.isNotEmpty ? fajr : null);
  }

  @override
  bool operator ==(Object other) => other is SavedVoice && other.uri == uri && other.fajrUri == fajrUri;

  @override
  int get hashCode => Object.hash(uri, fajrUri);
}
