import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../net/resumable_download.dart';

/// ملف PDF يُنزَّل عند الطلب (كتب الأطفال، مجلدات الفقه): مفتاحه ومكانه وحجمه
/// وبصمته للتحقق.
class PdfAsset {
  const PdfAsset({
    required this.key,
    required this.url,
    required this.bytes,
    this.sha256,
  });

  /// معرّف فريد يصلح اسماً للملف («kids_b0034»، «fiqh_w030_01»).
  final String key;
  final String url;
  final int bytes;
  final String? sha256;
}

/// ملفات PDF المنزَّلة: `<appSupport>/pdf/<key>.pdf`. طلب GET عادي لا يُرسل أي
/// بيان عن المستخدم.
class PdfStore {
  PdfStore._();

  /// للاختبارات.
  static Future<Directory> Function() supportDirectory =
      getApplicationSupportDirectory;

  static Future<Directory> _dir() async {
    final dir = Directory('${(await supportDirectory()).path}/pdf');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static Future<File> fileFor(String key) async =>
      File('${(await _dir()).path}/$key.pdf');

  /// مفاتيح كل الملفات المنزَّلة كاملة.
  static Future<Set<String>> downloaded() async {
    final dir = await _dir();
    return {
      for (final f in dir.listSync().whereType<File>())
        if (f.path.endsWith('.pdf'))
          f.uri.pathSegments.last.replaceAll('.pdf', ''),
    };
  }

  static Future<void> download(
    PdfAsset asset, {
    void Function(double progress)? onProgress,
  }) async {
    final target = await fileFor(asset.key);
    final part = File('${target.path}.part');
    try {
      await downloadResumable(
        url: Uri.parse(asset.url),
        part: part,
        expectedBytes: asset.bytes,
        onProgress: onProgress,
      );
      if (part.lengthSync() != asset.bytes) {
        throw StateError('حجم الملف لا يطابق الفهرس');
      }
      if (asset.sha256 != null) {
        final digest = (await sha256.bind(part.openRead()).first).toString();
        if (digest != asset.sha256) throw StateError('بصمة الملف غير مطابقة');
      }
      await part.rename(target.path);
    } finally {
      if (part.existsSync()) part.deleteSync();
    }
  }

  static Future<void> delete(String key) async {
    final file = await fileFor(key);
    if (file.existsSync()) file.deleteSync();
  }
}

final downloadedPdfsProvider = FutureProvider<Set<String>>(
  (ref) => PdfStore.downloaded(),
);

/// تقدّم التنزيلات الجارية: key ← ٠..١.
class PdfDownloads extends Notifier<Map<String, double>> {
  @override
  Map<String, double> build() => const {};

  Future<void> download(PdfAsset asset) async {
    if (state.containsKey(asset.key)) return;
    state = {...state, asset.key: 0};
    try {
      await PdfStore.download(
        asset,
        onProgress: (p) => state = {...state, asset.key: p},
      );
    } finally {
      state = {...state}..remove(asset.key);
      ref.invalidate(downloadedPdfsProvider);
    }
  }

  Future<void> delete(String key) async {
    await PdfStore.delete(key);
    ref.invalidate(downloadedPdfsProvider);
  }
}

final pdfDownloadsProvider =
    NotifierProvider<PdfDownloads, Map<String, double>>(PdfDownloads.new);
