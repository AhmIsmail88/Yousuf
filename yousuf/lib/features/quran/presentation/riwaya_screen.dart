import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../../../core/prefs/shared_preferences_provider.dart';
import '../../../core/share/share_card.dart';
import '../data/riwaya_store.dart';
import 'mushaf_home_screen.dart' show ChooseMushafButton;
import 'mushaf_reader_screen.dart'
    show MadinahSurahBanner, mushafLayout, showMushafStyleSheet;
import 'mushaf_frames_printed.dart';
import 'mushaf_ornate.dart';
import 'mushaf_style.dart';
import 'quran_providers.dart' show MushafPageTurn, mushafPageTurnProvider;

/// مصحف رواية غير حفص: فهرس السور بعدّها الخاص.
class RiwayaScreen extends ConsumerWidget {
  const RiwayaScreen(this.riwaya, {super.key, this.asTab = false});

  final Riwaya riwaya;

  /// هي تبويب المصحف نفسه (لا شاشة فوق شاشة الاختيار).
  final bool asTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mushaf = ref.watch(riwayaMushafProvider(riwaya));
    ref.watch(riwayaBookmarksProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = context.tr(riwaya.name, riwaya.nameEn);
    final version = riwaya.versionLabel;
    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: [if (asTab) const ChooseMushafButton()],
      ),
      body: mushaf.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (m) {
          if (m == null) return _DownloadCard(riwaya);
          final last = ref
              .read(sharedPreferencesProvider)
              .getInt(riwaya.lastSurahKey);
          return ListView(
            children: [
              if (last != null)
                ListTile(
                  leading: const Icon(Icons.bookmark_outline),
                  title: Text(context.tr('متابعة القراءة', 'Continue reading')),
                  subtitle: Text(
                    m.shortName(last),
                    style: TextStyle(
                      fontFamily: riwaya.fontFamily,
                      letterSpacing: 0,
                    ),
                  ),
                  onTap: () => _open(
                    context,
                    last,
                    page: ref
                        .read(sharedPreferencesProvider)
                        .getInt(riwaya.lastPageKey),
                  ),
                ),
              for (final (surah, ayah)
                  in ref.read(riwayaBookmarksProvider.notifier).of(riwaya))
                ListTile(
                  leading: Icon(Icons.bookmark, color: scheme.primary),
                  title: Text(
                    m.shortName(surah),
                    style: TextStyle(
                      fontFamily: riwaya.fontFamily,
                      letterSpacing: 0,
                    ),
                  ),
                  subtitle: Text(
                    context.digits(
                      context.tr(
                        'علامة · الآية $ayah',
                        'Bookmark · ayah $ayah',
                      ),
                    ),
                  ),
                  trailing: IconButton(
                    tooltip: context.tr('حذف العلامة', 'Remove bookmark'),
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => ref
                        .read(riwayaBookmarksProvider.notifier)
                        .toggle(riwaya, surah, ayah),
                  ),
                  onTap: () => _open(context, surah, ayah: ayah),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  context.digits(
                    context.tr(
                      'نص مجمع الملك فهد لطباعة المصحف الشريف ($name، الإصدار $version)',
                      'King Fahd Complex text ($name, version $version)',
                    ),
                  ),
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ),
              for (var s = 1; s <= 114; s++)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: scheme.secondaryContainer,
                    child: Text(
                      context.digits('$s'),
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                  title: Text(
                    m.shortName(s),
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: riwaya.fontFamily,
                      fontSize: 22,
                      letterSpacing: 0,
                    ),
                  ),
                  subtitle: Text(
                    context.digits(
                      context.tr(
                        '${m.counts[s - 1]} آية',
                        '${m.counts[s - 1]} verses',
                      ),
                    ),
                  ),
                  onTap: () => _open(context, s),
                ),
            ],
          );
        },
      ),
    );
  }

  void _open(BuildContext context, int surah, {int? ayah, int? page}) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => RiwayaReaderScreen(
          riwaya,
          initialSurah: surah,
          initialAyah: ayah,
          initialPage: page,
        ),
      ),
    );
  }
}

