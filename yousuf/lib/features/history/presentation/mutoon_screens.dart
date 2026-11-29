import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

/// متون التجويد (الجزرية، السلسبيل، لآلئ البيان…) من `assets/library/mutoon.json`
/// — تُبنى بـ `tools/content_builder/mutoon.py`. البيت بشطريه كما في المصدر.
class Matn {
  const Matn({
    required this.id,
    required this.title,
    required this.fullTitle,
    required this.author,
    required this.death,
    required this.licenseNote,
    required this.sections,
  });

  factory Matn.fromJson(Map<String, dynamic> j) => Matn(
    id: j['id'] as String,
    title: j['title'] as String,
    fullTitle: j['full_title'] as String,
    author: j['author'] as String,
    death: j['death'] as String,
    licenseNote: j['license_note'] as String,
    sections: [
      for (final s in j['sections'] as List)
        (
          s['title'] as String,
          [
            for (final v in s['verses'] as List)
              ((v[0] as num).toInt(), v[1] as String, v[2] as String),
          ],
        ),
    ],
  );

  final String id;
  final String title;
  final String fullTitle;
  final String author;
  final String death;
  final String licenseNote;

  /// (عنوان الباب، [(رقم البيت، الشطر الأول، الشطر الثاني)]).
  final List<(String, List<(int, String, String)>)> sections;

  int get verseCount => sections.fold(0, (n, s) => n + s.$2.length);
}

final mutoonProvider = FutureProvider<List<Matn>>((ref) async {
  final raw = await rootBundle.loadString('assets/library/mutoon.json');
  return [
    for (final b in (jsonDecode(raw) as Map<String, dynamic>)['books'] as List)
      Matn.fromJson(b as Map<String, dynamic>),
  ];
});

/// بطاقات المتون في تبويب «المتون» (بعد تحفة الأطفال).
class MutoonTiles extends ConsumerWidget {
  const MutoonTiles({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final mutoon = ref.watch(mutoonProvider).value ?? const <Matn>[];
    return Column(
      children: [
        for (final matn in mutoon)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: scheme.surfaceContainerLow,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: scheme.outlineVariant),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                leading: Icon(Icons.menu_book, color: scheme.primary, size: 30),
                title: Text(
                  matn.title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontFamily: 'Amiri'),
                ),
                subtitle: Text(
                  context.tr(
                    '${matn.author.split('،').first} · ${context.digits(matn.verseCount)} بيتاً',
                    '${matn.verseCount} verses',
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MatnScreen(matn: matn),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// المتن بأبوابه، كل بيت بشطريه في سطرين متقابلين (يُلفّان على الشاشات الضيقة).
class MatnScreen extends StatefulWidget {
  const MatnScreen({super.key, required this.matn});

  final Matn matn;

  @override
  State<MatnScreen> createState() => _MatnScreenState();
}

class _MatnScreenState extends State<MatnScreen> {
  double _fontSize = 21;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final matn = widget.matn;
    final verseStyle = theme.textTheme.bodyLarge?.copyWith(
      fontFamily: 'Amiri',
      fontSize: _fontSize,
      height: 1.8,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(matn.title),
        actions: [
          IconButton(
            tooltip: context.tr('تصغير الخط', 'Smaller text'),
            icon: const Icon(Icons.text_decrease),
            onPressed: () =>
                setState(() => _fontSize = (_fontSize - 1).clamp(15, 32)),
          ),
          IconButton(
            tooltip: context.tr('تكبير الخط', 'Larger text'),
            icon: const Icon(Icons.text_increase),
            onPressed: () =>
                setState(() => _fontSize = (_fontSize + 1).clamp(15, 32)),
          ),
        ],
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (matn.fullTitle.isNotEmpty && matn.fullTitle != matn.title)
              Text(
                matn.fullTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontFamily: 'Amiri',
                ),
              ),
            Text(
              [
                matn.author,
                if (matn.death.isNotEmpty) 'ت ${context.digits(matn.death)}',
              ].join(' — '),
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium,
            ),
            const SizedBox(height: 8),
            for (final (title, verses) in matn.sections) ...[
              if (matn.sections.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontFamily: 'Amiri',
                      color: scheme.primary,
                    ),
                  ),
                ),
              for (final (number, first, second) in verses)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 34,
                        child: Text(
                          context.digits(number),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      Expanded(
                        // الشطر الأول من اليمين والثاني إلى اليسار، كما يُكتب
                        // البيت في المتون المطبوعة.
                        child: Column(
                          children: [
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(first, style: verseStyle),
                            ),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: Text(second, style: verseStyle),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 16),
            Text(matn.licenseNote, style: theme.textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}
