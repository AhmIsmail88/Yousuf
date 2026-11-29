import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../../../core/pdf/pdf_reader_screen.dart';
import '../../../core/pdf/pdf_store.dart';
import '../domain/kids_books.dart';

/// مكتبة قصص الأطفال: تصنيفات، وشبكة أغلفة. اللمس ينزّل الكتاب مرة ثم يفتحه
/// بصفحاته المصوّرة دون إنترنت، والضغط المطوّل يحذفه.
class KidsBooksScreen extends ConsumerStatefulWidget {
  const KidsBooksScreen({super.key});

  @override
  ConsumerState<KidsBooksScreen> createState() => _KidsBooksScreenState();
}

class _KidsBooksScreenState extends ConsumerState<KidsBooksScreen> {
  String? _category;

  @override
  Widget build(BuildContext context) {
    final booksAsync = ref.watch(kidsBooksProvider);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('قصص وكتب', 'Stories & books'))),
      body: booksAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
        data: (books) {
          final categories = <String>[];
          for (final b in books) {
            if (!categories.contains(b.category)) categories.add(b.category);
          }
          final shown = books
              .where((b) => _category == null || b.category == _category)
              .toList();
          return Column(
            children: [
              SizedBox(
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  children: [
                    for (final c in [null, ...categories])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          label: Text(c ?? context.tr('الكل', 'All')),
                          selected: _category == c,
                          onSelected: (_) => setState(() => _category = c),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 180,
                    childAspectRatio: 0.62,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: shown.length,
                  itemBuilder: (context, i) => _BookCard(book: shown[i]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BookCard extends ConsumerWidget {
  const _BookCard({required this.book});

  final KidsBook book;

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
      await ref.read(pdfDownloadsProvider.notifier).delete(book.pdf.key);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final downloaded =
        ref.watch(downloadedPdfsProvider).value?.contains(book.pdf.key) ??
        false;
    final progress = ref.watch(pdfDownloadsProvider)[book.pdf.key];
    final size = context.tr(
      '${context.digits((book.bytes / 1048576).toStringAsFixed(1))} م.ب',
      '${(book.bytes / 1048576).toStringAsFixed(1)} MB',
    );
    return Material(
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: InkWell(
        onTap: progress != null
            ? null
            : () => openPdf(context, ref, book.pdf, book.title),
        onLongPress: downloaded ? () => _confirmDelete(context, ref) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (book.hasCover)
                    Image.network(
                      book.coverUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _Placeholder(scheme: scheme),
                    )
                  else
                    _Placeholder(scheme: scheme),
                  if (progress != null)
                    Container(
                      color: Colors.black45,
                      alignment: Alignment.center,
                      child: CircularProgressIndicator(
                        value: progress > 0 ? progress : null,
                        color: Colors.white,
                      ),
                    ),
                  PositionedDirectional(
                    top: 6,
                    end: 6,
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: scheme.surface.withValues(alpha: 0.85),
                      child: Icon(
                        downloaded
                            ? Icons.download_done
                            : Icons.download_outlined,
                        size: 16,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text(
                    downloaded
                        ? context.tr(
                            '${context.digits(book.pages)} صفحة',
                            '${book.pages} pages',
                          )
                        : size,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: scheme.secondaryContainer,
    child: Icon(Icons.menu_book, size: 48, color: scheme.onSecondaryContainer),
  );
}
