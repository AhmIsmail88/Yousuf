import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../../quran/domain/quran_models.dart';
import '../../quran/presentation/quran_player.dart';
import '../../quran/presentation/quran_providers.dart';
import '../data/recitation_store.dart';
import '../domain/recitation_catalog.dart';

String _size(BuildContext context, int bytes) {
  if (bytes >= 1 << 30) {
    final gb = (bytes / (1 << 30)).toStringAsFixed(1);
    return context.tr('${context.digits(gb)} ج.ب', '$gb GB');
  }
  if (bytes >= 1 << 20) {
    final mb = (bytes / (1 << 20)).toStringAsFixed(bytes >= 100 << 20 ? 0 : 1);
    return context.tr('${context.digits(mb)} م.ب', '$mb MB');
  }
  final kb = (bytes / 1024).round();
  return context.tr('${context.digits(kb)} ك.ب', '$kb KB');
}

String _duration(BuildContext context, int seconds) {
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  final text = h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
  return context.digits(text);
}

/// التلاوات الكاملة: تبويب لكل نوع أداء (مرتل، مجود، معلم) وقائمة القرّاء.
class RecitationsScreen extends ConsumerWidget {
  const RecitationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(recitationCatalogProvider);
    return catalog.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(body: Center(child: Text('$error'))),
      data: (reciters) {
        // كل القرّاء للاستماع — حرية الاختيار؛ المؤقَّتون بحفص يُتلون أيضاً
        // في المصحف مع تظليل الآية. ثم الروايات الأخرى، ثم المجموعات.
        final collections = RecitationLibrary.instance.collections;
        final hafs = reciters.where((r) => r.isHafs).toList();
        final others = reciters.where((r) => !r.isHafs).toList();
        final otherRewayat = <String>[];
        for (final r in others) {
          final label = _rewayaTab(r.rewaya);
          if (!otherRewayat.contains(label)) otherRewayat.add(label);
        }
        final tabs = <(String, Widget)>[
          for (final style in recitationStyles)
            if (hafs.any((r) => r.style == style))
              (
                style,
                _ReciterList(
                  reciters: hafs.where((r) => r.style == style).toList(),
                ),
              ),
          for (final label in otherRewayat)
            (
              label,
              _ReciterList(
                reciters: others
                    .where((r) => _rewayaTab(r.rewaya) == label)
                    .toList(),
                note: context.tr(
                  'برواية $label — للاستماع (نص المصحف في التطبيق برواية حفص)',
                  'Listening only — the in-app mushaf text is Hafs',
                ),
              ),
            ),
          for (final group in [
            rareGroup,
            mutawatirGroup,
            diasporaGroup,
            iraqGroup,
          ])
            if (collections.any((c) => c.group == group))
              (
                group,
                _CollectionList(
                  collections: collections
                      .where((c) => c.group == group)
                      .toList(),
                ),
              ),
        ];
        return DefaultTabController(
          length: tabs.length,
          child: Scaffold(
            appBar: AppBar(
              title: Text(context.tr('التلاوات', 'Recitations')),
              bottom: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [for (final tab in tabs) Tab(text: tab.$1)],
              ),
            ),
            body: TabBarView(children: [for (final tab in tabs) tab.$2]),
            bottomNavigationBar: const RecitationNowPlaying(),
          ),
        );
      },
    );
  }
}

/// «ورش عن نافع» ← «ورش» (اسم التبويب).
String _rewayaTab(String rewaya) => rewaya.split(' ').first;

class _ReciterList extends StatelessWidget {
  const _ReciterList({required this.reciters, this.note});

  final List<SurahRecitation> reciters;
  final String? note;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Text(
          note ??
              context.tr(
                'استمع بالبث، أو نزّل السور لتسمعها دون إنترنت',
                'Stream, or download surahs to listen offline',
              ),
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ),
      for (final reciter in reciters) _ReciterTile(reciter: reciter),
    ],
  );
}

class _CollectionList extends ConsumerWidget {
  const _CollectionList({required this.collections});

