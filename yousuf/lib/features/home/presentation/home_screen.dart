import 'package:flutter/material.dart';

import 'package:yousuf/l10n/generated/app_localizations.dart';

/// شاشة الرئيسية — م1: التاريخ الهجري، الصلاة القادمة، شريط المواقيت،
/// شبكة الاختصارات، البطاقة الذكية، آية اليوم، بطاقة الورد.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: Center(child: Text(l10n.sectionComingSoon)),
    );
  }
}
