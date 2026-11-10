import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/shared_preferences_provider.dart';
import '../data/prayer_settings_repository.dart';
import '../domain/prayer_times_calculator.dart';
import '../domain/prayer_times_models.dart';

/// مستودع إعدادات الصلاة (تخزين محلي).
final prayerSettingsRepositoryProvider = Provider<PrayerSettingsRepository>(
  (ref) => PrayerSettingsRepository(ref.watch(sharedPreferencesProvider)),
);

/// إعدادات المستخدم الحالية — افتراضيات الرياض عند أول تشغيل.
final prayerSettingsProvider = FutureProvider<PrayerSettings>((ref) async {
  return ref.watch(prayerSettingsRepositoryProvider).load();
});

/// اليوم المعروض في شاشة المواقيت (تنقل بين الأيام).
class SelectedDayNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void shift(int days) =>
      state = DateTime(state.year, state.month, state.day + days);

  void today() {
    final now = DateTime.now();
    state = DateTime(now.year, now.month, now.day);
  }
}

final selectedDayProvider =
    NotifierProvider<SelectedDayNotifier, DateTime>(SelectedDayNotifier.new);

/// مواقيت اليوم المحدد — تُحسب من الإعدادات المحفوظة.
final prayerTimesProvider = FutureProvider<PrayerTimesDay>((ref) async {
  final settings = await ref.watch(prayerSettingsProvider.future);
  final day = ref.watch(selectedDayProvider);
  return PrayerTimesCalculator.forDate(
    location: settings.location,
    date: day,
    method: settings.method,
    madhab: settings.madhab,
    highLatRule: settings.highLatRule,
    adjustments: settings.adjustments,
  );
});
