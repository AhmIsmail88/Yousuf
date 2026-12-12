import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../../history/data/library_store.dart';
import '../../history/domain/library_catalog.dart';
import '../../history/presentation/history_screen.dart';
import '../../quran/presentation/quran_player.dart';
import '../data/video_store.dart';
import '../domain/first_week.dart';
import '../domain/new_muslims_catalog.dart';
import 'first_week_view.dart';

/// «المسلمون الجدد»: كتب بلغة القارئ (تصفية حسب اللغة) ومرئيات عملية
/// للطهارة والصلاة. تبدأ التصفية بلغة الواجهة إن وُجدت لها كتب.
class NewMuslimsScreen extends ConsumerStatefulWidget {
  const NewMuslimsScreen({super.key});

  @override
  ConsumerState<NewMuslimsScreen> createState() => _NewMuslimsScreenState();
}

class _NewMuslimsScreenState extends ConsumerState<NewMuslimsScreen> {
  /// null = كل اللغات.
  String? _language;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final ui = context.uiLanguage.split('_').first;
    if (ui != 'ar' && newMuslimBooks.any((b) => b.language == ui)) {
      _language = ui;
    } else if (ui != 'ar') {
      _language = 'en';
    }
  }

  @override
  Widget build(BuildContext context) {
    final week = ref.watch(firstWeekProvider).value;
    final languages = <String>{
      for (final book in newMuslimBooks) book.language,
      for (final video in newMuslimVideos) video.language,
      ...?week?.tracks.keys,
      for (final video in week?.videos ?? const <PublisherLink>[])
        video.language,
    }.toList()..sort((a, b) => _languageRank(a).compareTo(_languageRank(b)));

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('المسلمون الجدد', 'New Muslims')),
          bottom: TabBar(
            tabs: [
              Tab(
                icon: const Icon(Icons.flag_outlined),
                text: context.tr('ابدأ هنا', 'Start here'),
              ),
              Tab(
                icon: const Icon(Icons.menu_book_outlined),
                text: context.tr('الكتب', 'Books'),
              ),
              Tab(
                icon: const Icon(Icons.ondemand_video_outlined),
                text: context.tr('المرئيات', 'Videos'),
              ),
            ],
          ),
        ),
        body: Column(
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
                  _LanguageChip(
                    label: context.tr('كل اللغات', 'All languages'),
                    selected: _language == null,
                    onTap: () => setState(() => _language = null),
                  ),
                  for (final code in languages)
                    _LanguageChip(
                      label: contentLanguageNames[code] ?? code,
                      selected: _language == code,
                      onTap: () => setState(() => _language = code),
                    ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  FirstWeekView(language: _language),
                  _BooksTab(language: _language),
                  _VideosTab(language: _language),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// الإنجليزية ثم العربية ثم الباقي بترتيب ثابت.
int _languageRank(String code) {
  const order = ['en', 'ar', 'fr', 'es', 'pt', 'id', 'ru', 'zh', 'hi', 'sw'];
  final i = order.indexOf(code);
  return i < 0 ? order.length : i;
}

class _LanguageChip extends StatelessWidget {
  const _LanguageChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    ),
  );
}

class _BooksTab extends ConsumerWidget {
  const _BooksTab({required this.language});

  final String? language;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final downloaded =
        ref.watch(downloadedLibraryProvider).value ?? const <String>{};
    final progress = ref.watch(libraryDownloadsProvider);
    final books = newMuslimBooks
        .where((b) => language == null || b.language == language)
        .toList();
    final links = [
      for (final l
          in ref.watch(firstWeekProvider).value?.links ??
              const <PublisherLink>[])
        if (language == null || l.language == language) l,
    ];
    if (books.isEmpty && links.isEmpty) {
      return Center(
        child: Text(
          context.tr('لا كتب بهذه اللغة بعد', 'No books in this language yet'),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Text(
            context.tr(
              'يُنزَّل الكتاب مرة ثم يُقرأ دون إنترنت · نص مستخرج آلياً من ملف PDF وقد يقع فيه خطأ',
              'Download once, read offline · text extracted from PDF, may contain typos',
            ),
            style: theme.textTheme.labelSmall,
          ),
        ),
        for (final (key, ar, en) in newMuslimTopics)
          if (books.any((b) => b.topic == key)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
              child: Text(
                context.tr(ar, en),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            for (final LibraryBook book in books.where((b) => b.topic == key))
              LibraryBookTile(
                book: book,
                downloaded: downloaded.contains(book.slug),
                progress: progress[book.slug],
              ),
          ],
        if (links.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Text(
              context.tr(
                'للقراءة على موقع الناشر',
                'Read on the publisher’s site',
              ),
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          for (final l in links)
            PublisherLinkTile(link: l, icon: Icons.menu_book_outlined),
        ],
      ],
    );
  }
}

String _duration(BuildContext context, int seconds) {
  final m = seconds ~/ 60;
  final s = (seconds % 60).toString().padLeft(2, '0');
  return context.digits('$m:$s');
}

String _megabytes(BuildContext context, int bytes) => context.tr(
  '${context.digits((bytes / 1048576).round())} م.ب',
  '${(bytes / 1048576).round()} MB',
);

class _VideosTab extends ConsumerWidget {
  const _VideosTab({required this.language});

