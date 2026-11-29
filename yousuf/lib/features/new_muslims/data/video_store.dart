import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/net/resumable_download.dart';
import '../domain/new_muslims_catalog.dart';

/// المرئيات المنزَّلة: `<appSupport>/videos/<slug>.mp4`. التنزيل اختياري؛
/// بدونه تُشاهد بالبث. طلب GET عادي لا يُرسل أي بيان عن المستخدم.
class VideoStore {
  VideoStore._();

  /// للاختبارات.
  static Future<Directory> Function() supportDirectory =
      getApplicationSupportDirectory;

  static Future<File> fileFor(NewMuslimVideo video) async {
    final dir = Directory('${(await supportDirectory()).path}/videos');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return File('${dir.path}/${video.fileName}');
  }

  /// منزَّل كاملاً (الحجم يطابق الفهرس)؟
  static Future<File?> localFile(NewMuslimVideo video) async {
    final file = await fileFor(video);
    return file.existsSync() && file.lengthSync() == video.bytes ? file : null;
  }

  static Future<Set<String>> downloaded() async => {
    for (final video in newMuslimVideos)
      if (await localFile(video) != null) video.slug,
  };

  static Future<void> download(
    NewMuslimVideo video, {
    void Function(double progress)? onProgress,
  }) async {
    final target = await fileFor(video);
    final part = File('${target.path}.part');
    try {
      await downloadResumable(
        url: Uri.parse(video.url),
        part: part,
        expectedBytes: video.bytes,
        onProgress: onProgress,
      );
      if (part.lengthSync() != video.bytes) {
        throw StateError('حجم الملف لا يطابق الفهرس');
      }
      await part.rename(target.path);
    } finally {
      if (part.existsSync()) part.deleteSync();
    }
  }

  static Future<void> delete(NewMuslimVideo video) async {
    final file = await fileFor(video);
    if (file.existsSync()) file.deleteSync();
  }
}

final downloadedVideosProvider = FutureProvider<Set<String>>(
  (ref) => VideoStore.downloaded(),
);

/// تقدّم التنزيلات الجارية: slug ← ٠..١.
class VideoDownloads extends Notifier<Map<String, double>> {
  @override
  Map<String, double> build() => const {};

  Future<void> download(NewMuslimVideo video) async {
    if (state.containsKey(video.slug)) return;
    state = {...state, video.slug: 0};
    try {
      await VideoStore.download(
        video,
        onProgress: (p) => state = {...state, video.slug: p},
      );
    } finally {
      state = {...state}..remove(video.slug);
      ref.invalidate(downloadedVideosProvider);
    }
  }

  Future<void> delete(NewMuslimVideo video) async {
    await VideoStore.delete(video);
    ref.invalidate(downloadedVideosProvider);
  }
}

final videoDownloadsProvider =
    NotifierProvider<VideoDownloads, Map<String, double>>(VideoDownloads.new);