class _DownloadCard extends ConsumerWidget {
  const _DownloadCard(this.riwaya);
  final Riwaya riwaya;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(riwayaDownloadProvider(riwaya));
    final theme = Theme.of(context);
    final name = context.tr(riwaya.name, riwaya.nameEn);
    final sizeKb = (riwaya.bytes / 1024).round();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.menu_book_outlined,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              context.tr(
                'مصحف رواية $name بنص مجمع الملك فهد وخطه',
                'The $name mushaf with the King Fahd Complex text and font',
              ),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              context.digits(
                context.tr(
                  'يُنزَّل مرة واحدة (نحو $sizeKb ك.ب)',
                  'One-time download (about $sizeKb KB)',
                ),
              ),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            if (progress != null && progress >= 0)
              SizedBox(
                width: 220,
                child: LinearProgressIndicator(value: progress),
              )
            else ...[
              if (progress != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    context.tr(
                      'تعذّر التنزيل — تحقّق من الاتصال',
                      'Download failed — check your connection',
                    ),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              FilledButton.icon(
                onPressed: () =>
                    ref.read(riwayaDownloadProvider(riwaya).notifier).start(),
                icon: const Icon(Icons.download),
                label: Text(context.tr('تنزيل', 'Download')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// علامات آيات مصاحف الروايات — منفصلة عن علامات حفص لأن عدّ الآي يختلف.
/// كل علامة «الرواية:السورة:الآية»، والأحدث آخراً.
class RiwayaBookmarksNotifier extends Notifier<List<String>> {
  static const key = 'riwaya.bookmarks';

  @override
  List<String> build() =>
      ref.watch(sharedPreferencesProvider).getStringList(key) ?? const [];

  static String mark(Riwaya r, int surah, int ayah) => '${r.id}:$surah:$ayah';

  bool contains(Riwaya r, int surah, int ayah) =>
      state.contains(mark(r, surah, ayah));

  /// يضيف/يزيل علامة؛ true = صار معلَّماً.
  Future<bool> toggle(Riwaya r, int surah, int ayah) async {
    final m = mark(r, surah, ayah);
    final added = !state.contains(m);
    state = added ? [...state, m] : [...state]
      ..remove(m);
    await ref.read(sharedPreferencesProvider).setStringList(key, state);
    return added;
  }

  /// علامات رواية واحدة: (السورة، الآية)، الأحدث أولاً.
  List<(int, int)> of(Riwaya r) => [
    for (final m in state.reversed)
      if (m.split(':') case [final id, final s, final a] when id == r.id)
        (int.parse(s), int.parse(a)),
  ];
}

final riwayaBookmarksProvider =
    NotifierProvider<RiwayaBookmarksNotifier, List<String>>(
      RiwayaBookmarksNotifier.new,
    );

/// قراءة الرواية صفحةً صفحة كمصحفها المطبوع (٦٠٤ صفحة)، بإطار مصحف حفص
/// وزخرفته المختارة.
class RiwayaReaderScreen extends ConsumerStatefulWidget {
  const RiwayaReaderScreen(
    this.riwaya, {
    super.key,
    this.initialSurah = 1,
    this.initialAyah,
    this.initialPage,
  });
  final Riwaya riwaya;
  final int initialSurah;

  /// آية تُظلَّل عند الفتح (من العلامات).
  final int? initialAyah;

  /// صفحة بعينها («متابعة القراءة»)؛ تتقدّم على السورة.
  final int? initialPage;

  @override
  ConsumerState<RiwayaReaderScreen> createState() => _RiwayaReaderScreenState();
}

class _RiwayaReaderScreenState extends ConsumerState<RiwayaReaderScreen> {
  PageController? _pages;
  int? _selected;

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  void _remember(RiwayaMushaf mushaf, RiwayaPages pages, int page) {
    final prefs = ref.read(sharedPreferencesProvider);
    prefs.setInt(widget.riwaya.lastPageKey, page);
    final (first, _) = pages.rangeOf(page, mushaf.ayat.length);
    prefs.setInt(widget.riwaya.lastSurahKey, mushaf.surahAyahOf(first).$1);
  }

  Future<void> _ayahMenu(RiwayaMushaf mushaf, int index) async {
    setState(() => _selected = index);
    final riwaya = widget.riwaya;
    final (surah, number) = mushaf.surahAyahOf(index);
    final text = mushaf.ayat[index];
    final surahName = mushaf.shortName(surah);
    final reference = context.digits(
      context.tr(
        'سورة $surahName · الآية $number · رواية ${riwaya.name}',
        '${riwaya.nameEn} · surah $surah · ayah $number',
      ),
    );
    final bookmarks = ref.read(riwayaBookmarksProvider.notifier);
    final marked = bookmarks.contains(riwaya, surah, number);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                reference,
                style: Theme.of(sheet).textTheme.titleSmall,
              ),
            ),
            ListTile(
              leading: Icon(
                marked ? Icons.bookmark_remove : Icons.bookmark_add,
              ),
              title: Text(
                marked
                    ? context.tr('حذف العلامة', 'Remove bookmark')
                    : context.tr('إضافة علامة', 'Add bookmark'),
              ),
              onTap: () async {
                Navigator.pop(sheet);
                final messenger = ScaffoldMessenger.of(context);
                final addedText = context.tr(
                  'أُضيفت العلامة',
                  'Bookmark added',
                );
                final removedText = context.tr(
                  'حُذفت العلامة',
                  'Bookmark removed',
                );
                final added = await bookmarks.toggle(riwaya, surah, number);
                messenger.showSnackBar(
                  SnackBar(content: Text(added ? addedText : removedText)),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.ios_share),
              title: Text(context.tr('مشاركة', 'Share')),
              onTap: () {
                Navigator.pop(sheet);
                showShareSheet(
                  context,
                  text: text,
                  source: reference,
                  fontFamily: riwaya.fontFamily,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy),
              title: Text(context.tr('نسخ', 'Copy')),
              onTap: () {
                Navigator.pop(sheet);
                Clipboard.setData(ClipboardData(text: '$text\n$reference'));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(context.tr('نُسخت الآية', 'Copied'))),
                );
              },
            ),
          ],
        ),
      ),
    );
    if (mounted) setState(() => _selected = null);
  }

  @override
  Widget build(BuildContext context) {
    final mushaf = ref.watch(riwayaMushafProvider(widget.riwaya)).value;
    final pages = ref.watch(riwayaPagesProvider).value?[widget.riwaya.id];
    if (mushaf == null || pages == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_pages == null) {
      final focus = mushaf.indexOf(
        widget.initialSurah,
        widget.initialAyah ?? 1,
      );
      final page = (widget.initialPage ?? pages.pageOf(focus)).clamp(
        1,
        pages.count,
      );
      _pages = PageController(initialPage: page - 1);
      if (widget.initialAyah != null) _selected = focus;
      _remember(mushaf, pages, page);
    }
    final pageTurn = ref.watch(mushafPageTurnProvider);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 44,
        actions: [
          IconButton(
            tooltip: context.tr('شكل الصفحة', 'Page style'),
            icon: const Icon(Icons.palette_outlined),
            onPressed: () => showMushafStyleSheet(context),
          ),
        ],
      ),
      body: SafeArea(
        child: PageView.builder(
          controller: _pages,
          scrollDirection: pageTurn == MushafPageTurn.vertical
              ? Axis.vertical
              : Axis.horizontal,
          itemCount: pages.count,
          onPageChanged: (i) {
            if (_selected != null) setState(() => _selected = null);
            _remember(mushaf, pages, i + 1);
          },
          itemBuilder: (context, i) => _RiwayaPage(
            riwaya: widget.riwaya,
            mushaf: mushaf,
            pages: pages,
            page: i + 1,
            selected: _selected,
            onAyahTap: (index) => _ayahMenu(mushaf, index),
          ),
        ),
      ),
    );
  }
}