  final String? language;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final downloaded =
        ref.watch(downloadedVideosProvider).value ?? const <String>{};
    final progress = ref.watch(videoDownloadsProvider);
    final videos = newMuslimVideos
        .where((v) => language == null || v.language == language)
        .toList();
    final external = [
      for (final v
          in ref.watch(firstWeekProvider).value?.videos ??
              const <PublisherLink>[])
        if (language == null || v.language == language) v,
    ];
    if (videos.isEmpty && external.isEmpty) {
      return Center(
        child: Text(
          context.tr(
            'لا مرئيات بهذه اللغة بعد',
            'No videos in this language yet',
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Text(
            context.tr(
              'شاهد بالبث، أو نزّل المقطع لتشاهده دون إنترنت',
              'Stream, or download a video to watch offline',
            ),
            style: theme.textTheme.labelSmall,
          ),
        ),
        for (final (topic, ar, en) in [
          (videoTopicTahara, 'الطهارة', 'Purification'),
          (videoTopicSalah, 'الصلاة', 'Prayer'),
        ])
          if (videos.any((v) => v.topic == topic)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
              child: Text(
                context.tr(ar, en),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            for (final video in videos.where((v) => v.topic == topic))
              _VideoTile(
                video: video,
                downloaded: downloaded.contains(video.slug),
                progress: progress[video.slug],
              ),
          ],
        if (external.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
            child: Text(
              context.tr(
                'على موقع IslamHouse (تُشاهد هناك)',
                'On IslamHouse (watch there)',
              ),
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          for (final (topic, ar, en) in publisherVideoTopics)
            if (external.any((v) => v.topic == topic)) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                child: Text(
                  context.tr(ar, en),
                  style: theme.textTheme.labelLarge,
                ),
              ),
              for (final v in external.where((v) => v.topic == topic))
                PublisherLinkTile(link: v, icon: Icons.ondemand_video_outlined),
            ],
        ],
      ],
    );
  }
}

class _VideoTile extends ConsumerWidget {
  const _VideoTile({
    required this.video,
    required this.downloaded,
    required this.progress,
  });

  final NewMuslimVideo video;
  final bool downloaded;
  final double? progress;

  Future<void> _download(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.tr(
      'تعذّر التنزيل — تحقق من الاتصال',
      'Download failed — check your connection',
    );
    try {
      await ref.read(videoDownloadsProvider.notifier).download(video);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('حذف المقطع؟', 'Delete video?')),
        content: Text(
          context.tr(
            'يُحذف «${video.title}» من الجهاز، ويمكن تنزيله لاحقاً.',
            '${video.title} will be removed; you can download it again.',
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
      await ref.read(videoDownloadsProvider.notifier).delete(video);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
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
      trailing = Icon(Icons.download_done, color: scheme.primary);
    } else {
      trailing = IconButton(
        tooltip: context.tr('تنزيل', 'Download'),
        icon: const Icon(Icons.download_outlined),
        onPressed: () => _download(context, ref),
      );
    }
    final details = [
      if (video.channel.isNotEmpty) video.channel,
      _duration(context, video.seconds),
      if (!downloaded) _megabytes(context, video.bytes),
    ].join(' · ');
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
          contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 4, 8, 4),
          leading: Icon(
            Icons.play_circle_outline,
            color: scheme.primary,
            size: 34,
          ),
          title: Text(
            video.title,
            textDirection: video.language == 'ar'
                ? TextDirection.rtl
                : TextDirection.ltr,
          ),
          subtitle: Text(details),
          trailing: trailing,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => VideoPlayerScreen(video: video),
            ),
          ),
          onLongPress: downloaded ? () => _confirmDelete(context, ref) : null,
        ),
      ),
    );
  }
}

