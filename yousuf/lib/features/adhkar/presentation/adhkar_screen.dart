import 'package:flutter/material.dart';

import 'package:yousuf/l10n/generated/app_localizations.dart';

/// شاشة الأذكار — م1: الأقسام العشرة وبطاقات الذكر بعدّاد التكرار.
class AdhkarScreen extends StatelessWidget {
  const AdhkarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tabAdhkar)),
      body: Center(child: Text(l10n.sectionComingSoon)),
    );
  }
}
