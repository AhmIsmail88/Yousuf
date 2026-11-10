import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/prefs/shared_preferences_provider.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/splash/presentation/splash_screen.dart';
import '../l10n/generated/app_localizations.dart';
import 'locale_provider.dart';
import 'router.dart';
import 'theme/app_theme.dart';

const _delegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

const _supportedLocales = <Locale>[Locale('ar'), Locale('en')];

Locale _resolveLocale(Locale? deviceLocale, Iterable<Locale> supported) {
  // العربية افتراضية دائماً (SPEC §1: عربي RTL أولاً).
  // الإنجليزية تصبح فعّالة فقط عند اختيارها يدوياً في الترحيب/الإعدادات.
  return const Locale('ar');
}

/// شاشة البداية مفعّلة في التطبيق، وتُعطَّل في الاختبارات عبر التجاوز.
final splashEnabledProvider = Provider<bool>((ref) => true);

/// جذر التطبيق: شاشة البداية ثم الترحيب/الثيم والراوتر.
class YousufApp extends ConsumerStatefulWidget {
  const YousufApp({super.key});

  @override
  ConsumerState<YousufApp> createState() => _YousufAppState();
}

class _YousufAppState extends ConsumerState<YousufApp> {
  bool? _splashDone;

  @override
  void initState() {
    super.initState();
    if (!ref.read(splashEnabledProvider)) {
      _splashDone = true;
      return;
    }
    // شاشة البداية ≤ 1.5 ث (SPEC §7.1).
    Future<void>.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _splashDone = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final onboarded = ref.watch(onboardingDoneProvider);

    if (_splashDone != true) {
      return const MaterialApp(
        title: 'يوسف',
        debugShowCheckedModeBanner: false,
        home: SplashScreen(),
      );
    }

    if (!onboarded) {
      return MaterialApp(
        title: 'يوسف',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        locale: locale,
        localizationsDelegates: _delegates,
        supportedLocales: _supportedLocales,
        localeResolutionCallback: _resolveLocale,
        home: const OnboardingScreen(),
      );
    }

    return MaterialApp.router(
      title: 'يوسف',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      locale: locale,
      routerConfig: ref.watch(routerProvider),
      localizationsDelegates: _delegates,
      supportedLocales: _supportedLocales,
      localeResolutionCallback: _resolveLocale,
    );
  }
}
