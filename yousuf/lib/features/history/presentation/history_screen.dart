import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../data/books_repository.dart';
import '../data/library_store.dart';
import '../domain/library_catalog.dart';
import '../../kids/presentation/tuhfa_screen.dart';
import 'fiqh_screens.dart';
import 'mutoon_screens.dart';

/// المكتبة: تبويب لكل قسم (الأذكار، المتون، السيرة والتاريخ…). يُنزَّل
/// الكتاب مرة ثم يُقرأ دون إنترنت، صفحةً صفحة مع فهرس فصوله وحفظ آخر موضع.
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloaded =
        ref.watch(downloadedLibraryProvider).value ?? const <String>{};
    final progress = ref.watch(libraryDownloadsProvider);
    // تبويب بلا كتب لا يظهر — إلا «المتون» ففيه تحفة الأطفال المضمّنة.
    final sections = [
      for (final section in librarySections)
        if (section == _mutun ||
            section == fiqhPdfSection ||
            libraryCatalog.any((b) => b.section == section))
          section,
    ];

    return DefaultTabController(
      length: sections.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('المكتبة', 'Library')),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final section in sections) Tab(text: section)],
          ),
        ),
        body: TabBarView(
          children: [
            for (final section in sections)
              _SectionList(
                section: section,
                downloaded: downloaded,
                progress: progress,
              ),
          ],
        ),
      ),
    );
  }
}

const String _mutun = 'المتون';
const String _islamWest = 'الإسلام والغرب';

class _SectionList extends StatelessWidget {
  const _SectionList({
    required this.section,
    required this.downloaded,
    required this.progress,
  });

  final String section;
  final Set<String> downloaded;
  final Map<String, double> progress;

  @override
  Widget build(BuildContext context) {
    if (section == fiqhPdfSection) return const FiqhSectionList();
    final theme = Theme.of(context);
    final books = libraryCatalog.where((b) => b.section == section);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Text(
            context.tr(
              'يُنزَّل الكتاب مرة واحدة ثم يُقرأ دون إنترنت',
              'Download once, read offline',
            ),
            style: theme.textTheme.labelSmall,
          ),
        ),
        if (section == _islamWest)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              context.tr(
                'نصوص مستخرجة آلياً من نسخ مصوّرة — قد يقع فيها خطأ مطبعي',
                'Text extracted from scanned copies — may contain typos',
              ),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.tertiary,
              ),
            ),
          ),
        if (section == _mutun) ...[const _TuhfaTile(), const MutoonTiles()],
        for (final book in books)
          LibraryBookTile(
            book: book,
            downloaded: downloaded.contains(book.slug),
            progress: progress[book.slug],
          ),
      ],
    );
  }
}

/// تحفة الأطفال: متن مضمّن في التطبيق (مع صوته في قسم الأطفال).
class _TuhfaTile extends StatelessWidget {
  const _TuhfaTile();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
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
            'تحفة الأطفال والغلمان',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontFamily: 'Amiri'),
          ),
          subtitle: Text(
            context.tr(
              'سليمان الجمزوري · في أحكام التجويد',
              'al-Jamzuri · tajweed rules',
            ),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const TuhfaScreen())),
        ),
      ),
    );
  }
}

/// بطاقة كتاب: تنزيله أو فتحه (وحذفه بالضغط المطوّل). تُستعمل في المكتبة
/// وفي قسم المسلمين الجدد.
class LibraryBookTile extends ConsumerWidget {
  const LibraryBookTile({
    super.key,
    required this.book,
    required this.downloaded,
    required this.progress,
  });

  final LibraryBook book;
  final bool downloaded;
  final double? progress;

