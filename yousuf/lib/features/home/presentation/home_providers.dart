import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../prayer/domain/prayer_times_calculator.dart';
import '../../prayer/domain/prayer_times_models.dart';
import '../../prayer/presentation/prayer_providers.dart';
import '../../quran/presentation/quran_providers.dart';

/// بيانات بطاقة الرئيسية: مواقيت اليوم + فجر الغد + آخر صفحة قراءة.
class HomeData {
  const HomeData({
    required this.cityName,
    required this.today,
    required this.tomorrowFajr,
    required this.lastPage,
  });

  final String cityName;
  final PrayerTimesDay today;
  final String tomorrowFajr;
  final int lastPage;
}

final homeDataProvider = FutureProvider<HomeData>((ref) async {
  final settings = await ref.watch(prayerSettingsProvider.future);
  final lastPage = await ref.watch(lastReadPageProvider.future);
  final now = DateTime.now();

  PrayerTimesDay forDate(DateTime date) => PrayerTimesCalculator.forDate(
        location: settings.location,
        date: date,
        method: settings.method,
        madhab: settings.madhab,
        highLatRule: settings.highLatRule,
        adjustments: settings.adjustments,
      );

  return HomeData(
    cityName: settings.location.cityName ?? 'الرياض',
    today: forDate(now),
    tomorrowFajr: forDate(DateTime(now.year, now.month, now.day + 1)).fajr,
    lastPage: lastPage,
  );
});

/// آية اليوم — قائمة منتقاة مبدئية (TODO: 365 آية بعد اعتماد القائمة، SPEC §7.2).
const _verseOfDay = <(int, int)>[
  (2, 286),
  (2, 152),
  (3, 139),
  (13, 28),
  (39, 53),
  (40, 60),
  (65, 3),
  (94, 5),
  (2, 216),
  (3, 200),
];

typedef VerseOfDay = ({
  int surahId,
  int number,
  String text,
  String surahName,
});

final verseOfDayProvider = FutureProvider<VerseOfDay?>((ref) async {
  final repository = await ref.watch(quranRepositoryProvider.future);
  final now = DateTime.now();
  final dayOfYear = now.difference(DateTime(now.year)).inDays;
  final pick = _verseOfDay[dayOfYear % _verseOfDay.length];
  final ayah = repository.ayahOf(pick.$1, pick.$2);
  if (ayah == null) return null;
  final surah = repository.surah(pick.$1);
  return (
    surahId: pick.$1,
    number: pick.$2,
    text: ayah.text,
    surahName: surah?.nameAr ?? '',
  );
});
