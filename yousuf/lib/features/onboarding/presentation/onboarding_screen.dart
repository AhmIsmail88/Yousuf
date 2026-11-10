import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import 'package:yousuf/app/locale_provider.dart';
import 'package:yousuf/app/theme/app_colors.dart';
import 'package:yousuf/core/platform/adhan_channel.dart';
import 'package:yousuf/core/prefs/shared_preferences_provider.dart';
import 'package:yousuf/l10n/generated/app_localizations.dart';

import '../../cities/data/cities_repository.dart';
import '../../prayer/data/prayer_settings_repository.dart';
import '../../prayer/domain/prayer_times_models.dart';

/// شاشة الترحيب — 5 خطوات (SPEC §7.1): اللغة، المدينة، طريقة الحساب،
/// صوت الأذان، وجاهزية الأذان مع تجربة.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _controller = PageController();
  final TextEditingController _search = TextEditingController();

  int _index = 0;
  static const int _steps = 5;

  Locale _locale = const Locale('ar');
  City? _city;
  CalculationMethod _method = CalculationMethod.ummAlQura;
  AsrMadhab _madhab = AsrMadhab.shafi;
  String _soundId = 'makkah';
  AdhanStatus? _status;
  bool _locating = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _locale = ref.read(localeProvider) ?? const Locale('ar');
    _refreshStatus();
  }

  @override
  void dispose() {
    _controller.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _refreshStatus() async {
    if (!AdhanChannel.isSupported) return;
    try {
      final status = await AdhanChannel().status();
      if (mounted) setState(() => _status = status);
    } catch (_) {
      // على المنصات غير المدعومة تبقى الحالة فارغة.
    }
  }

  void _selectCity(City city) {
    setState(() {
      _city = city;
      _method = defaultMethodForCountry(city.countryCode);
    });
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _snack('لم يُسمح بالوصول للموقع — اختر مدينتك يدوياً');
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 25),
        ),
      );
      final repository = await ref.read(citiesRepositoryProvider.future);
      _selectCity(repository.nearest(position.latitude, position.longitude));
      _snack('تم تحديد أقرب مدينة: ${_city?.nameAr}');
    } catch (_) {
      _snack('تعذر تحديد الموقع — اختر مدينتك يدوياً');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _requestNotifications() async {
    try {
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {
      _snack('افتح إعدادات الإشعارات يدوياً');
    }
    await _refreshStatus();
  }

  Future<void> _testAdhan() async {
    final schedule = await AdhanChannel().testAdhanIn(30);
    _snack(
      schedule.scheduled > 0
          ? 'سيُشغَّل الأذان التجريبي بعد 30 ثانية — أغلق التطبيق وانتظر'
          : 'المحرك غير متاح على هذه المنصة',
    );
  }

  Future<void> _finish() async {
    final city = _city;
    if (city == null || _finishing) return;
    setState(() => _finishing = true);

    final repository = PrayerSettingsRepository(ref.read(sharedPreferencesProvider));
    final settings = PrayerSettings(
      location: city.toPrayerLocation(),
      method: _method,
      madhab: _madhab,
      prayerSounds: {
        for (final prayer in const ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'])
          prayer: PrayerSound(sound: _soundId),
      },
    );

    await repository.save(settings);
    await repository.applyToEngine(settings);
    ref.read(localeProvider.notifier).select(_locale);
    ref.read(onboardingDoneProvider.notifier).complete();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _next() {
    if (_index < _steps - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      _finish();
    }
  }

  bool get _canProceed => switch (_index) {
        1 => _city != null,
        _ => true,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _controller,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (index) => setState(() => _index = index),
                children: [
                  _LanguageStep(
                    selected: _locale,
                    onSelect: (locale) {
                      setState(() => _locale = locale);
                      ref.read(localeProvider.notifier).select(locale);
                    },
                  ),
                  _CityStep(
                    search: _search,
                    selected: _city,
                    locating: _locating,
                    onLocate: _locate,
                    onSelect: _selectCity,
                  ),
                  _MethodStep(
                    method: _method,
                    madhab: _madhab,
                    onMethod: (method) => setState(() => _method = method),
                    onMadhab: (madhab) => setState(() => _madhab = madhab),
                  ),
                  _SoundStep(
                    soundId: _soundId,
                    onSelect: (id) => setState(() => _soundId = id),
                  ),
                  _ReadinessStep(
                    status: _status,
                    supported: AdhanChannel.isSupported,
                    onRequestNotifications: _requestNotifications,
                    onRequestExactAlarm: () async {
                      await AdhanChannel().requestExactAlarm();
                      await _refreshStatus();
                    },
                    onOpenBatterySettings: () async {
                      await AdhanChannel().openBatterySettings();
                    },
                    onTest: _testAdhan,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Row(
                children: [
                  if (_index > 0)
                    TextButton(
                      onPressed: () => _controller.previousPage(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                      ),
                      child: const Text('السابق'),
                    ),
                  const Spacer(),
                  Row(
                    children: [
                      for (var i = 0; i < _steps; i++)
                        Container(
                          width: i == _index ? 18 : 7,
                          height: 7,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: i == _index
                                ? AppColors.deepTeal
                                : AppColors.shadow,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _canProceed && !_finishing ? _next : null,
                    child: Text(
                      _index == _steps - 1 ? 'ابدأ' : 'التالي',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                l10n.tagline,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.inkSoft,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepScaffold extends StatelessWidget {
  const _StepScaffold({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontFamily: 'Amiri',
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(subtitle, style: theme.textTheme.bodySmall),
          const SizedBox(height: 16),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _LanguageStep extends StatelessWidget {
  const _LanguageStep({required this.selected, required this.onSelect});

  final Locale selected;
  final ValueChanged<Locale> onSelect;

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      title: 'أهلاً بك في يوسف',
      subtitle: 'رفيقك في الطاعة — اختر لغة الواجهة',
      child: Column(
        children: [
          _ChoiceCard(
            title: 'العربية',
            subtitle: 'الواجهة الافتراضية مع دعم RTL كامل',
            selected: selected.languageCode == 'ar',
            onTap: () => onSelect(const Locale('ar')),
          ),
          const SizedBox(height: 12),
          _ChoiceCard(
            title: 'English',
            subtitle: 'English interface (Arabic content stays Arabic)',
            selected: selected.languageCode == 'en',
            onTap: () => onSelect(const Locale('en')),
          ),
        ],
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AppColors.deepTeal : AppColors.shadow,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(subtitle, style: theme.textTheme.labelSmall),
                ],
              ),
            ),
            if (selected)
              const Icon(Icons.check_circle, color: AppColors.deepTeal),
          ],
        ),
      ),
    );
  }
}

class _CityStep extends ConsumerWidget {
  const _CityStep({
    required this.search,
    required this.selected,
    required this.locating,
    required this.onLocate,
    required this.onSelect,
  });

  final TextEditingController search;
  final City? selected;
  final bool locating;
  final VoidCallback onLocate;
  final ValueChanged<City> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final citiesAsync = ref.watch(citiesRepositoryProvider);
    return _StepScaffold(
      title: 'أين أنت؟',
      subtitle: 'لتحديد المواقيت بدقة — كل شيء يعمل أوفلاين بعد الاختيار',
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: search,
                  decoration: InputDecoration(
                    hintText: 'ابحث عن مدينة…',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onChanged: (_) {},
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: locating ? null : onLocate,
                icon: locating
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location, size: 18),
                label: const Text('موقعي'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: search,
              builder: (context, value, _) {
                return citiesAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) =>
                      Center(child: Text('تعذر تحميل المدن: $error')),
                  data: (repository) {
                    final results = repository.search(search.text);
                    return ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final city = results[index];
                        final isSelected = selected?.id == city.id;
                        return ListTile(
                          dense: true,
                          title: Text(city.nameAr),
                          subtitle: Text(
                            '${city.nameEn} · ${city.countryCode}',
                          ),
                          trailing: isSelected
                              ? const Icon(
                                  Icons.check_circle,
                                  color: AppColors.deepTeal,
                                )
                              : null,
                          onTap: () => onSelect(city),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
          if (selected != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'المختار: ${selected!.nameAr}',
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ),
        ],
      ),
    );
  }
}

class _MethodStep extends StatelessWidget {
  const _MethodStep({
    required this.method,
    required this.madhab,
    required this.onMethod,
    required this.onMadhab,
  });

  final CalculationMethod method;
  final AsrMadhab madhab;
  final ValueChanged<CalculationMethod> onMethod;
  final ValueChanged<AsrMadhab> onMadhab;

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      title: 'طريقة الحساب',
      subtitle: 'اقترحناها حسب دولتك — يمكنك تغييرها لاحقاً من الإعدادات',
      child: ListView(
        children: [
          for (final option in CalculationMethod.values)
            RadioListTile<CalculationMethod>(
              value: option,
              // ignore: deprecated_member_use
              groupValue: method,
              // ignore: deprecated_member_use
              onChanged: (value) => value == null ? null : onMethod(value),
              title: Text(option.labelAr),
              dense: true,
            ),
          const Divider(),
          SwitchListTile(
            title: const Text('مذهب العصر: حنفي'),
            subtitle: const Text('الافتراضي: الجمهور (شافعي)'),
            value: madhab == AsrMadhab.hanafi,
            onChanged: (value) =>
                onMadhab(value ? AsrMadhab.hanafi : AsrMadhab.shafi),
          ),
        ],
      ),
    );
  }
}

class _SoundStep extends StatelessWidget {
  const _SoundStep({required this.soundId, required this.onSelect});

  final String soundId;
  final ValueChanged<String> onSelect;

  static const _sounds = <(String, String, String)>[
    ('makkah', 'أذان الحرم المكي', 'صوت مرتفع واضح'),
    ('abdelbaset', 'عبدالباسط عبدالصمد', 'تلاوة هادئة مؤثرة'),
    ('menshawi', 'محمد صديق المنشاوي', 'صوت خاشع'),
  ];

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      title: 'صوت الأذان',
      subtitle: 'التسجيلات الرسمية قيد استكمال الأذونات — سيُستخدم الصوت المختار عند توفرها',
      child: Column(
        children: [
          for (final (id, title, subtitle) in _sounds)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ChoiceCard(
                title: title,
                subtitle: subtitle,
                selected: soundId == id,
                onTap: () => onSelect(id),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            'ملاحظة: حتى إتمام الأذونات، ينبّه التطبيق بإشعار عالٍ بدلاً من الصوت.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _ReadinessStep extends StatelessWidget {
  const _ReadinessStep({
    required this.status,
    required this.supported,
    required this.onRequestNotifications,
    required this.onRequestExactAlarm,
    required this.onOpenBatterySettings,
    required this.onTest,
  });

  final AdhanStatus? status;
  final bool supported;
  final VoidCallback onRequestNotifications;
  final VoidCallback onRequestExactAlarm;
  final VoidCallback onOpenBatterySettings;
  final VoidCallback onTest;

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      title: 'جاهزية الأذان',
      subtitle: 'ثلاث خطوات تضمن ألا يفوتك الأذان (SPEC §6)',
      child: ListView(
        children: [
          _ReadinessRow(
            title: 'الإشعارات',
            ok: status?.notificationsAllowed ?? false,
            actionLabel: 'السماح',
            onAction: onRequestNotifications,
            hint: 'لتنبيهك بموعد الصلاة',
          ),
          _ReadinessRow(
            title: 'المنبّهات الدقيقة',
            ok: status?.exactAlarmAllowed ?? false,
            actionLabel: 'فتح الإعدادات',
            onAction: onRequestExactAlarm,
            hint: 'لتشغيل الأذان في وقته تماماً',
          ),
          _ReadinessRow(
            title: 'تحسين البطارية',
            ok: !(status?.batteryOptimized ?? true),
            actionLabel: 'فتح الإعدادات',
            onAction: onOpenBatterySettings,
            hint: 'حتى لا يؤجل النظام الأذان',
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: supported ? onTest : null,
            icon: const Icon(Icons.volume_up_outlined),
            label: const Text('جرّب الأذان بعد 30 ثانية'),
          ),
          const SizedBox(height: 8),
          Text(
            supported
                ? 'أغلق التطبيق بعد الضغط وانتظر — يجب أن تسمع الأذان خلال 30 ثانية.'
                : 'محرك الأذان متاح على أندرويد فقط؛ على iOS تعمل الإشعارات.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _ReadinessRow extends StatelessWidget {
  const _ReadinessRow({
    required this.title,
    required this.ok,
    required this.actionLabel,
    required this.onAction,
    required this.hint,
  });

  final String title;
  final bool ok;
  final String actionLabel;
  final VoidCallback onAction;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        ok ? Icons.check_circle : Icons.radio_button_unchecked,
        color: ok ? AppColors.deepTeal : AppColors.inkSoft,
      ),
      title: Text(title),
      subtitle: Text(hint),
      trailing: ok
          ? const Text('جاهز')
          : TextButton(onPressed: onAction, child: Text(actionLabel)),
    );
  }
}
