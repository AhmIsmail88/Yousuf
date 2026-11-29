import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/pdf/pdf_store.dart';
import 'library_catalog.dart';

/// مكتبة الفقه: أمهات كتب المذاهب الأربعة مصوّرةً (PDF لكل مجلد) على
/// Hugging Face (yousuf-library/fiqh). الفهرس `assets/library/fiqh.json` من
/// `tools/content_builder/stage_uploads.py` (المصدر: وقفية / archive.org).
class FiqhVolume {
  const FiqhVolume({
    required this.file,
    required this.volume,
    required this.bytes,
    required this.sha256,
  });

  final String file;
  final int volume;
  final int bytes;
  final String sha256;

  PdfAsset get pdf => PdfAsset(
    key: 'fiqh_${file.replaceAll('/', '_').replaceAll('.pdf', '')}',
    url: '${libraryBooksBaseUrl}fiqh/$file',
    bytes: bytes,
    sha256: sha256,
  );
}

class FiqhWork {
  const FiqhWork({
    required this.slug,
    required this.title,
    required this.author,
    required this.madhab,
    required this.volumes,
    this.deathHijri,
    this.editor,
    this.publisher,
  });

  factory FiqhWork.fromJson(Map<String, dynamic> j) => FiqhWork(
    slug: j['slug'] as String,
    title: j['title'] as String,
    author: j['author'] as String,
    madhab: j['madhab'] as String,
    deathHijri: (j['death_hijri'] as num?)?.toInt(),
    editor: j['editor'] as String?,
    publisher: j['publisher'] as String?,
    volumes: [
      for (final f in j['files'] as List)
        FiqhVolume(
          file: f['file'] as String,
          volume: (f['volume'] as num?)?.toInt() ?? 1,
          bytes: (f['bytes'] as num).toInt(),
          sha256: f['sha256'] as String,
        ),
    ],
  );

  final String slug;
  final String title;
  final String author;
  final String madhab;
  final int? deathHijri;
  final String? editor;
  final String? publisher;
  final List<FiqhVolume> volumes;

  int get bytes => volumes.fold(0, (sum, v) => sum + v.bytes);
}

List<FiqhWork> parseFiqhWorks(String raw) => [
  for (final w in (jsonDecode(raw) as Map<String, dynamic>)['works'] as List)
    FiqhWork.fromJson(w as Map<String, dynamic>),
];

final fiqhWorksProvider = FutureProvider<List<FiqhWork>>(
  (ref) async =>
      parseFiqhWorks(await rootBundle.loadString('assets/library/fiqh.json')),
);