/// صفحة واحدة من مصحف الرواية: الترويسة (الجزء والسورة)، والآيات بفواصل
/// السور، ورقم الصفحة — داخل إطار مصحف حفص المختار.
class _RiwayaPage extends ConsumerStatefulWidget {
  const _RiwayaPage({
    required this.riwaya,
    required this.mushaf,
    required this.pages,
    required this.page,
    required this.selected,
    required this.onAyahTap,
  });

  final Riwaya riwaya;
  final RiwayaMushaf mushaf;
  final RiwayaPages pages;
  final int page;
  final int? selected;
  final void Function(int index) onAyahTap;

  @override
  ConsumerState<_RiwayaPage> createState() => _RiwayaPageState();
}

class _RiwayaPageState extends ConsumerState<_RiwayaPage> {
  final Map<int, TapGestureRecognizer> _taps = {};

  @override
  void dispose() {
    for (final t in _taps.values) {
      t.dispose();
    }
    super.dispose();
  }

  TapGestureRecognizer _tap(int index) => _taps.putIfAbsent(
    index,
    () => TapGestureRecognizer()..onTap = () => widget.onAyahTap(index),
  );

  static String _digits(int n) => n
      .toString()
      .split('')
      .map((d) => String.fromCharCode(0x0660 + int.parse(d)))
      .join();

