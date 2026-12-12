import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yousuf/app/theme/app_theme.dart';
import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../../quran/presentation/mushaf_reader_screen.dart' show mushafAyahText;
import '../../quran/presentation/quran_providers.dart';

/// اسم من أسماء الله الحسنى كما في كتاب «شرح أسماء الله الحسنى في ضوء الكتاب
/// والسنة» للدكتور سعيد بن علي بن وهف القحطاني.
class AsmaName {
  const AsmaName({
    required this.id,
    required this.name,
    required this.nameAr,
    this.meaning,
    this.explanation,
    this.quranRefs = const [],
    this.hadith = const [],
    this.related = const [],
    this.bookPage,
    this.translitEn,
    this.titleEn,
    this.meaningEn,
    this.enPage,
  });

  factory AsmaName.fromRow(Map<String, Object?> row) => AsmaName(
    id: row['id']! as int,
    name: row['name']! as String,
    nameAr: row['name_ar']! as String,
    meaning: row['meaning'] as String?,
    explanation: row['explanation'] as String?,
    quranRefs: row['quran_refs'] == null
        ? const []
        : [
            for (final r in jsonDecode(row['quran_refs']! as String) as List)
              ((r as List)[0] as int, r[1] as int),
          ],
    hadith: row['hadith'] == null
        ? const []
        : [
            for (final h in jsonDecode(row['hadith']! as String) as List)
              (
                (h as Map)['text'] as String? ?? '',
                h['source'] as String? ?? '',
              ),
          ],
    related: row['related'] == null
        ? const []
        : (jsonDecode(row['related']! as String) as List).cast<String>(),
    bookPage: row['book_page'] as int?,
    translitEn: row['translit_en'] as String?,
    titleEn: row['title_en'] as String?,
    meaningEn: row['meaning_en'] as String?,
    enPage: row['en_page'] as int?,
  );

  final int id;
  final String name;
  final String nameAr;
  final String? meaning;
  final String? explanation;
  final List<(int surah, int ayah)> quranRefs;
  final List<(String text, String source)> hadith;
  final List<String> related;
  final int? bookPage;

  /// المعنى بالإنجليزية من كتيّب IslamHouse ([kAsmaEnSource])؛ null إن لم
  /// يرد الاسم فيه (لا نترجم من عندنا).
  final String? translitEn;
  final String? titleEn;
  final String? meaningEn;
  final int? enPage;
}

/// مصدر المعاني الإنجليزية.
const kAsmaEnSource =
    '“The Beautiful Names of Allah” — Muhammad Mustafa Bakri Assayyid '
    '(IslamHouse, 2014)';

final asmaProvider = FutureProvider<List<AsmaName>>((ref) async {
  final content = await ref.watch(contentDbProvider.future);
  return content.db
      .select('SELECT * FROM asma_husna ORDER BY id')
      .map(AsmaName.fromRow)
      .toList(growable: false);
});

const _bookTitle = 'شرح أسماء الله الحسنى في ضوء الكتاب والسنة';
const _bookAuthor = 'د. سعيد بن علي بن وهف القحطاني';

/// قسم أسماء الله الحسنى: شبكة الأسماء.
class AsmaScreen extends ConsumerWidget {
  const AsmaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(asmaProvider);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('أسماء الله الحسنى', 'Names of Allah')),
      ),
      body: names.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) => CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  context.tr(
                    'من كتاب «$_bookTitle» — $_bookAuthor',
                    'From “Sharh Asma’ Allah al-Husna” by Dr. Sa‘id al-Qahtani (Arabic)',
                  ),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(12),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 130,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1,
                ),
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final n = list[i];
                  return Material(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              AsmaDetailScreen(names: list, index: i),
                        ),
                      ),
                      child: Stack(
                        children: [
                          PositionedDirectional(
                            top: 6,
                            start: 8,
                            child: Text(
                              context.digits('${n.id}'),
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: scheme.outline),
                            ),
                          ),
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      n.nameAr,
                                      textDirection: TextDirection.rtl,
                                      style: TextStyle(
                                        fontFamily: 'Amiri',
                                        fontSize: 26,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.primary,
                                      ),
                                    ),
                                  ),
                                  if (!context.isArabic && n.titleEn != null)
                                    Text(
                                      n.titleEn!,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// صفحة الاسم: المعنى، والشرح، وآيات الاستدلال (من مصحف التطبيق)، والأحاديث.
class AsmaDetailScreen extends StatefulWidget {
  const AsmaDetailScreen({super.key, required this.names, required this.index});
  final List<AsmaName> names;
  final int index;

  @override
  State<AsmaDetailScreen> createState() => _AsmaDetailScreenState();
}

class _AsmaDetailScreenState extends State<AsmaDetailScreen> {
  late final PageController _pages = PageController(initialPage: widget.index);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.tr('أسماء الله الحسنى', 'Names of Allah')),
    ),
    body: PageView.builder(
      controller: _pages,
      itemCount: widget.names.length,
      itemBuilder: (context, i) => _AsmaPage(name: widget.names[i]),
    ),
  );
}

