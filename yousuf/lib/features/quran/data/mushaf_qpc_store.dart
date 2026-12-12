import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/net/resumable_download.dart';
import '../domain/mushaf_qpc.dart';

/// حزمة «رسم مصحف المدينة»: نص مجمع الملك فهد (Uthmanic Hafs v22) مرتّباً على
/// سطور المصحف، وخطه. تُبنى بـ tools/content_builder/qpc_mushaf.py وتُرفع إلى
/// Hugging Face، وينزّلها التطبيق مرة واحدة — طلب GET عادي بلا أي بيان عن المستخدم.
class QpcMushafStore {
  QpcMushafStore._();

  static const String baseUrl =
      'https://huggingface.co/datasets/Ahm20/yousuf-mushaf/resolve/main/';

  /// اسم عائلة الخط بعد تسجيله.
  static const String fontFamily = 'QpcHafs';

  /// الملفات ببصماتها (تُحدَّث مع كل بناء جديد للحزمة).
  static const files = <QpcFile>[
    QpcFile(
      name: 'mushaf_qpc_v1.json.gz',
      bytes: kQpcPackBytes,
      sha256: kQpcPackSha256,
    ),
    QpcFile(
      name: 'uthmanic_hafs_v22.ttf',
      bytes: kQpcFontBytes,
      sha256: kQpcFontSha256,
    ),
  ];

  static Future<Directory> _dir() async {
    final dir = Directory(
      '${(await getApplicationSupportDirectory()).path}/mushaf_qpc',
    );
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static Future<bool> isInstalled() async {
    final dir = await _dir();
    return files.every((f) {
      final file = File('${dir.path}/${f.name}');
      return file.existsSync() && file.lengthSync() == f.bytes;
    });
  }

  /// ينزّل الملفات الناقصة ويتحقق من بصماتها. [onProgress] من ٠ إلى ١.
  static Future<void> download({void Function(double)? onProgress}) async {
    final dir = await _dir();
    final total = files.fold<int>(0, (a, f) => a + f.bytes);
    var done = 0;
    for (final f in files) {
      final target = File('${dir.path}/${f.name}');
      if (target.existsSync() && target.lengthSync() == f.bytes) {
        done += f.bytes;
        continue;
      }
      final part = File('${target.path}.part');
      final before = done;
      await downloadResumable(
        url: Uri.parse('$baseUrl${f.name}'),
        part: part,
        expectedBytes: f.bytes,
        onProgress: (p) => onProgress?.call((before + p * f.bytes) / total),
      );
      final digest = (await sha256.bind(part.openRead()).first).toString();
      if (digest != f.sha256) {
        part.deleteSync();
        throw StateError('بصمة ${f.name} غير مطابقة');
      }
      await part.rename(target.path);
      done += f.bytes;
    }
    onProgress?.call(1);
  }

  static bool _fontLoaded = false;

  /// للتجربة فقط (--dart-define=QPC_FROM_ASSETS=true): الحزمة من assets/_qpc
  /// قبل رفعها؛ النسخة المنشورة تنزّلها من Hugging Face.
  static const bool fromAssets = bool.fromEnvironment('QPC_FROM_ASSETS');

  /// يقرأ الحزمة المنزَّلة ويسجّل خطها؛ null إن لم تُنزَّل بعد.
  static Future<QpcMushaf?> load() async {
    if (fromAssets) {
      if (!_fontLoaded) {
        final loader = FontLoader(fontFamily)
          ..addFont(rootBundle.load('assets/_qpc/uthmanic_hafs_v22.ttf'));
        await loader.load();
        _fontLoaded = true;
      }
      final packed = await rootBundle.load('assets/_qpc/mushaf_qpc_v1.json.gz');
      final json = utf8.decode(gzip.decode(packed.buffer.asUint8List()));
      return QpcMushaf.fromJson(jsonDecode(json) as Map<String, dynamic>);
    }
    if (!await isInstalled()) return null;
    final dir = await _dir();
    if (!_fontLoaded) {
      final bytes = await File('${dir.path}/uthmanic_hafs_v22.ttf')
          .readAsBytes();
      final loader = FontLoader(fontFamily)
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      _fontLoaded = true;
    }
    final packed = await File('${dir.path}/mushaf_qpc_v1.json.gz')
        .readAsBytes();
    final json = utf8.decode(gzip.decode(packed));
    return QpcMushaf.fromJson(jsonDecode(json) as Map<String, dynamic>);
  }

  static Future<void> delete() async {
    final dir = await _dir();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

class QpcFile {
  const QpcFile({
    required this.name,
    required this.bytes,
    required this.sha256,
  });
  final String name;
  final int bytes;
  final String sha256;
}

// ثوابت الحزمة الحالية — من out/mushaf_qpc/manifest.json.
const int kQpcPackBytes = 483081;
const String kQpcPackSha256 =
    '6b7fc1ff437520dce9e1331ba9484aa821155761d1ed8766aa27bfdd163ca6dc';
const int kQpcFontBytes = 297688;
const String kQpcFontSha256 =
    'a6e59510dcaf3ec99db49427321a035ed94af555ffc7d27e7f430b5fd5e179f8';