  @override
  Widget build(BuildContext context) {
    final riwaya = widget.riwaya;
    final mushaf = widget.mushaf;
    final media = MediaQuery.sizeOf(context);
    final chrome = mushafLayout(
      width: media.width,
      height: media.height,
    ).fontScale;
    final appearance = ref.watch(mushafAppearanceProvider);
    ref.watch(riwayaBookmarksProvider);
    final marked = {
      for (final (s, a)
          in ref.read(riwayaBookmarksProvider.notifier).of(riwaya))
        mushaf.indexOf(s, a),
    };
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final paper = dark ? scheme.surfaceContainerLow : appearance.paper.color;
    final ink = dark ? scheme.onSurface : const Color(0xFF1B1B1B);
    final ornate = appearance.frame == MushafFrameStyle.ornate;
    final printed = PrintedFrames.handles(appearance.frame);
    final cartouches = PrintedFrames.hasCartouches(appearance.frame);
    final framed = appearance.frame != MushafFrameStyle.none;
    final numberColor = dark
        ? const Color(0xFFC9B394)
        : ornate
        ? const Color(0xFF1F6FA3)
        : const Color(0xFF876A44);
    final selectedTint = scheme.primaryContainer.withValues(alpha: 0.8);

    final (from, to) = widget.pages.rangeOf(widget.page, mushaf.ayat.length);
    // مقاطع الصفحة: كل سورة تبدأ فيها لها فاصلها (إطار الاسم والبسملة).
    final segments = <(int surah, bool starts, List<int> ayat)>[];
    for (var i = from; i < to; i++) {
      final (surah, number) = mushaf.surahAyahOf(i);
      if (segments.isEmpty || number == 1) {
        segments.add((surah, number == 1, <int>[]));
      }
      segments.last.$3.add(i);
    }
    final firstSurah = segments.isEmpty ? 1 : segments.first.$1;
    final surahTitle = mushaf.shortName(firstSurah);

    final headerStyle = TextStyle(
      fontFamily: 'Amiri',
      fontSize: 13.5 * chrome,
      height: 1.3,
      color: ornate ? MadinahOrnament.navy : numberColor,
    );
    final juzText = 'الجزء ${_digits(widget.pages.juz[widget.page - 1])}';
    final header = Padding(
      padding: EdgeInsets.only(bottom: 6 * chrome),
      child: Row(
        textDirection: TextDirection.rtl,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          ornate
              ? MadinahCartouche(child: Text(juzText, style: headerStyle))
              : Text(juzText, style: headerStyle),
          if (!cartouches)
            ornate
                ? MadinahCartouche(
                    child: Text(
                      surahTitle,
                      textDirection: TextDirection.rtl,
                      style: headerStyle.copyWith(
                        fontFamily: riwaya.fontFamily,
                        letterSpacing: 0,
                      ),
                    ),
                  )
                : Text(
                    surahTitle,
                    textDirection: TextDirection.rtl,
                    style: headerStyle.copyWith(
                      fontFamily: riwaya.fontFamily,
                      letterSpacing: 0,
                    ),
                  ),
        ],
      ),
    );
    final pageText = _digits(widget.page);
    final footer = cartouches
        ? const SizedBox.shrink()
        : Padding(
            padding: EdgeInsets.only(top: 4 * chrome),
            child: Center(
              child: ornate
                  ? MadinahCartouche(
                      compact: true,
                      child: Text(
                        pageText,
                        style: headerStyle.copyWith(fontSize: 14 * chrome),
                      ),
                    )
                  : Text(
                      pageText,
                      style: headerStyle.copyWith(fontSize: 14 * chrome),
                    ),
            ),
          );

    TextStyle ayahStyle(double size) => TextStyle(
      fontFamily: riwaya.fontFamily,
      fontSize: size,
      height: 1.9,
      letterSpacing: 0,
      wordSpacing: 0,
      color: ink,
    );