  final List<AudioCollection> collections;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final playing = ref.watch(quranPlayerProvider).collection?.collection.id;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Text(
            context.tr(
              'تسجيلات متفرقة (ليست مصحفاً كاملاً) — استمع أو نزّل ما تحب',
              'Selected recordings (not complete mushafs)',
            ),
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
        for (final collection in collections)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: scheme.surfaceContainerLow,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: playing == collection.id
                      ? scheme.primary
                      : scheme.outlineVariant,
                ),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                leading: Icon(
                  playing == collection.id
                      ? Icons.graphic_eq
                      : Icons.library_music_outlined,
                  color: scheme.primary,
                  size: 28,
                ),
                title: Text(
                  collection.name(arabic: context.isArabic),
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontFamily: 'Amiri'),
                ),
                subtitle: Text(
                  context.tr(
                    '${context.digits(collection.items.length)} تسجيلاً · ${_duration(context, collection.totalSeconds)} · ${_size(context, collection.totalBytes)}',
                    '${collection.items.length} recordings · ${_size(context, collection.totalBytes)}',
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CollectionScreen(collection: collection),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// ملفات مجموعة: تشغيل من أي ملف (ويستمر لما بعده)، وتنزيل كل ملف.
class CollectionScreen extends ConsumerWidget {
  const CollectionScreen({super.key, required this.collection});

  final AudioCollection collection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final downloaded =
        ref.watch(downloadedItemsProvider(collection.id)).value ??
        const <String>{};
    final progress = ref.watch(recitationDownloadsProvider);
    final playback = ref.watch(quranPlayerProvider);
    final current = playback.collection?.collection.id == collection.id
        ? playback.collection?.index
        : null;
    final notifier = ref.read(recitationDownloadsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: Text(collection.name(arabic: context.isArabic))),
      body: ListView.builder(
        padding: const EdgeInsets.only(bottom: 16),
        itemCount: collection.items.length,
        itemBuilder: (context, index) {
          final item = collection.items[index];
          final p = progress['${collection.id}/${item.file}'];
          final isDownloaded = downloaded.contains(item.file);
          final isCurrent = current == index;
          final Widget trailing;
          if (p != null) {
            trailing = SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                value: p > 0 ? p : null,
                strokeWidth: 3,
              ),
            );
          } else if (isDownloaded) {
            trailing = Icon(Icons.download_done, color: scheme.primary);
          } else {
            trailing = IconButton(
              tooltip: context.tr('تنزيل', 'Download'),
              icon: const Icon(Icons.download_outlined),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final failed = context.tr(
                  'تعذّر التنزيل — تحقق من الاتصال',
                  'Download failed',
                );
                try {
                  await notifier.downloadItem(collection, item);
                } catch (_) {
                  messenger.showSnackBar(SnackBar(content: Text(failed)));
                }
              },
            );
          }
          return ListTile(
            selected: isCurrent,
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: isCurrent
                  ? scheme.primary
                  : scheme.surfaceContainerHigh,
              foregroundColor: isCurrent ? scheme.onPrimary : scheme.onSurface,
              child: isCurrent && playback.playing
                  ? const Icon(Icons.graphic_eq, size: 18)
                  : Text(
                      context.digits(index + 1),
                      style: const TextStyle(fontSize: 13),
                    ),
            ),
            title: Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${_duration(context, item.seconds)} · ${_size(context, item.bytes)}',
            ),
            trailing: trailing,
            onTap: () => ref
                .read(quranPlayerProvider.notifier)
                .playCollection(collection, index),
            onLongPress: isDownloaded
                ? () => notifier.deleteItem(collection, item)
                : null,
          );
        },
      ),
      bottomNavigationBar: const RecitationNowPlaying(),
    );
  }
}

class _ReciterTile extends ConsumerWidget {
  const _ReciterTile({required this.reciter});

  final SurahRecitation reciter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final downloaded =
        ref.watch(downloadedSurahsProvider(reciter.id)).value?.length ?? 0;
    final playing =
        ref.watch(quranPlayerProvider).recitation?.reciter.id == reciter.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: scheme.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: playing ? scheme.primary : scheme.outlineVariant,
          ),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          leading: Icon(
            playing ? Icons.graphic_eq : Icons.record_voice_over_outlined,
            color: scheme.primary,
            size: 28,
          ),
          title: Text(
            reciter.name(arabic: context.isArabic),
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontFamily: 'Amiri'),
          ),
          subtitle: Text(
            downloaded > 0
                ? context.tr(
                    '${reciter.rewaya} · منزَّل ${context.digits(downloaded)} من ١١٤',
                    '${reciter.rewaya} · $downloaded/114 downloaded',
                  )
                : '${reciter.rewaya} · ${_size(context, reciter.totalBytes)}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ReciterSurahsScreen(reciter: reciter),
            ),
          ),
        ),
      ),
    );
  }
}

/// سور القارئ: تشغيل من أي سورة (ويستمر لما بعدها)، وتنزيل كل سورة على حدة.
class ReciterSurahsScreen extends ConsumerWidget {
  const ReciterSurahsScreen({super.key, required this.reciter});

  final SurahRecitation reciter;

