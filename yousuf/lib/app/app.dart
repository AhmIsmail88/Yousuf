import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/prefs/shared_preferences_provider.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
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
  if (deviceLocale != null) {
    for (final locale in supported) {
      if (locale.languageCode == deviceLocale.languageCode) return locale;
    }
  }
  return const Locale('ar'); // العربية هي الافتراضية
}

/// جذر التطبيق: الترحيب أولاً، ثم الثيم + الترجمة + الراوتر.
class YousufApp extends ConsumerWidget {
  const YousufApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    final onboarded = ref.watch(onboardingDoneProvider);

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
