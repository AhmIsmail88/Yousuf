import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../l10n/formatters.dart';
import '../l10n/tr.dart';
import '../prefs/shared_preferences_provider.dart';
import 'pdf_store.dart';

/// عارض PDF منزَّل: صفحاته الأصلية كما هي (كتب مصوّرة)، تمرير عمودي مع
/// التكبير، ويحفظ آخر صفحة لكل ملف فيفتح عليها في المرة التالية.
class PdfReaderScreen extends ConsumerStatefulWidget {
  const PdfReaderScreen({super.key, required this.asset, required this.title});

  final PdfAsset asset;
  final String title;

  static String positionKey(String key) => 'pdf.page.$key';

  @override
  ConsumerState<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends ConsumerState<PdfReaderScreen> {
  final _controller = PdfViewerController();
  String? _path;
  int _page = 1;
  int _pages = 0;

  @override
  void initState() {
    super.initState();
    _page =
        ref
            .read(sharedPreferencesProvider)
            .getInt(PdfReaderScreen.positionKey(widget.asset.key)) ??
        1;
    PdfStore.fileFor(widget.asset.key).then((file) {
      if (mounted) setState(() => _path = file.path);
    });
  }

  void _onPage(int? page) {
    if (page == null || page == _page) return;
    setState(() => _page = page);
    ref
        .read(sharedPreferencesProvider)
        .setInt(PdfReaderScreen.positionKey(widget.asset.key), page);
  }

  Future<void> _goTo() async {
    if (_pages == 0) return;
    final input = TextEditingController();
    final page = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('الذهاب إلى صفحة', 'Go to page')),
        content: TextField(
          controller: input,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: context.tr(
              '١ – ${context.digits(_pages)}',
              '1 – $_pages',
            ),
          ),
          onSubmitted: (v) => Navigator.pop(context, int.tryParse(v)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, int.tryParse(input.text)),
            child: Text(context.tr('اذهب', 'Go')),
          ),
        ],
      ),
    );
    if (page != null && page >= 1 && page <= _pages) {
      await _controller.goToPage(pageNumber: page);
    }
  }

  @override
  Widget build(BuildContext context) {
    final path = _path;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (_pages > 0)
            TextButton(
              onPressed: _goTo,
              child: Text(
                context.tr(
                  '${context.digits(_page)} / ${context.digits(_pages)}',
                  '$_page / $_pages',
                ),
              ),
            ),
        ],
      ),
      body: path == null
          ? const Center(child: CircularProgressIndicator())
          : Directionality(
              // ترتيب الصفحات من أعلى لأسفل لا يتأثر باتجاه الواجهة.
              textDirection: TextDirection.ltr,
              child: PdfViewer.file(
                path,
                controller: _controller,
                initialPageNumber: _page,
                params: PdfViewerParams(
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  onPageChanged: _onPage,
                  onViewerReady: (document, controller) {
                    if (mounted) {
                      setState(() => _pages = document.pages.length);
                    }
                  },
                  errorBannerBuilder: (context, error, stack, ref) {
                    debugPrint(
                      '[YousufPdf] تعذّر فتح ${widget.asset.key}: $error',
                    );
                    return Center(
                      child: Text(
                        context.tr(
                          'تعذّر فتح الملف — احذفه وأعد تنزيله',
                          'Could not open the file — delete and download it again',
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
    );
  }
}

/// ينزّل الملف إن لم يكن منزَّلاً (مع رسالة فشل) ثم يفتحه.
Future<void> openPdf(
  BuildContext context,
  WidgetRef ref,
  PdfAsset asset,
  String title,
) async {
  // لمسة ثانية أثناء التنزيل لا تفتح نسخة أخرى من الملف نفسه.
  if (ref.read(pdfDownloadsProvider).containsKey(asset.key)) return;
  final downloaded = ref.read(downloadedPdfsProvider).value ?? const {};
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final failed = context.tr(
    'تعذّر التنزيل — تحقق من الاتصال',
    'Download failed — check your connection',
  );
  if (!downloaded.contains(asset.key)) {
    try {
      await ref.read(pdfDownloadsProvider.notifier).download(asset);
      debugPrint('[YousufPdf] نُزّل ${asset.key}');
    } catch (error) {
      debugPrint('[YousufPdf] فشل تنزيل ${asset.key}: $error');
      messenger.showSnackBar(SnackBar(content: Text(failed)));
      return;
    }
  }
  await navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => PdfReaderScreen(asset: asset, title: title),
    ),
  );
}
