import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// صوت التلاوة: تنزيل آيات المنشاوي (مرتل) وتخزينها محلياً.
///
/// المصدر: Islamic Network CDN (المصدر المعتمد في SPEC §4 عبر alquran.cloud).
/// الرابط: https://cdn.islamic.network/quran/audio/128/ar.minshawi/{globalAyahId}.mp3
class QuranAudioRepository {
  QuranAudioRepository({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  static const String reciterId = 'ar.minshawi';
  static const String reciterNameAr = 'محمد صديق المنشاوي (مرتل)';
  static const int bitrateKbps = 128;

  static const String _cdnBase =
      'https://cdn.islamic.network/quran/audio/$bitrateKbps/$reciterId';

  Directory? _cacheDir;

  Future<Directory> _ensureDir() async {
    final cached = _cacheDir;
    if (cached != null) return cached;
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}/audio/$reciterId');
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return _cacheDir = dir;
  }

  /// رابط الآية على الشبكة (اختبارات/تشخيص).
  Uri urlFor(int globalAyahId) =>
      Uri.parse('$_cdnBase/$globalAyahId.mp3');

  Future<File> fileFor(int globalAyahId) async {
    final dir = await _ensureDir();
    return File('${dir.path}/$globalAyahId.mp3');
  }

  Future<bool> isDownloaded(int globalAyahId) async =>
      (await fileFor(globalAyahId)).existsSync();

  /// عدد الآيات المحمّلة من قائمة.
  Future<int> cachedCount(List<int> globalAyahIds) async {
    var count = 0;
    for (final id in globalAyahIds) {
      if (await isDownloaded(id)) count++;
    }
    return count;
  }

  /// ينزّل آية واحدة (يتخطى الموجودة مسبقاً) ويعيد ملفها.
  Future<File> downloadAyah(
    int globalAyahId, {
    void Function(double progress)? onProgress,
  }) async {
    final file = await fileFor(globalAyahId);
    if (file.existsSync() && file.lengthSync() > 1024) return file;

    final response = await _client.send(http.Request('GET', urlFor(globalAyahId)));
    if (response.statusCode != 200) {
      throw HttpException(
        'فشل تنزيل الآية $globalAyahId (${response.statusCode})',
        uri: urlFor(globalAyahId),
      );
    }

    final total = response.contentLength ?? 0;
    final temp = File('${file.path}.part');
    final sink = temp.openWrite();
    var received = 0;
    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    await temp.rename(file.path);
    return file;
  }

  /// ينزّل سورة كاملة بالترتيب مع تقدّم إجمالي.
  Future<int> downloadSurah(
    List<int> globalAyahIds, {
    void Function(int completed, int total)? onProgress,
  }) async {
    var done = 0;
    for (final id in globalAyahIds) {
      await downloadAyah(id);
      done++;
      onProgress?.call(done, globalAyahIds.length);
    }
    return done;
  }

  void dispose() => _client.close();
}