class _AsmaPage extends ConsumerWidget {
  const _AsmaPage({required this.name});
  final AsmaName name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final repo = ref.watch(quranRepositoryProvider).value;
    final arabicBody = TextStyle(
      fontFamily: 'Amiri',
      fontSize: 18,
      height: 1.9,
      color: scheme.onSurface,
    );
    Widget section(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary),
          ),
          const SizedBox(height: 6),
          ...children,
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Center(
          child: Text(
            context.digits('${name.id}'),
            style: theme.textTheme.labelMedium?.copyWith(color: scheme.outline),
          ),
        ),
        Text(
          name.nameAr,
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: 48,
            fontWeight: FontWeight.w700,
            color: scheme.primary,
          ),
        ),
        if (name.meaning != null)
          Text(
            name.meaning!,
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: arabicBody.copyWith(fontSize: 20),
          ),
        if (!context.isArabic) ...[
          if (name.translitEn != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${name.translitEn} — ${name.titleEn}',
                textAlign: TextAlign.center,
                textDirection: TextDirection.ltr,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          if (name.meaningEn != null)
            section(context.tr('المعنى بالإنجليزية', 'Meaning (English)'), [
              Text(
                name.meaningEn!,
                textDirection: TextDirection.ltr,
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
              ),
              const SizedBox(height: 4),
              Text(
                kAsmaEnSource,
                textDirection: TextDirection.ltr,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.outline,
                ),
              ),
            ])
          else
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                context.tr(
                  'لا ترجمة لهذا الاسم في المصدر الإنجليزي',
                  'This name has no English translation in our source.',
                ),
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall,
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              context.tr(
                'الشرح بالعربية كما في الكتاب',
                'The explanation is in Arabic, as in the book.',
              ),
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall,
            ),
          ),
        ],
        if (name.quranRefs.isNotEmpty && repo != null)
          section(context.tr('من القرآن الكريم', 'From the Qur’an'), [
            for (final (s, a) in name.quranRefs)
              if (repo.ayahOf(s, a) case final ayah?)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          mushafAyahText(ayah),
                          textDirection: TextDirection.rtl,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppTheme.quranFont,
                            fontFamilyFallback: AppTheme.quranFallback,
                            fontSize: 21,
                            height: 2.0,
                            color: scheme.onSurface,
                          ),
                        ),
                        Text(
                          context.digits(
                            context.tr(
                              '${repo.surah(s)?.nameAr ?? ''}، الآية $a',
                              '${repo.surah(s)?.nameEn ?? ''}, verse $a',
                            ),
                          ),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                ),
          ]),
        if (name.explanation != null)
          section(context.tr('الشرح', 'Explanation'), [
            Text(
              name.explanation!,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.justify,
              style: arabicBody,
            ),
          ]),
        if (name.hadith.isNotEmpty)
          section(context.tr('من السنة', 'From the Sunnah'), [
            for (final (text, source) in name.hadith)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        text,
                        textDirection: TextDirection.rtl,
                        style: arabicBody,
                      ),
                      if (source.isNotEmpty)
                        Text(
                          source,
                          textDirection: TextDirection.rtl,
                          style: theme.textTheme.labelSmall,
                        ),
                    ],
                  ),
                ),
              ),
          ]),
        if (name.related.isNotEmpty)
          section(context.tr('أسماء مقترنة', 'Related names'), [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              textDirection: TextDirection.rtl,
              children: [
                for (final r in name.related)
                  Chip(
                    label: Text(r, style: const TextStyle(fontFamily: 'Amiri')),
                  ),
              ],
            ),
          ]),
        const SizedBox(height: 20),
        Text(
          context.digits(
            '«$_bookTitle» — $_bookAuthor'
            '${name.bookPage == null ? '' : '، ص ${name.bookPage}'}',
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
          style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline),
        ),
      ],
    );
  }
}
