import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yousuf/app/theme/app_colors.dart';
import 'package:yousuf/core/utils/arabic_digits.dart';

import '../domain/quran_models.dart';
import 'quran_providers.dart';

/// قارئ المصحف: 604 صفحة بتقليب أفقي يمين→يسار (SPEC §7.3).
class MushafReaderScreen extends ConsumerStatefulWidget {
  const MushafReaderScreen({super.key, required this.initialPage});

  final int initialPage;

  @override
  ConsumerState<MushafReaderScreen> createState() => _MushafReaderScreenState();
}

class _MushafReaderScreenState extends ConsumerState<MushafReaderScreen> {
  late final PageController _controller;
  late int _currentPage;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(1, QuranRepositoryPageCount.total);
    _controller = PageController(initialPage: _currentPage - 1);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    final page = index + 1;
    setState(() => _currentPage = page);
    saveLastReadPage(page);
  }

  void _goTo(int page) {
    final target = page.clamp(1, QuranRepositoryPageCount.total);
    _controller.animateToPage(
      target - 1,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'المصحف',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        actions: [
          Center(
            child: Text(
              'ص ${toHindiDigits('$_currentPage')} / '
              '${toHindiDigits('${QuranRepositoryPageCount.total}')}',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                reverse: true,
                itemCount: QuranRepositoryPageCount.total,
                onPageChanged: _onPageChanged,
                itemBuilder: (context, index) => _MushafPage(
                  pageNumber: index + 1,
                  onAyahTap: _showAyahSheet,
                ),
              ),
            ),
            _ReaderControls(
              currentPage: _currentPage,
              onPrevious: () => _goTo(_currentPage + 1), // RTL: التالي يسار
              onNext: () => _goTo(_currentPage - 1),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAyahSheet(Ayah ayah, String surahName) async {
    final prefs = await SharedPreferences.getInstance();
    final bookmarkKey = 'quran.bookmarks';
    final marks = prefs.getStringList(bookmarkKey) ?? <String>[];
    final mark = '${ayah.surahId}:${ayah.number}';
    final isMarked = marks.contains(mark);

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: Text(
                '$surahName · آية ${toHindiDigits('${ayah.number}')}',
              ),
              subtitle: Text(
                'الجزء ${toHindiDigits('${ayah.juz ?? 1}')} · '
                'الصفحة ${toHindiDigits('${ayah.page}')}',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: const Text('نسخ الآية'),
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: ayah.text));
                if (sheetContext.mounted) Navigator.pop(sheetContext);
              },
            ),
            ListTile(
              leading: Icon(
                isMarked ? Icons.bookmark : Icons.bookmark_border,
              ),
              title: Text(isMarked ? 'إزالة العلامة' : 'إضافة علامة'),
              onTap: () async {
                if (isMarked) {
                  marks.remove(mark);
                } else {
                  marks.add(mark);
                }
                await prefs.setStringList(bookmarkKey, marks);
                if (sheetContext.mounted) Navigator.pop(sheetContext);
              },
            ),
            ListTile(
              leading: const Icon(Icons.translate_outlined),
              title: const Text('التفسير'),
              subtitle: const Text('قريباً — الميسر بعد إضافته للمحتوى'),
              enabled: false,
            ),
          ],
        ),
      ),
    );
  }
}

/// عدد صفحات المصحف (ثابت: مصحف المدينة 604).
class QuranRepositoryPageCount {
  QuranRepositoryPageCount._();

  static const int total = 604;
}

class _MushafPage extends ConsumerWidget {
  const _MushafPage({required this.pageNumber, required this.onAyahTap});

  final int pageNumber;
  final void Function(Ayah ayah, String surahName) onAyahTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pageAsync = ref.watch(quranPageProvider(pageNumber));
    final surahsAsync = ref.watch(surahsProvider);

    return pageAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('تعذر تحميل الصفحة: $error')),
      data: (page) {
        final surahs = surahsAsync.value ?? const <Surah>[];
        String surahName(int id) => surahs
            .where((surah) => surah.id == id)
            .map((surah) => surah.nameAr)
            .firstOrNull ??
            '';

        final spans = <InlineSpan>[];
        final first = page.firstAyah;
        if (first != null && first.number == 1) {
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: _SurahBanner(
                name: surahName(first.surahId),
                isMakki: surahs
                        .where((surah) => surah.id == first.surahId)
                        .firstOrNull
                        ?.isMakki ??
                    true,
              ),
            ),
          );
          if (first.surahId != 1 && first.surahId != 9) {
            spans.add(
              TextSpan(
                text: '\nبِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ\n',
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 19,
                  height: 1.9,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            );
          }
        }

        final ayahStyle = TextStyle(
          fontFamily: 'Amiri',
          fontSize: 23,
          height: 2.0,
          color: Theme.of(context).colorScheme.onSurface,
        );
        final numberStyle = TextStyle(
          fontFamily: 'Amiri',
          fontSize: 18,
          color: AppColors.deepSand,
        );

        for (final ayah in page.ayat) {
          spans.add(
            TextSpan(
              text: '${ayah.text} ',
              style: ayahStyle,
              recognizer: TapGestureRecognizer()
                ..onTap = () => onAyahTap(ayah, surahName(ayah.surahId)),
            ),
          );
          spans.add(
            TextSpan(
              text: '﴿${toArabicDigits('${ayah.number}')}﴾ ',
              style: numberStyle,
            ),
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.shadow),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'الجزء ${toHindiDigits('${page.ayat.firstOrNull?.juz ?? 1}')}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    Text(
                      'صفحة ${toHindiDigits('$pageNumber')}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text.rich(
                  TextSpan(children: spans),
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.justify,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SurahBanner extends StatelessWidget {
  const _SurahBanner({required this.name, required this.isMakki});

  final String name;
  final bool isMakki;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.shadow.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.brandTeal),
      ),
      child: Column(
        children: [
          Text(
            'سُورَةُ $name',
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontFamily: 'Amiri', color: AppColors.deepTeal),
          ),
          Text(
            isMakki ? 'مكية' : 'مدنية',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _ReaderControls extends StatelessWidget {
  const _ReaderControls({
    required this.currentPage,
    required this.onNext,
    required this.onPrevious,
  });

  final int currentPage;
  final VoidCallback onNext;
  final VoidCallback onPrevious;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          IconButton(
            onPressed: currentPage < QuranRepositoryPageCount.total
                ? onNext
                : null,
            icon: const Icon(Icons.arrow_forward_ios),
            tooltip: 'الصفحة التالية',
          ),
          Expanded(
            child: Text(
              'صفحة ${toHindiDigits('$currentPage')} من '
              '${toHindiDigits('${QuranRepositoryPageCount.total}')}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
          IconButton(
            onPressed: currentPage > 1 ? onPrevious : null,
            icon: const Icon(Icons.arrow_back_ios),
            tooltip: 'الصفحة السابقة',
          ),
        ],
      ),
    );
  }
}
