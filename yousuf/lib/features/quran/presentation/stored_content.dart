import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';
import 'package:yousuf/core/pdf/pdf_store.dart';
import 'package:yousuf/core/prefs/shared_preferences_provider.dart';

import '../../hadith/domain/hadith_library.dart';
import '../../hadith/presentation/hadith_providers.dart';
import '../../history/data/library_store.dart';
import '../../history/domain/fiqh_catalog.dart';
import '../../history/domain/library_catalog.dart';
import '../../kids/domain/kids_books.dart';
import '../../new_muslims/data/video_store.dart';
import '../../new_muslims/domain/new_muslims_catalog.dart';
import '../../prayer/data/adhan_downloads.dart';
import '../../prayer/data/prayer_settings_repository.dart';
import '../../prayer/domain/adhan_sounds.dart';
import '../../recitations/data/recitation_store.dart';
import '../../recitations/domain/recitation_catalog.dart';
import '../data/printed_mushaf_store.dart';
import '../data/riwaya_store.dart';
import '../domain/quran_extras.dart';
import '../domain/quran_reciter.dart';
import 'ayah_study_screen.dart'
    show downloadedExtrasProvider, quranExtrasDownloadsProvider;

/// عنصر منزَّل على الجهاز يمكن حذفه.
class StoredItem {
  const StoredItem({
    required this.kind,
    required this.titleAr,
    required this.titleEn,
    required this.bytes,
    required this.delete,
    this.noteAr,
    this.noteEn,
  });

  final StoredKind kind;
  final String titleAr;
  final String titleEn;

  /// الحجم التقريبي من الفهرس.
  final int bytes;

  /// null = لا يُحذف من هنا (كصوت أذان مستخدم الآن).
  final Future<void> Function(WidgetRef ref)? delete;

  /// سبب عدم الحذف.
  final String? noteAr;
  final String? noteEn;
}

enum StoredKind {
  mushaf('المصاحف', 'Mushafs', Icons.menu_book_outlined),
  audio('المصاحف المقروءة', 'Recited mushafs', Icons.headphones_outlined),
  collections(
    'تلاوات نادرة وروايات',
    'Rare recitations & riwayat',
    Icons.library_music_outlined,
  ),
  adhan('أصوات الأذان', 'Adhan sounds', Icons.campaign_outlined),
  extras('التفاسير والترجمات', 'Tafsir & translations', Icons.translate),
  hadith('كتب الحديث', 'Hadith books', Icons.auto_stories_outlined),
  books('الكتب', 'Books', Icons.library_books_outlined),
  pdf('كتب PDF', 'PDF books', Icons.picture_as_pdf_outlined),
  videos('المرئيات', 'Videos', Icons.ondemand_video_outlined);

  const StoredKind(this.ar, this.en, this.icon);
  final String ar;
  final String en;
  final IconData icon;
}

