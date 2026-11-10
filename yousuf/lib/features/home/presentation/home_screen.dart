import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:yousuf/app/theme/app_colors.dart';
import 'package:yousuf/core/utils/arabic_digits.dart';
import 'package:yousuf/core/utils/time_format.dart';

import '../../prayer/domain/prayer_times_calculator.dart';
import '../../prayer/domain/prayer_times_models.dart';
import '../../quran/presentation/mushaf_reader_screen.dart';
import 'home_providers.dart';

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

const _shortcuts = <({IconData icon, String label, String? route})>[
  (icon: Icons.menu_book_outlined, label: 'المصحف', route: '/quran'),
  (icon: Icons.auto_awesome_outlined, label: 'الأذكار', route: '/adhkar'),
  (icon: Icons.explore_outlined, label: 'القبلة', route: null),
  (icon: Icons.radio_button_checked, label: 'السبحة', route: null),
  (icon: Icons.library_books_outlined, label: 'الحديث', route: null),
  (icon: Icons.calendar_month_outlined, label: 'التقويم', route: null),
  (icon: Icons.calculate_outlined, label: 'الزكاة', route: null),
  (icon: Icons.grid_view_outlined, label: 'المزيد', route: null),
];

/// الرئيسية — م1 (SPEC §7.2): الصلاة القادمة بعدّ حي، شريط المواقيت،
/// اختصارات، آية اليوم، وبطاقة الورد.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // تحديث العدّاد كل 30 ثانية (العرض بالدقائق).
    // TODO: عدّاد بالثواني عبر ticker مستقل لا يعطّل pumpAndSettle في الاختبارات.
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
    final homeAsync = ref.watch(homeDataProvider);
    final now = DateTime.now();

    return Scaffold(
      body: homeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('تعذر تحميل الرئيسية: $error')),
        data: (data) {
          final nowHhmm = '${now.hour.toString().padLeft(2, '0')}:'
              '${now.minute.toString().padLeft(2, '0')}';
          final next = PrayerTimesCalculator.nextPrayer(data.today, nowHhmm);
          final nextName = next?.prayer.labelAr ?? 'الفجر (غداً)';
          final nextTime = next?.time ?? data.tomorrowFajr;
          final remaining = next == null
              ? (24 * 60 - TimeFormat.minutesOfDay(nowHhmm)) +
                  TimeFormat.minutesOfDay(nextTime)
              : TimeFormat.minutesOfDay(nextTime) -
                  TimeFormat.minutesOfDay(nowHhmm);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              // زر التنبيهات فقط (بلا عنوان — الشعار داخل البطاقة)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: IconButton(
                  icon: const Icon(Icons.notifications_none_outlined),
                  tooltip: 'التنبيهات',
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('الإشعارات — قريباً')),
                    );
                  },
                ),
              ),
              _NextPrayerCard(
                cityName: data.cityName,
                date: now,
                nextName: nextName,
                nextTime: nextTime,
                remainingMinutes: remaining,
                today: data.today,
              ),
              const SizedBox(height: 16),
              _ShortcutGrid(now: now),
              const SizedBox(height: 16),
              _VerseCard(),
              const SizedBox(height: 16),
              _KhatmaCard(lastPage: data.lastPage),
            ],
          );
        },
      ),
    );
  }
}

class _NextPrayerCard extends StatelessWidget {
  const _NextPrayerCard({
    required this.cityName,
    required this.date,
    required this.nextName,
    required this.nextTime,
    required this.remainingMinutes,
    required this.today,
  });

  final String cityName;
  final DateTime date;
  final String nextName;
  final String nextTime;
  final int remainingMinutes;
  final PrayerTimesDay today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateText = toHindiDigits(
      '${_weekdays[date.weekday]} ${date.day} ${_months[date.month]} ${date.year}',
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.deepTeal, Color(0xFF3F8794)],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // شعار يوسف الأبيض — من أصول الهوية
              Image.asset(
                'assets/brand/logo_white.png',
                height: 34,
                fit: BoxFit.contain,
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 14,
                        color: Colors.white70,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        cityName,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    dateText,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white60,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'الصلاة القادمة',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                    Text(
                      nextName,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: Colors.white,
                        fontFamily: 'Amiri',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'بعد ${toHindiDigits(_formatRemaining(remainingMinutes))}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.sand,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                toHindiDigits(TimeFormat.to12h(nextTime, hindiDigits: false)),
                style: theme.textTheme.displaySmall?.copyWith(
                  color: Colors.white,
                  fontFamily: 'Amiri',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(height: 1, color: Colors.white24),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final prayer in PrayerName.values)
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        prayer.labelAr,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        toHindiDigits(
                          TimeFormat.to12h(
                            today.timeFor(prayer),
                            hindiDigits: false,
                          ).split(' ').first,
                        ),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _formatRemaining(int minutes) {
    if (minutes <= 0) return 'الآن';
    if (minutes < 60) return '$minutes دقيقة';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return rest == 0 ? '$hours ساعة' : '$hours ساعة و$rest دقيقة';
  }
}

class _ShortcutGrid extends StatelessWidget {
  const _ShortcutGrid({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 0.95,
      children: [
        for (final shortcut in _shortcuts)
          _ShortcutTile(
            icon: shortcut.icon,
            label: shortcut.label,
            onTap: () {
              final route = shortcut.route;
              if (route != null) {
                context.go(route);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('${shortcut.label} — قريباً')),
                );
              }
            },
          ),
      ],
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.shadow),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AppColors.deepTeal, size: 24),
            const SizedBox(height: 6),
            Text(
              label,
              style: theme.textTheme.labelSmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _VerseCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final verseAsync = ref.watch(verseOfDayProvider);
    final verse = verseAsync.value;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.shadow),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_stories_outlined,
                  size: 18, color: AppColors.deepSand),
              const SizedBox(width: 8),
              Text('آية اليوم', style: theme.textTheme.labelMedium),
              const Spacer(),
              IconButton(
                tooltip: 'مشاركة كصورة (قريباً)',
                icon: const Icon(Icons.share_outlined, size: 18),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('مشاركة الآية كصورة — قريباً')),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            verse?.text ?? '…',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontFamily: 'Amiri',
              height: 2.0,
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Text(
              verse == null
                  ? ''
                  : 'سورة ${verse.surahName} · آية '
                      '${toHindiDigits('${verse.number}')}',
              style: theme.textTheme.labelSmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _KhatmaCard extends ConsumerWidget {
  const _KhatmaCard({required this.lastPage});

  final int lastPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final progress = (lastPage / 604).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.shadow),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            height: 52,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 4,
                  backgroundColor: AppColors.shadow,
                  color: AppColors.deepTeal,
                ),
                Text(
                  toHindiDigits('${(progress * 100).round()}٪'),
                  style: theme.textTheme.labelSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ورد اليوم', style: theme.textTheme.titleSmall),
                Text(
                  'صفحة ${toHindiDigits('$lastPage')} من '
                  '${toHindiDigits('604')}',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
          ),
          FilledButton.tonal(
            onPressed: () {
              Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => MushafReaderScreen(initialPage: lastPage),
                ),
              );
            },
            child: const Text('أكمل'),
          ),
        ],
      ),
    );
  }
}
