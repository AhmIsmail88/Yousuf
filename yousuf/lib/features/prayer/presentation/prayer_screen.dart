import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:yousuf/app/theme/app_colors.dart';
import 'package:yousuf/core/utils/arabic_digits.dart';
import 'package:yousuf/core/utils/time_format.dart';
import 'package:yousuf/l10n/generated/app_localizations.dart';

import '../domain/prayer_times_calculator.dart';
import '../domain/prayer_times_models.dart';
import 'prayer_providers.dart';

const _weekdays = <int, String>{
  DateTime.monday: 'الإثنين',
  DateTime.tuesday: 'الثلاثاء',
  DateTime.wednesday: 'الأربعاء',
  DateTime.thursday: 'الخميس',
  DateTime.friday: 'الجمعة',
  DateTime.saturday: 'السبت',
  DateTime.sunday: 'الأحد',
};

const _months = <int, String>{
  1: 'يناير',
  2: 'فبراير',
  3: 'مارس',
  4: 'أبريل',
  5: 'مايو',
  6: 'يونيو',
  7: 'يوليو',
  8: 'أغسطس',
  9: 'سبتمبر',
  10: 'أكتوبر',
  11: 'نوفمبر',
  12: 'ديسمبر',
};

const _prayerIcons = <PrayerName, IconData>{
  PrayerName.fajr: Icons.wb_twilight,
  PrayerName.sunrise: Icons.wb_sunny_outlined,
  PrayerName.dhuhr: Icons.light_mode_outlined,
  PrayerName.asr: Icons.wb_sunny_outlined,
  PrayerName.maghrib: Icons.nights_stay_outlined,
  PrayerName.isha: Icons.dark_mode_outlined,
};

/// شاشة مواقيت اليوم — م1 (SPEC §7.5).
class PrayerScreen extends ConsumerStatefulWidget {
  const PrayerScreen({super.key});

  @override
  ConsumerState<PrayerScreen> createState() => _PrayerScreenState();
}

class _PrayerScreenState extends ConsumerState<PrayerScreen> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // تحديث العد التنازلي/التمييز كل 30 ثانية.
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final selectedDay = ref.watch(selectedDayProvider);
    final timesAsync = ref.watch(prayerTimesProvider);
    final settingsAsync = ref.watch(prayerSettingsProvider);
    final city = settingsAsync.value?.location.cityName ?? 'الرياض';

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tabPrayer),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: Chip(
              avatar: const Icon(Icons.location_on_outlined, size: 16),
              label: Text(city),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ],
      ),
      body: timesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Text('تعذر حساب المواقيت: $error'),
        ),
        data: (times) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _DateNavigator(selectedDay: selectedDay),
            const SizedBox(height: 12),
            _TimesCard(times: times, selectedDay: selectedDay),
            const SizedBox(height: 12),
            Row(
              children: [
                if (times.duha != null)
                  Expanded(
                    child: _InfoCard(
                      title: 'الضحى',
                      time: times.duha!,
                      icon: Icons.wb_sunny_outlined,
                    ),
                  ),
                if (times.duha != null) const SizedBox(width: 12),
                if (times.lastThirdOfTheNight != null)
                  Expanded(
                    child: _InfoCard(
                      title: 'الثلث الأخير من الليل',
                      time: times.lastThirdOfTheNight!,
                      icon: Icons.dark_mode_outlined,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DateNavigator extends ConsumerWidget {
  const _DateNavigator({required this.selectedDay});

  final DateTime selectedDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final isToday = selectedDay == today;
    final dateText = toHindiDigits(
      '${_weekdays[selectedDay.weekday]} '
      '${selectedDay.day} ${_months[selectedDay.month]} ${selectedDay.year}',
    );

    return Row(
      children: [
        IconButton(
          onPressed: () => ref.read(selectedDayProvider.notifier).shift(-1),
          icon: const Icon(Icons.chevron_right), // RTL: السابق يمين
          tooltip: 'اليوم السابق',
        ),
        Expanded(
          child: Text(
            dateText,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          onPressed: () => ref.read(selectedDayProvider.notifier).shift(1),
          icon: const Icon(Icons.chevron_left), // RTL: التالي يسار
          tooltip: 'اليوم التالي',
        ),
        if (!isToday)
          ActionChip(
            label: const Text('اليوم'),
            onPressed: () => ref.read(selectedDayProvider.notifier).today(),
          ),
      ],
    );
  }
}

class _TimesCard extends StatelessWidget {
  const _TimesCard({required this.times, required this.selectedDay});

  final PrayerTimesDay times;
  final DateTime selectedDay;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isToday = selectedDay == DateTime(now.year, now.month, now.day);
    final nowHhmm = isToday
        ? '${now.hour.toString().padLeft(2, '0')}:'
            '${now.minute.toString().padLeft(2, '0')}'
        : null;
    final next =
        nowHhmm == null ? null : PrayerTimesCalculator.nextPrayer(times, nowHhmm);

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.shadow),
      ),
      child: Column(
        children: [
          for (final prayer in PrayerName.values)
            _PrayerRow(
              prayer: prayer,
              time: times.timeFor(prayer),
              isNext: next?.prayer == prayer,
              nowHhmm: nowHhmm,
            ),
        ],
      ),
    );
  }
}

class _PrayerRow extends StatelessWidget {
  const _PrayerRow({
    required this.prayer,
    required this.time,
    required this.isNext,
    this.nowHhmm,
  });

  final PrayerName prayer;
  final String time;
  final bool isNext;
  final String? nowHhmm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSunrise = prayer == PrayerName.sunrise;
    final color = isNext
        ? theme.colorScheme.primary
        : isSunrise
            ? theme.colorScheme.onSurfaceVariant
            : theme.colorScheme.onSurface;

    final remaining = (isNext && nowHhmm != null)
        ? TimeFormat.minutesOfDay(time) - TimeFormat.minutesOfDay(nowHhmm!)
        : null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isNext ? AppColors.shadow.withValues(alpha: 0.45) : null,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Icon(_prayerIcons[prayer], color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              prayer.labelAr,
              style: theme.textTheme.titleSmall?.copyWith(color: color),
            ),
          ),
          if (remaining != null && remaining > 0)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Text(
                'بعد ${toHindiDigits(_formatRemaining(remaining))}',
                style: theme.textTheme.labelSmall?.copyWith(color: color),
              ),
            ),
          Text(
            toHindiDigits(TimeFormat.to12h(time, hindiDigits: false)),
            style: theme.textTheme.titleMedium?.copyWith(
              color: color,
              fontWeight: isNext ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  static String _formatRemaining(int minutes) {
    if (minutes < 60) return '$minutes دقيقة';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    if (rest == 0) return '$hours ساعة';
    return '$hours ساعة و$rest دقيقة';
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.title,
    required this.time,
    required this.icon,
  });

  final String title;
  final String time;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.shadow),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.deepSand),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelMedium,
                  maxLines: 2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            toHindiDigits(TimeFormat.to12h(time, hindiDigits: false)),
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