/// كل ما نُزِّل من مصاحف وكتب ومرئيات (غير التلاوات الصوتية).
final storedContentProvider = FutureProvider.autoDispose<List<StoredItem>>((
  ref,
) async {
  final items = <StoredItem>[];

  // المصاحف المصوّرة (صفحات محفوظة، ولو جزئياً).
  final printedStore = ref.watch(printedMushafStoreProvider);
  for (final m in await ref.watch(printedMushafsProvider.future)) {
    final saved = (await printedStore.savedPages(m)).length;
    if (saved == 0) continue;
    final partial = saved < m.pages;
    items.add(
      StoredItem(
        kind: StoredKind.mushaf,
        titleAr: partial ? '${m.name} ($saved من ${m.pages} صفحة)' : m.name,
        titleEn: partial
            ? '${m.nameEn} ($saved of ${m.pages} pages)'
            : m.nameEn,
        bytes: (m.bytes * saved / m.pages).round(),
        delete: (ref) async {
          await ref.read(printedDownloadsProvider.notifier).delete(m);
        },
      ),
    );
  }

  // مصاحف الروايات.
  for (final r in Riwaya.all) {
    if (!await RiwayaStore.isInstalled(r)) continue;
    items.add(
      StoredItem(
        kind: StoredKind.mushaf,
        titleAr: '${r.title} (${r.name})',
        titleEn: r.titleEn,
        bytes: r.bytes,
        delete: (ref) async {
          await RiwayaStore.delete(r);
          ref.invalidate(riwayaMushafProvider(r));
        },
      ),
    );
  }

  // المصاحف المقروءة: سور كاملة لكل قارئ (لا القارئ المختار وحده).
  final catalog = await ref.watch(recitationCatalogProvider.future);
  for (final r in catalog) {
    final surahs = await ref.watch(downloadedSurahsProvider(r.id).future);
    if (surahs.isEmpty) continue;
    items.add(
      StoredItem(
        kind: StoredKind.audio,
        titleAr: '${r.nameAr} — ${surahs.length} سورة',
        titleEn: '${r.nameEn} — ${surahs.length} surahs',
        bytes: surahs.fold(0, (a, s) => a + r.bytesOf(s)),
        delete: (ref) async {
          final notifier = ref.read(recitationDownloadsProvider.notifier);
          for (final s in surahs) {
            await notifier.delete(r, s);
          }
        },
      ),
    );
  }
  // آيات منفردة محفوظة من الاستماع في المصحف (audio/<القارئ>_<الجودة>).
  final support = await getApplicationSupportDirectory();
  final ayahDir = Directory('${support.path}/audio');
  if (ayahDir.existsSync()) {
    for (final dir in ayahDir.listSync().whereType<Directory>()) {
      var bytes = 0, count = 0;
      for (final f in dir.listSync().whereType<File>()) {
        if (!f.path.endsWith('.mp3')) continue;
        bytes += f.lengthSync();
        count++;
      }
      if (count == 0) continue;
      final id = dir.uri.pathSegments.where((p) => p.isNotEmpty).last;
      QuranReciter? reciter;
      for (final r in kQuranReciters) {
        if ('${r.id}_${r.bitrate}' == id) reciter = r;
      }
      items.add(
        StoredItem(
          kind: StoredKind.audio,
          titleAr: '${reciter?.name(arabic: true) ?? id} — $count آية',
          titleEn: '${reciter?.name(arabic: false) ?? id} — $count ayahs',
          bytes: bytes,
          // تُحذف الملفات لا المجلد: مستودع الصوت يحتفظ بمساره.
          delete: (ref) async {
            for (final f in dir.listSync().whereType<File>()) {
              f.deleteSync();
            }
          },
        ),
      );
    }
  }

  // تلاوات نادرة وروايات متواترة (مجموعات التسجيلات).
  for (final c in RecitationLibrary.instance.collections) {
    final files = await RecitationStore.downloadedItems(c);
    if (files.isEmpty) continue;
    final chosen = [
      for (final i in c.items)
        if (files.contains(i.file)) i,
    ];
    items.add(
      StoredItem(
        kind: StoredKind.collections,
        titleAr: '${c.nameAr} — ${chosen.length} تسجيل',
        titleEn: '${c.nameEn} — ${chosen.length} recordings',
        bytes: chosen.fold(0, (a, i) => a + i.bytes),
        delete: (ref) async {
          for (final i in chosen) {
            await RecitationStore.deleteItem(c, i);
          }
        },
      ),
    );
  }

  // أصوات الأذان المحمّلة؛ المستخدم منها في صلاة لا يُحذف.
  final prefs = ref.watch(sharedPreferencesProvider);
  final inUse = {
    for (final p in scheduledPrayerIds)
      prefs.getString('prayer.sound.$p.sound') ??
          PrayerSound.defaults[p]!.sound,
  };
  for (final sound in kAdhanSounds) {
    if (!sound.downloadable) continue;
    final file = await AdhanDownloads.fileFor(sound.id);
    if (!file.existsSync()) continue;
    final used = inUse.contains(sound.id);
    items.add(
      StoredItem(
        kind: StoredKind.adhan,
        titleAr: sound.labelAr,
        titleEn: sound.labelEn,
        bytes: file.lengthSync(),
        delete: used
            ? null
            : (ref) =>
                  ref.read(adhanDownloadsProvider.notifier).delete(sound.id),
        noteAr: used
            ? 'مستخدم للتنبيه الآن — غيّره من إعدادات الصلاة أولاً'
            : null,
        noteEn: used
            ? 'In use for alerts — change it in prayer settings first'
            : null,
      ),
    );
  }

  final extras = await ref.watch(downloadedExtrasProvider.future);
  for (final e in quranExtrasCatalog) {
    if (!extras.contains(e.slug)) continue;
    items.add(
      StoredItem(
        kind: StoredKind.extras,
        titleAr: e.nameAr,
        titleEn: e.nameEn,
        bytes: e.bytes,
        delete: (ref) =>
            ref.read(quranExtrasDownloadsProvider.notifier).delete(e.slug),
      ),
    );
  }

  final hadith = await ref.watch(downloadedHadithBooksProvider.future);
  for (final b in hadithCatalog) {
    if (!hadith.contains(b.slug)) continue;
    items.add(
      StoredItem(
        kind: StoredKind.hadith,
        titleAr: b.nameAr,
        titleEn: b.nameEn,
        bytes: b.bytes,
        delete: (ref) =>
            ref.read(hadithDownloadsProvider.notifier).delete(b.slug),
      ),
    );
  }

  final library = await ref.watch(downloadedLibraryProvider.future);
  for (final b in libraryCatalog) {
    if (!library.contains(b.slug)) continue;
    items.add(
      StoredItem(
        kind: StoredKind.books,
        titleAr: b.title,
        titleEn: b.title,
        bytes: b.bytes,
        delete: (ref) =>
            ref.read(libraryDownloadsProvider.notifier).delete(b.slug),
      ),
    );
  }

  final pdfs = await ref.watch(downloadedPdfsProvider.future);
  if (pdfs.isNotEmpty) {
    final titles = <String, (String, int)>{};
    for (final w in await ref.watch(fiqhWorksProvider.future)) {
      for (final v in w.volumes) {
        titles[v.pdf.key] = (
          w.volumes.length > 1 ? '${w.title} — ج ${v.volume}' : w.title,
          v.bytes,
        );
      }
    }
    for (final b in await ref.watch(kidsBooksProvider.future)) {
      titles[b.pdf.key] = (b.title, b.bytes);
    }
    for (final key in pdfs) {
      final (title, bytes) = titles[key] ?? (key, 0);
      items.add(
        StoredItem(
          kind: StoredKind.pdf,
          titleAr: title,
          titleEn: title,
          bytes: bytes,
          delete: (ref) => ref.read(pdfDownloadsProvider.notifier).delete(key),
        ),
      );
    }
  }

  final videos = await ref.watch(downloadedVideosProvider.future);
  for (final v in newMuslimVideos) {
    if (!videos.contains(v.slug)) continue;
    items.add(
      StoredItem(
        kind: StoredKind.videos,
        titleAr: v.title,
        titleEn: v.title,
        bytes: v.bytes,
        delete: (ref) => ref.read(videoDownloadsProvider.notifier).delete(v),
      ),
    );
  }
  return items;
});

