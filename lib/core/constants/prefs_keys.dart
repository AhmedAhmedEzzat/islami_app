/// Every SharedPreferences key in one place.
///
/// These used to be string literals scattered through the views, which made it
/// impossible to see what the app persists.
abstract final class PrefsKeys {
  static const String firstTime = 'firstTime';
  static const String recentSuraIndex = 'recent-sura-index';
  static const String radioFavourites = 'radio.favourites';
  static const String radioLastPlayed = 'radio.lastPlayed';
  static const String themeMode = 'settings.themeMode';
  static const String quranFontScale = 'settings.quranFontScale';
  static const String reciterId = 'settings.reciterId';
  static const String calculationMethod = 'settings.calculationMethod';
  static const String locale = 'settings.locale';
  static const String prayerNotifications = 'settings.prayerNotifications';
  static const String lastLatitude = 'location.latitude';
  static const String lastLongitude = 'location.longitude';
  static const String lastPlaceName = 'location.placeName';
  static const String manualLatitude = 'location.manual.latitude';
  static const String manualLongitude = 'location.manual.longitude';
  static const String manualPlaceName = 'location.manual.name';
  static const String madhab = 'settings.madhab';
  static const String highLatitude = 'settings.highLatitude';
  static const String prayerAdjustments = 'settings.prayerAdjustments';
  static const String reminderMinutes = 'settings.reminderMinutes';
  static const String notifiedPrayers = 'settings.notifiedPrayers';
  static const String fridayKahf = 'settings.fridayKahf';
  static const String hijriOffset = 'settings.hijriOffset';
  static const String fastingAlerts = 'settings.fastingAlerts';
  static const String prayerSound = 'settings.prayerSound';
  static const String mushafView = 'settings.mushafView';
  static const String adhkarReminders = 'settings.adhkarReminders';
  static const String khatmaReminders = 'settings.khatmaReminders';
  static const String muezzin = 'settings.muezzin';
  static const String customAdhan = 'settings.customAdhan';
  static const String customFajrAdhan = 'settings.customFajrAdhan';
  static const String downloadedVoices = 'settings.downloadedVoices';
  static const String dhikrHours = 'settings.dhikrHours';
  static const String dailyHadith = 'settings.dailyHadith';
  static const String dailyReminderLimit = 'settings.dailyReminderLimit';

  /// The day, as yyyy-mm-dd, whose optional reminders were paused.
  static const String remindersPausedOn = 'settings.remindersPausedOn';

  /// Set once the battery screen was opened from setup.
  static const String setupBatteryOpened = 'setup.batteryOpened';

  /// Set once the reader has put away Home's invitation to turn reminders on.
  static const String remindersCardDismissed = 'home.remindersCardDismissed';
  static const String continuousRecitation = 'settings.continuousRecitation';
  static const String sunnahAlerts = 'settings.sunnahAlerts';
  static const String verseRepeat = 'settings.verseRepeat';
  static const String mushafPaper = 'settings.mushafPaper';
  static const String reviewFirstUse = 'review.firstUse';
  static const String reviewLastAsked = 'review.lastAsked';
  static const String reviewMoments = 'review.moments';
  static const String reviewAsks = 'review.asks';
  static const String reviewTrackerDay = 'review.trackerDay';
  static const String lastMushafPage = 'quran.lastMushafPage';

  /// Mushaf pages read on one day, and the days that have such a list.
  static String readingDay(String day) => 'reading.$day';
  static const String readingDays = 'reading.days';
  static const String khatma = 'quran.khatma';
  // A new name since the hint also tells of holding a verse, so readers who
  // saw the old one are told once more.
  static const String focusHintShown = 'quran.focusHintShown.v2';

  /// The reader's guide to tafsir and full-screen reading, shown once.
  static const String readerGuideShown = 'quran.readerGuideShown.v1';

  /// The tafsir the reader last chose in the verse sheet.
  static const String lastTafsir = 'quran.lastTafsir';

  /// Read natively by the home screen widget as "flutter.widget.prayers".
  static const String widgetPrayers = 'widget.prayers';

  /// The suras of a reciter saved for offline listening, as numbers.
  static String recitationDownloads(String reciterId) =>
      'recitation.downloads.$reciterId';
  static const String hadethFavourites = 'hadeth.favourites';

  /// Adhkar kept as favourites, by their Hisn al-Muslim id.
  static const String azkarFavourites = 'azkar.favourites';

  /// Prayer tracker: a bitmask of the five prayers logged for one day.
  static String prayerLog(DateTime day) =>
      'tracker.${day.year}-${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';
  static const String tasbehCount = 'tasbeh.count';

  /// Days excused from prayer, and travel days, as yyyy-mm-dd; and the day
  /// the mode now on was turned on.
  static const String excusedDays = 'tracker.excused.days';
  static const String excusedSince = 'tracker.excused.since';
  static const String travelDays = 'tracker.travel.days';
  static const String travelSince = 'tracker.travel.since';

  /// Missed prayers still to make up, per prayer name.
  static const String qadaFasts = 'qada.fasts';
  static String qada(String prayer) => 'qada.$prayer';
  static const String tasbehZikrIndex = 'tasbeh.zikrIndex';
  static const String tasbehRounds = 'tasbeh.rounds';
  static const String tasbehTarget = 'tasbeh.target';
  static const String tasbehCustom = 'tasbeh.custom';
  static const String tasbehToday = 'tasbeh.today';
  static const String tasbehTodayDate = 'tasbeh.todayDate';
  static const String bookmarks = 'quran.bookmarks';
  static const String verseNotes = 'quran.notes';
  static const String hifz = 'quran.hifz';
  static const String lastRead = 'quran.lastRead';

  /// Per-sura reading position, stored as the index of the first verse on the
  /// page the reader left off. A verse rather than a page number, because the
  /// number of pages changes with screen size and text size.
  static String suraPosition(String suraId) => 'quran.position.$suraId';

  /// The exact word the reader's page starts on. Word indices depend only on
  /// the text, not on the screen, so this survives a change of text size.
  static String suraWord(String suraId) => 'quran.word.$suraId';
}