  Future<void> _download(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.tr(
      'تعذّر تنزيل «${book.title}» — تحقق من الاتصال وأعد المحاولة',
      'Could not download — check your connection',
    );
    try {
      await ref.read(libraryDownloadsProvider.notifier).download(book);
    } catch (error) {
      debugPrint('[YousufLibrary] تعذّر تنزيل ${book.slug}: $error');
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('حذف الكتاب؟', 'Delete book?')),
        content: Text(
          context.tr(
            'يُحذف «${book.title}» من الجهاز، ويمكن تنزيله لاحقاً.',
            '${book.title} will be removed; you can download it again.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('حذف', 'Delete')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(libraryDownloadsProvider.notifier).delete(book.slug);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    // أقل من ميجابايت يُعرض بالكيلوبايت («٣٢ ك.ب» بدل «٠٫٠ م.ب»).
    final small = book.bytes < 1048576;
    final size = small
        ? context.tr(
            '${context.digits((book.bytes / 1024).round())} ك.ب',
            '${(book.bytes / 1024).round()} KB',
          )
        : context.tr(
            '${context.digits((book.bytes / 1048576).toStringAsFixed(1))} م.ب',
            '${(book.bytes / 1048576).toStringAsFixed(1)} MB',
          );
    final pages = context.tr(
      '${context.digits(book.pages)} صفحة',
      '${book.pages} pages',
    );
    // بعض الكتب بلا مؤلف مذكور: لا نبدأ السطر بفاصل.
    final by = book.author.isEmpty ? null : book.author;
    final Widget trailing;
    if (progress != null) {
      trailing = SizedBox(
        width: 26,
        height: 26,
        child: CircularProgressIndicator(
          value: progress! > 0 ? progress : null,
          strokeWidth: 3,
        ),
      );
    } else if (downloaded) {
      trailing = const Icon(Icons.chevron_right);
    } else {
      trailing = const Icon(Icons.download_outlined);
    }
    return Padding(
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
          leading: Icon(
            downloaded ? Icons.menu_book : Icons.menu_book_outlined,
            color: scheme.primary,
            size: 30,
          ),
          title: Text(
            book.title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontFamily: book.fontFamily),
          ),
          subtitle: Text(
            downloaded
                ? [?by, pages].join(' · ')
                : [?by, pages, context.tr('للتنزيل $size', size)].join(' · '),
          ),
          trailing: trailing,
          onTap: progress != null
              ? null
              : downloaded
              ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LibraryBookScreen(book: book),
                  ),
                )
              : () => _download(context, ref),
          onLongPress: downloaded ? () => _confirmDelete(context, ref) : null,
        ),
      ),
    );
  }
}

/// فهرس الكتاب: «تابع القراءة» ثم الفصول.
class LibraryBookScreen extends ConsumerWidget {
  const LibraryBookScreen({super.key, required this.book});

  final LibraryBook book;

  void _open(BuildContext context, WidgetRef ref, int page) {
    ref.read(bookPositionProvider.notifier).save(book.slug, page);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LibraryReader(book: book, initialPage: page),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dbAsync = ref.watch(libraryBookDbProvider(book.slug));
    final last = ref.watch(bookPositionProvider)[book.slug];
    return Scaffold(
      appBar: AppBar(title: Text(book.title)),
      body: dbAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
        data: (db) {
          final chapters = db.chapters();
          final license = db.meta('license');
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: chapters.length + 2,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: FilledButton.icon(
                    onPressed: () => _open(context, ref, last ?? 1),
                    icon: const Icon(Icons.chrome_reader_mode_outlined),
                    label: Text(
                      last != null && last > 1
                          ? context.tr(
                              'تابع القراءة — صفحة ${context.digits(last)}',
                              'Continue — page $last',
                            )
                          : context.tr('ابدأ القراءة', 'Start reading'),
                    ),
                  ),
                );
              }
              if (i == chapters.length + 1) {
                return Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    license,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                );
              }
              final chapter = chapters[i - 1];
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  isolateNumberRanges(chapter.title),
                  textDirection: book.isRtl ? null : TextDirection.ltr,
                  textAlign: TextAlign.start,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: chapter.volume == null
                    ? null
                    : Text(
                        context.tr(
                          'الجزء ${context.digits(chapter.volume!)}',
                          'Volume ${chapter.volume}',
                        ),
                      ),
                trailing: Text(context.digits(chapter.firstPage)),
                onTap: () => _open(context, ref, chapter.firstPage),
              );
            },
          );
        },
      ),
    );
  }
}