String _size(BuildContext context, int bytes) {
  final mb = bytes / (1 << 20);
  return mb >= 1
      ? context.tr(
          '${context.digits(mb.toStringAsFixed(mb >= 10 ? 0 : 1))} م.ب',
          '${mb.toStringAsFixed(mb >= 10 ? 0 : 1)} MB',
        )
      : context.tr(
          '${context.digits((bytes / 1024).round())} ك.ب',
          '${(bytes / 1024).round()} KB',
        );
}

/// قسم «مصاحف وكتب على جهازك» في شاشة التحميلات: كل عنصر بحذفه.
class StoredContentSection extends ConsumerWidget {
  const StoredContentSection({super.key});

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    StoredItem item,
  ) async {
    final title = context.tr(item.titleAr, item.titleEn);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.tr('حذف من الجهاز؟', 'Delete from device?')),
        content: Text(
          context.tr(
            '«$title» — يمكن تنزيله مرة أخرى لاحقاً.',
            '“$title” — you can download it again later.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(context.tr('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.tr('حذف', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final done = context.tr('حُذف «$title»', 'Deleted “$title”');
    await item.delete?.call(ref);
    ref.invalidate(storedContentProvider);
    messenger.showSnackBar(SnackBar(content: Text(done)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final stored = ref.watch(storedContentProvider);
    return Material(
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.folder_copy_outlined,
                  size: 18,
                  color: scheme.secondary,
                ),
                const SizedBox(width: 8),
                Text(
                  context.tr(
                    'مصاحف وكتب على جهازك',
                    'Mushafs & books on your device',
                  ),
                  style: theme.textTheme.titleSmall,
                ),
              ],
            ),
            stored.when(
              loading: () => Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(context.tr('جارٍ الفحص…', 'Checking…')),
              ),
              error: (error, _) => Text('$error'),
              data: (items) {
                if (items.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      context.tr(
                        'لم يُنزَّل شيء بعد.',
                        'Nothing downloaded yet.',
                      ),
                    ),
                  );
                }
                final total = items.fold<int>(0, (a, i) => a + i.bytes);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        context.tr(
                          '${context.digits(items.length)} عنصراً · نحو ${_size(context, total)}',
                          '${items.length} items · about ${_size(context, total)}',
                        ),
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                    for (final kind in StoredKind.values)
                      if (items.any((i) => i.kind == kind)) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 10, bottom: 2),
                          child: Row(
                            children: [
                              Icon(kind.icon, size: 16, color: scheme.primary),
                              const SizedBox(width: 6),
                              Text(
                                context.tr(kind.ar, kind.en),
                                style: theme.textTheme.labelLarge,
                              ),
                            ],
                          ),
                        ),
                        for (final item in items.where((i) => i.kind == kind))
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              context.digits(
                                context.tr(item.titleAr, item.titleEn),
                              ),
                            ),
                            subtitle: Text(
                              [
                                if (item.bytes > 0) _size(context, item.bytes),
                                if (item.noteAr != null)
                                  context.tr(item.noteAr!, item.noteEn!),
                              ].join(' · '),
                            ),
                            trailing: item.delete == null
                                ? null
                                : IconButton(
                                    tooltip: context.tr('حذف', 'Delete'),
                                    icon: Icon(
                                      Icons.delete_outline,
                                      color: scheme.error,
                                    ),
                                    onPressed: () =>
                                        _confirmDelete(context, ref, item),
                                  ),
                          ),
                      ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
