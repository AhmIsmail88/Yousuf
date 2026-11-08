import 'package:flutter/material.dart';

import 'package:yousuf/l10n/generated/app_localizations.dart';

/// شاشة صلاتي — م1: مواقيت اليوم، ثم المتتبع والقبلة.
class PrayerScreen extends StatelessWidget {
  const PrayerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tabPrayer)),
      body: Center(child: Text(l10n.sectionComingSoon)),
    );
  }
}
