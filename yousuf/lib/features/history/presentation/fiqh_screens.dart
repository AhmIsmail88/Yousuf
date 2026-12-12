import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../../../core/pdf/pdf_reader_screen.dart';
import '../../../core/pdf/pdf_store.dart';
import '../domain/fiqh_catalog.dart';

String _megabytes(BuildContext context, int bytes) => context.tr(
  '${context.digits((bytes / 1048576).toStringAsFixed(1))} م.ب',
  '${(bytes / 1048576).toStringAsFixed(1)} MB',
);

/// تبويب «كتب المذاهب» في المكتبة: الكتب مجمّعة بالمذهب، ولكل كتاب مجلداته.
class FiqhSectionList extends ConsumerWidget {
  const FiqhSectionList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final worksAsync = ref.watch(fiqhWorksProvider);
    final downloaded = ref.watch(downloadedPdfsProvider).value ?? const {};
    final progress = ref.watch(pdfDownloadsProvider);
    return worksAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('$error')),
      data: (works) {
        final madhabs = <String>[];
        for (final w in works) {
          if (!madhabs.contains(w.madhab)) madhabs.add(w.madhab);
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
              child: Text(
                context.tr(
                  'نسخ مصوّرة من الطبعات المحققة — يُنزَّل كل مجلد على حدة ويُقرأ دون إنترنت',
                  'Scanned print editions — download each volume and read offline',
                ),
                style: theme.textTheme.labelSmall,
              ),
            ),
            for (final madhab in madhabs) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                child: Text(
                  context.tr('المذهب ال$madhab', madhab),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: scheme.primary,
                  ),
                ),
              ),
              for (final work in works.where((w) => w.madhab == madhab))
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
                      leading: Icon(
                        work.volumes.any((v) => downloaded.contains(v.pdf.key))
                            ? Icons.menu_book
                            : Icons.menu_book_outlined,
                        color: scheme.primary,
                        size: 30,
                      ),
                      title: Text(
                        work.title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontFamily: 'Amiri',
                        ),
                      ),
                      subtitle: Text(
                        [
                          work.deathHijri == null
                              ? work.author
                              : '${work.author} (ت ${context.digits(work.deathHijri!)}هـ)',
                          context.tr(
                            '${context.digits(work.volumes.length)} مجلد',
                            '${work.volumes.length} vol.',
                          ),
                          _megabytes(context, work.bytes),
                        ].join(' · '),
                      ),
                      trailing:
                          progress[work.volumes.first.pdf.key] != null &&
                              work.volumes.length == 1
                          ? SizedBox(
                              width: 26,
                              height: 26,
                              child: CircularProgressIndicator(
                                value: progress[work.volumes.first.pdf.key]! > 0
                                    ? progress[work.volumes.first.pdf.key]
                                    : null,
                                strokeWidth: 3,
                              ),
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: work.volumes.length == 1
                          ? () => openPdf(
                              context,
                              ref,
                              work.volumes.first.pdf,
                              work.title,
                            )
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => FiqhWorkScreen(work: work),
                              ),
                            ),
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

/// مجلدات كتاب: تنزيل كل مجلد وفتحه، والضغط المطوّل يحذفه.
class FiqhWorkScreen extends ConsumerWidget {
  const FiqhWorkScreen({super.key, required this.work});

  final FiqhWork work;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final downloaded = ref.watch(downloadedPdfsProvider).value ?? const {};
    final progress = ref.watch(pdfDownloadsProvider);
    final edition = [
      if (work.editor != null && work.editor!.isNotEmpty)
        context.tr('تحقيق ${work.editor}', 'Ed. ${work.editor}'),
      if (work.publisher != null && work.publisher!.isNotEmpty) work.publisher!,
    ].join(' · ');
    return Scaffold(
      appBar: AppBar(title: Text(work.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (edition.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
              child: Text(
                edition,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          for (final (i, volume) in work.volumes.indexed)
            Builder(
              builder: (context) {
                final key = volume.pdf.key;
                final p = progress[key];
                final isDownloaded = downloaded.contains(key);
                final title = context.tr(
                  'المجلد ${context.digits(i + 1)}',
                  'Volume ${i + 1}',
                );
                return ListTile(
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: scheme.surfaceContainerHigh,
                    child: Text(context.digits(i + 1)),
                  ),
                  title: Text(title),
                  subtitle: Text(_megabytes(context, volume.bytes)),
                  trailing: p != null
                      ? SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(
                            value: p > 0 ? p : null,
                            strokeWidth: 3,
                          ),
                        )
                      : Icon(
                          isDownloaded
                              ? Icons.download_done
                              : Icons.download_outlined,
                          color: isDownloaded ? scheme.primary : null,
                        ),
                  onTap: p != null
                      ? null
                      : () => openPdf(
                          context,
                          ref,
                          volume.pdf,
                          '${work.title} — $title',
                        ),
                  onLongPress: isDownloaded
                      ? () =>
                            ref.read(pdfDownloadsProvider.notifier).delete(key)
                      : null,
                );
              },
            ),
        ],
      ),
    );
  }
}
