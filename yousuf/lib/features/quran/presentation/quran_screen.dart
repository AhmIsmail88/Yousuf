import 'package:flutter/material.dart';

import 'package:yousuf/l10n/generated/app_localizations.dart';

/// شاشة القرآن — م1: الفهرس (سور/أجزاء/علامات) والبحث ومتابعة القراءة،
/// ثم قارئ المصحف (604 صفحات).
class QuranScreen extends StatelessWidget {
  const QuranScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tabQuran)),
      body: Center(child: Text(l10n.sectionComingSoon)),
    );
  }
}
