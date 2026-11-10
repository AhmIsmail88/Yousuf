import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yousuf/app/theme/app_colors.dart';
import 'package:yousuf/core/utils/arabic_digits.dart';

import '../data/quran_audio_repository.dart';
import '../domain/quran_models.dart';
import 'quran_providers.dart';

/// قارئ المصحف: 604 صفحة بتقليب يمين→يسار (SPEC §7.3)، مع تلاوة
/// المنشاوي (مرتل) تُحمَّل محلياً وتظليل الآية الجارية.
class MushafReaderScreen extends ConsumerStatefulWidget {
  const MushafReaderScreen({super.key, required this.initialPage});

  final int initialPage;

  @override
  ConsumerState<MushafReaderScreen> createState() => _MushafReaderScreenState();
}

class _MushafReaderScreenState extends ConsumerState<MushafReaderScreen> {
  late final PageController _controller;
  late int _currentPage;

  final AudioPlayer _player = AudioPlayer();
  final QuranAudioRepository _audio = QuranAudioRepository();
  StreamSubscription<ProcessingState>? _playerStateSub;

  List<Ayah> _queue = const <Ayah>[];
  int _queueIndex = 0;
  int? _playingAyahId;
  double? _downloadProgress;
  bool _preparing = false;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(1, QuranReaderPageCount.total);
    // RTL: التطبيق عربي، فالصفحة 1 في أقصى اليمين والتالية إلى اليسار.
    _controller = PageController(initialPage: _currentPage - 1);
    _playerStateSub = _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed && _queue.isNotEmpty) {
        unawaited(_playIndex(_queueIndex + 1));
      }
    });
  }

  @override
  void dispose() {
    _playerStateSub?.cancel();
    _player.dispose();
    _audio.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _onPageChanged(int index) {
    final page = index + 1;
    setState(() => _currentPage = page);
    saveLastReadPage(page);
  }

  void _goTo(int page) {
    final target = page.clamp(1, QuranReaderPageCount.total);
    _controller.animateToPage(
      target - 1,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  // ---------------- الصوت ----------------

  Future<void> _playIndex(int index) async {
    if (index < 0 || index >= _queue.length) {
      await _stopPlayback();
      return;
    }
    final ayah = _queue[index];
    setState(() {
      _queueIndex = index;
      _playingAyahId = ayah.id;
      _preparing = true;
    });
    if (ayah.page != _currentPage) _goTo(ayah.page);

    try {
      final file = await _audio.downloadAyah(ayah.id);
      await _player.setFilePath(file.path);
      await _player.play();
      // تحميل مسبق للآية التالية لتشغيل سلس
      if (index + 1 < _queue.length) {
        unawaited(_audio.downloadAyah(_queue[index + 1].id));
      }
    } catch (error) {
      _snack('تعذر تشغيل التلاوة — تحقق من الإنترنت');
      await _stopPlayback();
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  Future<void> _startPlaybackFrom(Ayah start) async {
    final repository = await ref.read(quranRepositoryProvider.future);
    final ayat = repository.ayatOfSurah(start.surahId);
    if (ayat.isEmpty) return;
    final index = ayat.indexWhere((ayah) => ayah.id == start.id);
    setState(() {
      _queue = ayat;
      _queueIndex = index < 0 ? 0 : index;
    });
    await _playIndex(_queueIndex);
  }

  Future<void> _startPlaybackFromPage(QuranPage page) async {
    if (page.ayat.isEmpty) return;
    await _startPlaybackFrom(page.ayat.first);
  }

  Future<void> _stopPlayback() async {
    await _player.stop();
    if (!mounted) return;
    setState(() => _playingAyahId = null);
  }

  Future<void> _togglePlayPause(QuranPage page) async {
    if (_playingAyahId != null) {
      if (_player.playing) {
        await _player.pause();
      } else {
        await _player.play();
      }
      setState(() {});
      return;
    }
    await _startPlaybackFromPage(page);
  }

  Future<void> _downloadSurahAudio() async {
    final page = ref.read(quranPageProvider(_currentPage)).value;
    if (page == null || page.ayat.isEmpty) return;
    final repository = await ref.read(quranRepositoryProvider.future);
    final surahId = page.ayat.first.surahId;
    final surah = repository.surah(surahId);
    final ayat = repository.ayatOfSurah(surahId);
    final ids = ayat.map((ayah) => ayah.id).toList(growable: false);
    final cached = await _audio.cachedCount(ids);
    if (!mounted) return;

    if (cached == ids.length) {
      _snack('صوت السورة محمّل بالكامل على جهازك');
      return;
    }

    final estimatedMb = (ids.length * 0.2).toStringAsFixed(0);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('تلاوة سورة ${surah?.nameAr ?? ''}'),
        content: Text(
          'بصوت ${QuranAudioRepository.reciterNameAr}\n\n'
          '${toHindiDigits('${ids.length}')} آية · حجم تقديري ~$estimatedMb م.ب\n'
          'محمّل منها: ${toHindiDigits('$cached')}\n\n'
          'تُحفظ الملفات على جهازك مرة واحدة وتعمل بدون إنترنت.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تحميل'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _downloadProgress = 0);
    try {
      await _audio.downloadSurah(
        ids,
        onProgress: (done, total) {
          if (mounted) setState(() => _downloadProgress = done / total);
        },
      );
      if (mounted) _snack('تم تحميل صوت سورة ${surah?.nameAr ?? ''}');
    } catch (_) {
      if (mounted) _snack('توقف التحميل — تحقق من الإنترنت وأعد المحاولة');
    } finally {
      if (mounted) setState(() => _downloadProgress = null);
    }
  }

  // ---------------- الواجهة ----------------

  @override
  Widget build(BuildContext context) {
    final pageAsync = ref.watch(quranPageProvider(_currentPage));
    final currentPage = pageAsync.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'المصحف',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        actions: [
          if (_downloadProgress != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    value: _downloadProgress,
                  ),
                ),
              ),
            )
          else ...[
            IconButton(
              tooltip: 'تحميل صوت السورة (المنشاوي)',
              icon: const Icon(Icons.download_for_offline_outlined),
              onPressed: _downloadSurahAudio,
            ),
            IconButton(
              tooltip: (_playingAyahId != null && _player.playing)
                  ? 'إيقاف مؤقت'
                  : 'استمع للتلاوة',
              icon: Icon(
                (_playingAyahId != null && _player.playing)
                    ? Icons.pause_circle_outline
                    : Icons.play_circle_outline,
              ),
              onPressed: currentPage == null
                  ? null
                  : () => _togglePlayPause(currentPage),
            ),
          ],
          Center(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: Text(
                'ص ${toHindiDigits('$_currentPage')} / '
                '${toHindiDigits('${QuranReaderPageCount.total}')}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: QuranReaderPageCount.total,
                onPageChanged: _onPageChanged,
                itemBuilder: (context, index) => _MushafPage(
                  pageNumber: index + 1,
                  playingAyahId: _playingAyahId,
                  onAyahTap: _showAyahSheet,
                ),
              ),
            ),
            if (_playingAyahId != null)
              _NowPlayingBar(
                playing: _player.playing,
                preparing: _preparing,
                label: _nowPlayingLabel(),
                onPlayPause: currentPage == null
                    ? null
                    : () => _togglePlayPause(currentPage),
                onStop: _stopPlayback,
              ),
            _ReaderControls(
              currentPage: _currentPage,
              onNext: () => _goTo(_currentPage + 1),
              onPrevious: () => _goTo(_currentPage - 1),
            ),
          ],
        ),
      ),
    );
  }

  String _nowPlayingLabel() {
    final ayah = _queue.isEmpty || _queueIndex >= _queue.length
        ? null
        : _queue[_queueIndex];
    if (ayah == null) return QuranAudioRepository.reciterNameAr;
    return '${QuranAudioRepository.reciterNameAr} · آية '
        '${toHindiDigits('${ayah.number}')}';
  }

  Future<void> _showAyahSheet(Ayah ayah, String surahName) async {
    final prefs = await SharedPreferences.getInstance();
    const bookmarkKey = 'quran.bookmarks';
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
              leading: const Icon(Icons.play_circle_outline),
              title: const Text('استمع من هذه الآية'),
              subtitle: const Text('تلاوة المنشاوي (مرتل)'),
              onTap: () {
                Navigator.pop(sheetContext);
                _startPlaybackFrom(ayah);
              },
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
              leading: Icon(isMarked ? Icons.bookmark : Icons.bookmark_border),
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
class QuranReaderPageCount {
  QuranReaderPageCount._();

  static const int total = 604;
}

class _MushafPage extends ConsumerWidget {
  const _MushafPage({
    required this.pageNumber,
    required this.onAyahTap,
    this.playingAyahId,
  });

  final int pageNumber;
  final void Function(Ayah ayah, String surahName) onAyahTap;
  final int? playingAyahId;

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

        final first = page.firstAyah;
        final startsSurah = first != null && first.number == 1;
        final surahIsMakki = startsSurah
            ? (surahs
                    .where((surah) => surah.id == first.surahId)
                    .firstOrNull
                    ?.isMakki ??
                true)
            : true;
        final spans = <InlineSpan>[];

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
          final isPlaying = ayah.id == playingAyahId;
          spans.add(
            TextSpan(
              text: '${ayah.text} ',
              style: isPlaying
                  ? ayahStyle.copyWith(
                      backgroundColor: AppColors.sand.withValues(alpha: 0.45),
                      fontWeight: FontWeight.w600,
                    )
                  : ayahStyle,
              recognizer: TapGestureRecognizer()
                ..onTap = () => onAyahTap(ayah, surahName(ayah.surahId)),
            ),
          );
          spans.add(
            TextSpan(
              text: '﴿${toArabicDigits('${ayah.number}')}﴾ ',
              style: isPlaying
                  ? numberStyle.copyWith(fontWeight: FontWeight.w700)
                  : numberStyle,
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
                      'الجزء '
                      '${toHindiDigits('${page.ayat.firstOrNull?.juz ?? 1}')}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    Text(
                      'صفحة ${toHindiDigits('$pageNumber')}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (startsSurah) ...[
                  _SurahBanner(
                    name: surahName(first.surahId),
                    isMakki: surahIsMakki,
                  ),
                  if (first.surahId != 1 && first.surahId != 9)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 19,
                          height: 1.9,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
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

/// شريط التشغيل: القارئ + زر إيقاف مؤقت + إيقاف.
class _NowPlayingBar extends StatelessWidget {
  const _NowPlayingBar({
    required this.playing,
    required this.preparing,
    required this.label,
    required this.onPlayPause,
    required this.onStop,
  });

  final bool playing;
  final bool preparing;
  final String label;
  final VoidCallback? onPlayPause;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.deepTeal,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          if (preparing)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          else
            IconButton(
              onPressed: onPlayPause,
              icon: Icon(
                playing ? Icons.pause : Icons.play_arrow,
                color: Colors.white,
              ),
              visualDensity: VisualDensity.compact,
            ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(color: Colors.white),
            ),
          ),
          IconButton(
            onPressed: onStop,
            icon: const Icon(Icons.stop, color: Colors.white),
            visualDensity: VisualDensity.compact,
            tooltip: 'إيقاف',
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
          // RTL: الصفحة التالية إلى اليسار
          IconButton(
            onPressed: currentPage < QuranReaderPageCount.total ? onNext : null,
            icon: const Icon(Icons.chevron_left),
            tooltip: 'الصفحة التالية',
          ),
          Expanded(
            child: Text(
              'صفحة ${toHindiDigits('$currentPage')} من '
              '${toHindiDigits('${QuranReaderPageCount.total}')}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
          IconButton(
            onPressed: currentPage > 1 ? onPrevious : null,
            icon: const Icon(Icons.chevron_right),
            tooltip: 'الصفحة السابقة',
          ),
        ],
      ),
    );
  }
}