/// قارئ الكتاب صفحةً صفحة مع حفظ آخر صفحة. اتجاه التقليب يتبع الواجهة
/// العربية (السحب من اليسار إلى اليمين يقلّب للصفحة التالية) كالمصحف.
class LibraryReader extends ConsumerStatefulWidget {
  const LibraryReader({
    super.key,
    required this.book,
    required this.initialPage,
  });

  final LibraryBook book;

  /// تبدأ من ١.
  final int initialPage;

  @override
  ConsumerState<LibraryReader> createState() => _LibraryReaderState();
}

class _LibraryReaderState extends ConsumerState<LibraryReader> {
  late final PageController _controller = PageController(
    initialPage: widget.initialPage - 1,
  );
  double _fontSize = 20;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dbAsync = ref.watch(libraryBookDbProvider(widget.book.slug));
    final book = widget.book;
    // اتجاه النص وتقليب الصفحات يتبعان لغة الكتاب لا لغة الواجهة.
    final direction = book.isRtl ? TextDirection.rtl : TextDirection.ltr;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.book.title),
        actions: [
          IconButton(
            tooltip: context.tr('تصغير الخط', 'Smaller text'),
            icon: const Icon(Icons.text_decrease),
            onPressed: () =>
                setState(() => _fontSize = (_fontSize - 1).clamp(14, 34)),
          ),
          IconButton(
            tooltip: context.tr('تكبير الخط', 'Larger text'),
            icon: const Icon(Icons.text_increase),
            onPressed: () =>
                setState(() => _fontSize = (_fontSize + 1).clamp(14, 34)),
          ),
        ],
      ),
      body: dbAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
        data: (db) => Directionality(
          textDirection: direction,
          child: PageView.builder(
            controller: _controller,
            itemCount: db.pageCount,
            onPageChanged: (index) => ref
                .read(bookPositionProvider.notifier)
                .save(widget.book.slug, index + 1),
            itemBuilder: (context, index) {
              final page = db.page(index + 1);
              if (page == null) return const SizedBox.shrink();
              final printed = [
                if (page.volume != null)
                  context.tr(
                    'الجزء ${context.digits(page.volume!)}',
                    'Vol. ${page.volume}',
                  ),
                // بعض الكتب مصدرها HTML فموضعها ليس رقم صفحة مطبوعة.
                if (page.pageNum case final n?
                    when RegExp(r'^\d').hasMatch(n) && !n.contains('html'))
                  context.tr(
                    'ص ${context.digits(page.pageNum!)}',
                    'p. ${page.pageNum}',
                  ),
              ].join(' · ');
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isolateNumberRanges(page.chapter),
                      textDirection: direction,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontFamily: book.fontFamily,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SelectableText(
                      page.text,
                      textDirection: direction,
                      textAlign: TextAlign.justify,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontFamily: book.fontFamily,
                        fontSize: _fontSize,
                        height: book.isRtl ? 1.9 : 1.6,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      [
                        context.tr(
                          '${context.digits(page.index)} / ${context.digits(db.pageCount)}',
                          '${page.index} / ${db.pageCount}',
                        ),
                        if (printed.isNotEmpty) printed,
                      ].join('   ·   '),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// «1–20» داخل نص عربي يُعرض «20–1» (كل رقم مقطع مستقل في الاتجاه من
/// اليمين). نعزل النطاق باتجاه يسار←يمين فيبقى كما هو.
String isolateNumberRanges(String text) => text.replaceAllMapped(
  RegExp('[0-9\u0660-\u0669]+ *[\u2013-] *[0-9\u0660-\u0669]+'),
  (m) => '\u2066${m[0]}\u2069',
);
