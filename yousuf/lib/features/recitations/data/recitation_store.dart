import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../quran/domain/quran_reciter.dart' show kTeacherReciters;

import '../../../core/net/resumable_download.dart';
import '../domain/recitation_catalog.dart';

/// سور التلاوات الكاملة المنزَّلة: `<appSupport>/recitations/<القارئ>/NNN.mp3`.
///
/// يُكتب الملف في `.part` ويُعاد تسميته بعد مطابقة حجمه للفهرس، فلا يُعدّ
/// ملف ناقص منزَّلاً، والانقطاع قرب آخر الملف يُستأنف بطلب `Range`.
class RecitationStore {
  /// مجلد بيانات التطبيق — يُستبدل في الاختبارات.
  static Future<Directory> Function() supportDirectory =
      getApplicationSupportDirectory;

  static Future<Directory> _dir(String reciterId) async {
    final support = await supportDirectory();
    final dir = Directory('${support.path}/recitations/$reciterId');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static Future<File> fileFor(SurahRecitation reciter, int surah) async => File(
    '${(await _dir(reciter.id)).path}/${SurahRecitation.fileName(surah)}',
  );

  /// السور المنزَّلة كاملة لهذا القارئ.
  static Future<Set<int>> downloaded(SurahRecitation reciter) async {
    final dir = await _dir(reciter.id);
    final result = <int>{};
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.mp3')) continue;
      final surah = int.tryParse(entity.uri.pathSegments.last.split('.').first);
      if (surah == null || surah < 1 || surah > 114) continue;
      if (entity.lengthSync() == reciter.bytesOf(surah)) result.add(surah);
    }
    return result;
  }

  static Future<void> download(
    SurahRecitation reciter,
    int surah, {
    void Function(double progress)? onProgress,
  }) async {
    final target = await fileFor(reciter, surah);
    final expected = reciter.bytesOf(surah);
    if (target.existsSync() && target.lengthSync() == expected) return;
    final part = File('${target.path}.part');
    try {
      await downloadResumable(
        url: reciter.urlFor(surah),
        part: part,
        expectedBytes: expected,
        onProgress: onProgress,
      );
      if (part.lengthSync() != expected) {
        throw const HttpException('حجم الملف لا يطابق الفهرس');
      }
      await part.rename(target.path);
    } catch (error) {
      debugPrint('[YousufRecitation] تعذر تنزيل ${reciter.id}/$surah: $error');
      if (part.existsSync()) part.deleteSync();
      rethrow;
    }
  }

  // ---- مجموعات التسجيلات (تلاوات نادرة، روايات متواترة) ----

  static Future<File> itemFile(
    AudioCollection collection,
    CollectionItem item,
  ) async => File('${(await _dir(collection.id)).path}/${item.file}');

  /// ملفات المجموعة المنزَّلة كاملة (بأسمائها).
  static Future<Set<String>> downloadedItems(AudioCollection collection) async {
    final dir = await _dir(collection.id);
    final sizes = {for (final i in collection.items) i.file: i.bytes};
    final result = <String>{};
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (sizes[name] == entity.lengthSync()) result.add(name);
    }
    return result;
  }

  static Future<void> downloadItem(
    AudioCollection collection,
    CollectionItem item, {
    void Function(double progress)? onProgress,
  }) async {
    final target = await itemFile(collection, item);
    if (target.existsSync() && target.lengthSync() == item.bytes) return;
    final part = File('${target.path}.part');
    try {
      await downloadResumable(
        url: collection.urlFor(item),
        part: part,
        expectedBytes: item.bytes,
        onProgress: onProgress,
      );
      if (part.lengthSync() != item.bytes) {
        throw const HttpException('حجم الملف لا يطابق الفهرس');
      }
      await part.rename(target.path);
    } catch (error) {
      debugPrint(
        '[YousufRecitation] تعذر تنزيل ${collection.id}/${item.file}: $error',
      );
      if (part.existsSync()) part.deleteSync();
      rethrow;
    }
  }

  static Future<void> deleteItem(
    AudioCollection collection,
    CollectionItem item,
  ) async {
    final file = await itemFile(collection, item);
    if (file.existsSync()) file.deleteSync();
  }

  static Future<void> delete(SurahRecitation reciter, int surah) async {
    final file = await fileFor(reciter, surah);
    if (file.existsSync()) file.deleteSync();
  }

  /// مساحة ما نُزِّل لهذا القارئ.
  static Future<int> usedBytes(SurahRecitation reciter) async {
    var total = 0;
    for (final surah in await downloaded(reciter)) {
      total += reciter.bytesOf(surah);
    }
    return total;
  }
}