  Future<void> _download(BuildContext context, WidgetRef ref, int surah) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.tr(
      'تعذّر التنزيل — تحقق من الاتصال وأعد المحاولة',
      'Download failed — check your connection',
    );
    try {
      await ref
          .read(recitationDownloadsProvider.notifier)
          .download(reciter, surah);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Surah surah,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('حذف السورة؟', 'Delete surah?')),
        content: Text(
          context.tr(
            'تُحذف سورة ${surah.nameAr} بصوت ${reciter.nameAr} من الجهاز، '
                'ويمكن تنزيلها لاحقاً.',
            'This surah will be removed; you can download it again.',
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
      await ref
          .read(recitationDownloadsProvider.notifier)
          .delete(reciter, surah.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final surahs =
        ref.watch(quranRepositoryProvider).value?.surahs() ?? const <Surah>[];
    final downloaded =
        ref.watch(downloadedSurahsProvider(reciter.id)).value ?? const <int>{};
    final progress = ref.watch(recitationDownloadsProvider);
    final playback = ref.watch(quranPlayerProvider);
    final current = playback.recitation?.reciter.id == reciter.id
        ? playback.recitation?.surah
        : null;

    return Scaffold(
      appBar: AppBar(title: Text(reciter.name(arabic: context.isArabic))),
      body: ListView.builder(
        padding: const EdgeInsets.only(bottom: 16),
        itemCount: surahs.length,
        itemBuilder: (context, index) {
          final surah = surahs[index];
          final key = RecitationDownloads.keyOf(reciter.id, surah.id);
          final p = progress[key];
          final isDownloaded = downloaded.contains(surah.id);
          final isCurrent = current == surah.id;
          final Widget trailing;
          if (p != null) {
            trailing = SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                value: p > 0 ? p : null,
                strokeWidth: 3,
              ),
            );
          } else if (isDownloaded) {
            trailing = Icon(Icons.download_done, color: scheme.primary);
          } else {
            trailing = IconButton(
              tooltip: context.tr('تنزيل', 'Download'),
              icon: const Icon(Icons.download_outlined),
              onPressed: () => _download(context, ref, surah.id),
            );
          }
          return ListTile(
            selected: isCurrent,
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: isCurrent
                  ? scheme.primary
                  : scheme.surfaceContainerHigh,
              foregroundColor: isCurrent ? scheme.onPrimary : scheme.onSurface,
              child: isCurrent && playback.playing
                  ? const Icon(Icons.graphic_eq, size: 18)
                  : Text(
                      context.digits(surah.id),
                      style: const TextStyle(fontSize: 13),
                    ),
            ),
            title: Text(
              context.isArabic ? surah.nameAr : surah.nameEn,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontFamily: 'Amiri'),
            ),
            subtitle: Text(
              '${_duration(context, reciter.secondsOf(surah.id))} · '
              '${_size(context, reciter.bytesOf(surah.id))}',
            ),
            trailing: trailing,
            onTap: () => ref
                .read(quranPlayerProvider.notifier)
                .playRecitation(reciter, surah.id),
            onLongPress: isDownloaded
                ? () => _confirmDelete(context, ref, surah)
                : null,
          );
        },
      ),
      bottomNavigationBar: const RecitationNowPlaying(),
    );
  }
}

/// شريط التلاوة الكاملة الجارية: السورة والقارئ، والتقدّم، وأزرار التحكم.
class RecitationNowPlaying extends ConsumerWidget {
  const RecitationNowPlaying({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(quranPlayerProvider);
    final track = playback.recitation;
    final item = playback.collection;
    if (track == null && item == null) return const SizedBox.shrink();
    final notifier = ref.read(quranPlayerProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final total = Duration(
      seconds: track != null
          ? track.reciter.secondsOf(track.surah)
          : item!.item.seconds,
    );
    final title = track != null
        ? 'سورة ${playback.surahName}'
        : item!.item.title;
    final subtitle = track != null
        ? '${track.reciter.nameAr} · ${track.reciter.style}'
        : item!.collection.nameAr;

    return Material(
      color: scheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StreamBuilder<Duration>(
                stream: notifier.positionStream,
                builder: (context, snapshot) {
                  final position = snapshot.data ?? Duration.zero;
                  final max = total.inMilliseconds.toDouble();
                  final value = position.inMilliseconds
                      .clamp(0, total.inMilliseconds)
                      .toDouble();
                  return Row(
                    children: [
                      Text(
                        _duration(context, position.inSeconds),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      Expanded(
                        child: Slider(
                          value: max > 0 ? value : 0,
                          max: max > 0 ? max : 1,
                          onChanged: max > 0
                              ? (v) => notifier.seek(
                                  Duration(milliseconds: v.round()),
                                )
                              : null,
                        ),
                      ),
                      Text(
                        _duration(context, total.inSeconds),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  );
                },
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontFamily: 'Amiri'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          playback.error ?? subtitle,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: playback.error != null
                                    ? scheme.error
                                    : null,
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('السابقة', 'Previous'),
                    icon: const Icon(Icons.skip_next),
                    onPressed: notifier.previous,
                  ),
                  playback.loading
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          ),
                        )
                      : IconButton.filled(
                          tooltip: playback.playing
                              ? context.tr('إيقاف مؤقت', 'Pause')
                              : context.tr('تشغيل', 'Play'),
                          icon: Icon(
                            playback.playing ? Icons.pause : Icons.play_arrow,
                          ),
                          onPressed: playback.error != null
                              ? () => track != null
                                    ? notifier.playRecitation(
                                        track.reciter,
                                        track.surah,
                                      )
                                    : notifier.playCollection(
                                        item!.collection,
                                        item.index,
                                      )
                              : notifier.togglePause,
                        ),
                  IconButton(
                    tooltip: context.tr('التالية', 'Next'),
                    icon: const Icon(Icons.skip_previous),
                    onPressed: notifier.next,
                  ),
                  IconButton(
                    tooltip: context.tr('إيقاف', 'Stop'),
                    icon: const Icon(Icons.close),
                    onPressed: notifier.stop,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
