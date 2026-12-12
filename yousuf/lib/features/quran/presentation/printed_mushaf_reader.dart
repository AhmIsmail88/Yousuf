import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../../../core/prefs/shared_preferences_provider.dart';
import '../data/printed_mushaf_store.dart';
import 'mushaf_home_screen.dart' show ChooseMushafButton;
import 'quran_providers.dart';

const _nightKey = 'printed_mushaf.night';

/// عكس الإضاءة للقراءة الليلية (الأبيض أسود والحبر فاتح).
const _invert = ColorFilter.matrix(<double>[
  -0.88, 0, 0, 0, 235, //
  0, -0.88, 0, 0, 235, //
  0, 0, -0.88, 0, 235, //
  0, 0, 0, 1, 0, //
]);

/// عارض صفحات طبعة مصوّرة: تقليب من اليمين، تكبير، فهرس سور، وآخر صفحة.
class PrintedMushafReader extends ConsumerStatefulWidget {
  const PrintedMushafReader({
    super.key,
    required this.mushaf,
    this.asTab = false,
  });
  final PrintedMushaf mushaf;

  /// هي تبويب المصحف نفسه (لا شاشة فوق شاشة الاختيار).
  final bool asTab;

  @override
  ConsumerState<PrintedMushafReader> createState() =>
      _PrintedMushafReaderState();
}

class _PrintedMushafReaderState extends ConsumerState<PrintedMushafReader> {
  PrintedMushaf get m => widget.mushaf;
  String get _lastKey => 'printed_mushaf.last.${m.id}';

  late int _page;
  late final PageController _controller;
  late bool _night;
  bool _bar = true;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(sharedPreferencesProvider);
    _page = (prefs.getInt(_lastKey) ?? 1).clamp(1, m.pages);
    _night = prefs.getBool(_nightKey) ?? false;
    _controller = PageController(initialPage: _page - 1);
    unawaited(_prefetch());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPage(int index) {
    setState(() {
      _page = index + 1;
      _zoomed = false;
    });
    ref.read(sharedPreferencesProvider).setInt(_lastKey, _page);
    unawaited(_prefetch());
  }

  /// يجهّز الصفحات المجاورة حتى لا ينتظر القارئ عند التقليب.
  /// الصفحة المفتوحة أولاً، ثم جيرانها إن بقي عندها.
  Future<void> _prefetch() async {
    final page = _page;
    final store = ref.read(printedMushafStoreProvider);
    for (final p in [page, page + 1, page - 1, page + 2]) {
      if (!mounted || page != _page) return;
      if (p < 1 || p > m.pages) continue;
      try {
        await store.page(m, p);
      } catch (_) {
        return; // الصفحة المعروضة نفسها تُظهر الخطأ.
      }
    }
  }

  void _toggleNight() {
    setState(() => _night = !_night);
    ref.read(sharedPreferencesProvider).setBool(_nightKey, _night);
  }

  Future<void> _goToPage() async {
    final first = 1 + m.printedOffset;
    final last = m.pages + m.printedOffset;
    final n = await showDialog<int>(
      context: context,
      builder: (_) => _GoToPageDialog(first: first, last: last),
    );
    if (n != null && mounted) _jump(n.clamp(first, last) - m.printedOffset);
  }

  void _jump(int page) => _controller.jumpToPage(page - 1);

  Future<void> _index() async {
    final surahs = await ref.read(surahsProvider.future);
    if (!mounted) return;
    final page = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: ListView.builder(
          itemExtent: 56,
          itemCount: surahs.length,
          itemBuilder: (context, i) => ListTile(
            selected: surahs[i].id == m.surahAt(_page),
            leading: Text(context.digits('${surahs[i].id}')),
            title: Text(context.tr(surahs[i].nameAr, surahs[i].nameEn)),
            trailing: Text(context.digits('${m.surahs[i] + m.printedOffset}')),
            onTap: () => Navigator.pop(context, m.surahs[i]),
          ),
        ),
      ),
    );
    if (page != null && mounted) _jump(page);
  }

  @override
  Widget build(BuildContext context) {
    final surah = ref.watch(surahsProvider).value?[m.surahAt(_page) - 1];
    final title = [
      if (surah != null) context.tr(surah.nameAr, surah.nameEn),
      context.digits('${_page + m.printedOffset}'),
    ].join(' · ');
    return Scaffold(
      backgroundColor: _night ? Colors.black : Color(m.paper),
      appBar: _bar
          ? AppBar(
              toolbarHeight: 48,
              title: InkWell(
                onTap: _goToPage,
                child: Text(title, overflow: TextOverflow.ellipsis),
              ),
              actions: [
                if (widget.asTab) const ChooseMushafButton(),
                IconButton(
                  tooltip: context.tr('الوضع الليلي', 'Night mode'),
                  icon: Icon(
                    _night
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                  ),
                  onPressed: _toggleNight,
                ),
                IconButton(
                  tooltip: context.tr('فهرس السور', 'Surah index'),
                  icon: const Icon(Icons.format_list_numbered_rtl),
                  onPressed: _index,
                ),
              ],
            )
          : null,
      body: SafeArea(
        // المصحف يُقلَّب من اليمين مهما كانت لغة الواجهة.
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: PageView.builder(
            controller: _controller,
            itemCount: m.pages,
            physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
            onPageChanged: _onPage,
            itemBuilder: (context, i) => _PrintedPage(
              key: ValueKey('${m.id}-$i'),
              mushaf: m,
              page: i + 1,
              night: _night,
              onTap: () => setState(() => _bar = !_bar),
              onZoom: (z) {
                if (z != _zoomed) setState(() => _zoomed = z);
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _GoToPageDialog extends StatefulWidget {
  const _GoToPageDialog({required this.first, required this.last});
  final int first;
  final int last;

  @override
  State<_GoToPageDialog> createState() => _GoToPageDialogState();
}

class _GoToPageDialogState extends State<_GoToPageDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    // لوحة المفاتيح العربية قد تكتب الأرقام هندية.
    final western = _text.text.replaceAllMapped(
      RegExp('[٠-٩]'),
      (d) => '${d[0]!.codeUnitAt(0) - 0x0660}',
    );
    Navigator.pop(context, int.tryParse(western.trim()));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr('اذهب إلى صفحة', 'Go to page')),
    content: TextField(
      controller: _text,
      autofocus: true,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        hintText: context.digits('${widget.first} – ${widget.last}'),
      ),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('إلغاء', 'Cancel')),
      ),
      FilledButton(onPressed: _submit, child: Text(context.tr('اذهب', 'Go'))),
    ],
  );
}