    TextSpan spansOf(List<int> ayat, double size) => TextSpan(
      style: ayahStyle(size),
      children: [
        for (final i in ayat) ...[
          TextSpan(
            // مسافة لا تنكسر: رقم الآية لا ينفصل عنها في أول السطر التالي.
            text: '${mushaf.ayat[i]} ',
            recognizer: _tap(i),
            style: widget.selected == i
                ? TextStyle(backgroundColor: selectedTint)
                : null,
          ),
          TextSpan(
            // خطوط الإصدار ٣ ترسم الزخرفة حول الرقم من علامة نهاية الآية قبله.
            text:
                '${riwaya.version >= 30 ? '۝' : ''}${_digits(mushaf.surahAyahOf(i).$2)} ',
            recognizer: _tap(i),
            style: TextStyle(
              color: marked.contains(i) ? scheme.primary : numberColor,
              backgroundColor: widget.selected == i ? selectedTint : null,
            ),
          ),
        ],
      ],
    );

    Widget body(double width, double height) {
      final scaler = MediaQuery.textScalerOf(context);
      double bannerHeight(double size) => size * 2.0;
      // ارتفاع الصفحة بحجم خط [size] — لاختيار أكبر حجم تتسع له الصفحة.
      double measure(double size) {
        var h = 0.0;
        for (final (surah, starts, ayat) in segments) {
          if (starts) {
            h += bannerHeight(size) + 4;
            final basmala = mushaf.basmalaFor(surah);
            if (basmala != null) {
              final p = TextPainter(
                text: TextSpan(text: basmala, style: ayahStyle(size * 0.92)),
                textDirection: TextDirection.rtl,
                textScaler: scaler,
              )..layout(maxWidth: width);
              h += p.height;
              p.dispose();
            }
          }
          final p = TextPainter(
            text: spansOf(ayat, size),
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.justify,
            textScaler: scaler,
          )..layout(maxWidth: width);
          h += p.height;
          p.dispose();
        }
        return h;
      }

      final fixed = switch (appearance.textSize) {
        MushafTextSize.page => null,
        MushafTextSize.medium => 22.0 * chrome,
        MushafTextSize.large => 25.0 * chrome,
        MushafTextSize.xlarge => 29.0 * chrome,
      };
      var size = fixed;
      if (size == null) {
        var lo = 10.0, hi = 34.0 * chrome;
        for (var k = 0; k < 9; k++) {
          final mid = (lo + hi) / 2;
          if (measure(mid) <= height) {
            lo = mid;
          } else {
            hi = mid;
          }
        }
        size = lo;
      }
      final column = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: fixed == null
            ? MainAxisAlignment.spaceEvenly
            : MainAxisAlignment.start,
        children: [
          for (final (surah, starts, ayat) in segments) ...[
            if (starts) ...[
              MadinahSurahBanner(
                surahId: surah,
                name: mushaf.shortName(surah),
                height: bannerHeight(size),
              ),
              const SizedBox(height: 4),
              if (mushaf.basmalaFor(surah) case final basmala?)
                Text(
                  basmala,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: ayahStyle(size * 0.92),
                ),
            ],
            Text.rich(
              spansOf(ayat, size),
              textAlign: TextAlign.justify,
              textDirection: TextDirection.rtl,
            ),
          ],
        ],
      );
      return fixed == null ? column : SingleChildScrollView(child: column);
    }

    final inner = ornate || printed
        ? EdgeInsets.fromLTRB(4 * chrome, 2 * chrome, 4 * chrome, 2 * chrome)
        : EdgeInsets.fromLTRB(
            (framed ? 14 : 10) * chrome,
            (framed ? 10 : 6) * chrome,
            (framed ? 14 : 10) * chrome,
            (framed ? 10 : 6) * chrome,
          );
    return Padding(
      padding: const EdgeInsets.all(4),
      child: MushafPageFrame(
        style: appearance.frame,
        paper: paper,
        padding: inner,
        title: surahTitle,
        pageLabel: pageText,
        child: Column(
          children: [
            header,
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) =>
                    body(box.maxWidth - 2, box.maxHeight - 2),
              ),
            ),
            footer,
          ],
        ),
      ),
    );
  }
}