/// مشغّل المقطع: من الملف المنزَّل إن وُجد وإلا بالبث. يوقف تلاوة القرآن
/// الجارية مؤقتاً حتى لا يتداخل الصوتان، ويسمح بالوضع الأفقي داخل الشاشة.
class VideoPlayerScreen extends ConsumerStatefulWidget {
  const VideoPlayerScreen({super.key, required this.video});

  final NewMuslimVideo video;

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen> {
  VideoPlayerController? _controller;
  Object? _error;
  bool _showControls = true;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    if (ref.read(quranPlayerProvider).playing) {
      unawaited(ref.read(quranPlayerProvider.notifier).togglePause());
    }
    final File? local = await VideoStore.localFile(widget.video);
    final controller = local != null
        ? VideoPlayerController.file(local)
        : VideoPlayerController.networkUrl(Uri.parse(widget.video.url));
    try {
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onTick);
      setState(() => _controller = controller);
      await controller.play();
      _scheduleHide();
    } catch (error) {
      await controller.dispose();
      if (mounted) setState(() => _error = error);
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted && (_controller?.value.isPlaying ?? false)) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleHide();
  }

  Future<void> _togglePlay() async {
    final c = _controller;
    if (c == null) return;
    if (c.value.isPlaying) {
      await c.pause();
      _hide?.cancel();
      setState(() => _showControls = true);
    } else {
      if (c.value.position >= c.value.duration) await c.seekTo(Duration.zero);
      await c.play();
      _scheduleHide();
    }
  }

  Future<void> _skip(int seconds) async {
    final c = _controller;
    if (c == null) return;
    final target = c.value.position + Duration(seconds: seconds);
    await c.seekTo(
      target < Duration.zero
          ? Duration.zero
          : (target > c.value.duration ? c.value.duration : target),
    );
    _scheduleHide();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  String _clock(Duration d) {
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return context.digits('$m:$s');
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final Widget body;
    if (_error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            context.tr(
              'تعذّر تشغيل المقطع — تحقق من الاتصال',
              'Could not play the video — check your connection',
            ),
            style: const TextStyle(color: Colors.white),
            textAlign: TextAlign.center,
          ),
        ),
      );
    } else if (c == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final value = c.value;
      body = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleControls,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: value.aspectRatio,
                child: VideoPlayer(c),
              ),
            ),
            if (value.isBuffering)
              const CircularProgressIndicator(color: Colors.white),
            AnimatedOpacity(
              opacity: _showControls ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: IgnorePointer(
                ignoring: !_showControls,
                child: Directionality(
                  // أزرار التقديم والتأخير وشريط الوقت يساراً→يميناً دائماً.
                  textDirection: TextDirection.ltr,
                  child: Container(
                    color: Colors.black38,
                    child: Column(
                      children: [
                        const Spacer(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              iconSize: 36,
                              color: Colors.white,
                              tooltip: context.tr('رجوع ١٠ ث', 'Back 10 s'),
                              icon: const Icon(Icons.replay_10),
                              onPressed: () => _skip(-10),
                            ),
                            const SizedBox(width: 24),
                            IconButton(
                              iconSize: 56,
                              color: Colors.white,
                              tooltip: value.isPlaying
                                  ? context.tr('إيقاف مؤقت', 'Pause')
                                  : context.tr('تشغيل', 'Play'),
                              icon: Icon(
                                value.isPlaying
                                    ? Icons.pause_circle_filled
                                    : Icons.play_circle_filled,
                              ),
                              onPressed: _togglePlay,
                            ),
                            const SizedBox(width: 24),
                            IconButton(
                              iconSize: 36,
                              color: Colors.white,
                              tooltip: context.tr('تقديم ١٠ ث', 'Forward 10 s'),
                              icon: const Icon(Icons.forward_10),
                              onPressed: () => _skip(10),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: Row(
                            children: [
                              Text(
                                _clock(value.position),
                                style: const TextStyle(color: Colors.white),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: VideoProgressIndicator(
                                  c,
                                  allowScrubbing: true,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                _clock(value.duration),
                                style: const TextStyle(color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: landscape
          ? null
          : AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              title: Text(widget.video.title),
            ),
      body: SafeArea(child: body),
      bottomNavigationBar: landscape || widget.video.channel.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  context.tr(
                    'المصدر: ${widget.video.channel}',
                    'Source: ${widget.video.channel}',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ),
    );
  }
}