class _PrintedPage extends ConsumerStatefulWidget {
  const _PrintedPage({
    super.key,
    required this.mushaf,
    required this.page,
    required this.night,
    required this.onTap,
    required this.onZoom,
  });
  final PrintedMushaf mushaf;
  final int page;
  final bool night;
  final VoidCallback onTap;

  /// صواب ما دامت الصفحة مكبّرة أو عليها إصبعان: يُوقَف التقليب.
  final ValueChanged<bool> onZoom;

  @override
  ConsumerState<_PrintedPage> createState() => _PrintedPageState();
}

class _PrintedPageState extends ConsumerState<_PrintedPage> {
  final _zoom = TransformationController();
  late Future<File> _file = _load();
  Offset _tapAt = Offset.zero;
  int _fingers = 0;

  Future<File> _load() async {
    try {
      return await ref
          .read(printedMushafStoreProvider)
          .page(widget.mushaf, widget.page);
    } catch (_) {
      // شبكة انقطعت: نعيد وحدنا بعد قليل ما دامت الصفحة معروضة.
      _retry?.cancel();
      if (mounted) _retry = Timer(const Duration(seconds: 8), _reload);
      rethrow;
    }
  }

  Timer? _retry;

  void _reload() {
    _retry?.cancel();
    if (!mounted) return;
    setState(() {
      _file = _load();
    });
  }

  bool get _isZoomed => _zoom.value.getMaxScaleOnAxis() > 1.01;

  @override
  void dispose() {
    _retry?.cancel();
    _zoom.dispose();
    super.dispose();
  }

  void _report() {
    if (!mounted) return;
    setState(() {});
    widget.onZoom(_isZoomed || _fingers > 1);
  }

  void _lift() {
    final wasPinching = _fingers > 1;
    if (_fingers > 0) _fingers--;
    if (wasPinching) _report();
  }

  void _doubleTap() {
    const s = 2.0;
    _zoom.value = _isZoomed
        ? Matrix4.identity()
        : (Matrix4.identity()
            ..translateByDouble(
              -_tapAt.dx * (s - 1),
              -_tapAt.dy * (s - 1),
              0,
              1,
            )
            ..scaleByDouble(s, s, 1, 1));
    _report();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File>(
      future: _file,
      builder: (context, snap) {
        // أثناء إعادة المحاولة تبقى نتيجة المحاولة السابقة في snap.
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) return _error(context);
        Widget image = Image.file(
          snap.data!,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (context, _, _) => _error(context),
        );
        if (widget.night) {
          image = ColorFiltered(colorFilter: _invert, child: image);
        }
        return LayoutBuilder(
          builder: (context, box) {
            // بالعرض: الصفحة بعرض الشاشة وتُمرَّر رأسياً.
            if (box.maxWidth > box.maxHeight) {
              return GestureDetector(
                onTap: widget.onTap,
                child: SingleChildScrollView(
                  child: SizedBox(
                    width: box.maxWidth,
                    child: FittedBox(fit: BoxFit.fitWidth, child: image),
                  ),
                ),
              );
            }
            return Listener(
              onPointerDown: (_) {
                _fingers++;
                if (_fingers > 1) _report();
              },
              onPointerUp: (_) => _lift(),
              onPointerCancel: (_) => _lift(),
              child: GestureDetector(
                onTap: widget.onTap,
                onDoubleTapDown: (d) => _tapAt = d.localPosition,
                onDoubleTap: _doubleTap,
                child: InteractiveViewer(
                  transformationController: _zoom,
                  maxScale: 4,
                  panEnabled: _isZoomed,
                  onInteractionEnd: (_) => _report(),
                  child: SizedBox(
                    width: box.maxWidth,
                    height: box.maxHeight,
                    child: image,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _error(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.tr(
            'تعذّر التنزيل — تحقّق من الاتصال',
            'Download failed — check your connection',
          ),
          style: TextStyle(color: widget.night ? Colors.white : Colors.black),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _reload,
          child: Text(context.tr('إعادة المحاولة', 'Retry')),
        ),
      ],
    ),
  );
}