/// السور المنزَّلة لقارئ.
final downloadedSurahsProvider = FutureProvider.family<Set<int>, String>((
  ref,
  reciterId,
) async {
  final catalog = await ref.watch(recitationCatalogProvider.future);
  final reciter = catalog.firstWhere((r) => r.id == reciterId);
  return RecitationStore.downloaded(reciter);
});

/// تنزيلات جارية: «القارئ/السورة» ← التقدّم (٠–١).
class RecitationDownloads extends Notifier<Map<String, double>> {
  @override
  Map<String, double> build() => const {};

  static String keyOf(String reciterId, int surah) => '$reciterId/$surah';

  Future<void> download(SurahRecitation reciter, int surah) async {
    final key = keyOf(reciter.id, surah);
    if (state.containsKey(key)) return;
    state = {...state, key: 0};
    try {
      await RecitationStore.download(
        reciter,
        surah,
        onProgress: (progress) => state = {...state, key: progress},
      );
    } finally {
      state = {...state}..remove(key);
      ref.invalidate(downloadedSurahsProvider(reciter.id));
    }
  }

  Future<void> delete(SurahRecitation reciter, int surah) async {
    await RecitationStore.delete(reciter, surah);
    ref.invalidate(downloadedSurahsProvider(reciter.id));
  }

  Future<void> downloadItem(
    AudioCollection collection,
    CollectionItem item,
  ) async {
    final key = '${collection.id}/${item.file}';
    if (state.containsKey(key)) return;
    state = {...state, key: 0};
    try {
      await RecitationStore.downloadItem(
        collection,
        item,
        onProgress: (progress) => state = {...state, key: progress},
      );
    } finally {
      state = {...state}..remove(key);
      ref.invalidate(downloadedItemsProvider(collection.id));
    }
  }

  Future<void> deleteItem(
    AudioCollection collection,
    CollectionItem item,
  ) async {
    await RecitationStore.deleteItem(collection, item);
    ref.invalidate(downloadedItemsProvider(collection.id));
  }
}

/// ملفات مجموعة منزَّلة.
final downloadedItemsProvider = FutureProvider.family<Set<String>, String>((
  ref,
  collectionId,
) async {
  await ref.watch(recitationCatalogProvider.future);
  final collection = RecitationLibrary.instance.collections.firstWhere(
    (c) => c.id == collectionId,
  );
  return RecitationStore.downloadedItems(collection);
});

final recitationDownloadsProvider =
    NotifierProvider<RecitationDownloads, Map<String, double>>(
      RecitationDownloads.new,
    );

const String _legacyCleanedKey = 'audio.legacy_mushaf_removed';

/// يحذف ملفات التلاوة بالآية لقرّاء المصحف القدامى (`<appSupport>/audio/`)
/// مرة واحدة بعد الترقية — المصحف صار يتلو بملفات السور. يُبقي مجلدات المصحف
/// المعلّم التي يستعملها قسم الأطفال.
Future<void> removeLegacyMushafAudio(SharedPreferences prefs) async {
  if (prefs.getBool(_legacyCleanedKey) ?? false) return;
  try {
    final support = await getApplicationSupportDirectory();
    final audio = Directory('${support.path}/audio');
    if (audio.existsSync()) {
      final keep = {for (final r in kTeacherReciters) '${r.id}_${r.bitrate}'};
      for (final entity in audio.listSync()) {
        final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
        if (entity is Directory && !keep.contains(name)) {
          entity.deleteSync(recursive: true);
        }
      }
    }
    await prefs.setBool(_legacyCleanedKey, true);
  } catch (error) {
    debugPrint('[YousufRecitation] تعذر حذف الملفات القديمة: $error');
  }
}
