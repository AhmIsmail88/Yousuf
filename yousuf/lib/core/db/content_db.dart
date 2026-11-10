import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

/// قاعدة المحتوى `content.sqlite` — للقراءة فقط (SPEC §5).
///
/// في الإنتاج: تُنسخ من الأصول مرة واحدة إلى مجلد دعم التطبيق ثم تُفتح
/// للقراءة فقط. في الاختبارات: افتح الملف مباشرة بـ [ContentDb.openFile].
class ContentDb {
  ContentDb._(this.db);

  final Database db;

  static const String assetPath = 'assets/db/content.sqlite';
  static const String _fileName = 'content.sqlite';

  /// يفتح نسخة التطبيق (ينسخ الأصل أول مرة).
  static Future<ContentDb> openFromAsset() async {
    final directory = await getApplicationSupportDirectory();
    final file = File('${directory.path}/$_fileName');
    if (!file.existsSync()) {
      final bytes = await rootBundle.load(assetPath);
      await file.writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        flush: true,
      );
    }
    return ContentDb._(sqlite3.open(file.path, mode: OpenMode.readOnly));
  }

  /// يفتح ملفاً على القرص مباشرة — للاختبارات والأدوات.
  static ContentDb openFile(String path) =>
      ContentDb._(sqlite3.open(path, mode: OpenMode.readOnly));

  /// إصدار المحتوى (content_version) — للمقارنة عند التحديث.
  String? contentVersion() {
    final rows = db.select('SELECT version FROM content_version LIMIT 1');
    return rows.isEmpty ? null : rows.first['version'] as String?;
  }

  void dispose() => db.close();
}
