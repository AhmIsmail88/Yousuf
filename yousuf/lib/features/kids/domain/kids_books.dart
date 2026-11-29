import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/pdf/pdf_store.dart';
import '../data/tuhfa_repository.dart' show kidsMediaBaseUrl;

/// كتب الأطفال المصوّرة: ملفات PDF على Hugging Face (yousuf-kids/books)
/// بأغلفة مصغّرة. الفهرس `assets/kids/books.json` من
/// `tools/content_builder/stage_uploads.py` (مكتبة «كتب أطفال»).
class KidsBook {
  const KidsBook({
    required this.slug,
    required this.title,
    required this.series,
    required this.category,
    required this.pages,
    required this.bytes,
    required this.sha256,
    required this.hasCover,
    this.ageMin,
    this.ageMax,
  });

  factory KidsBook.fromJson(Map<String, dynamic> j) => KidsBook(
    slug: j['slug'] as String,
    title: (j['title'] as String).trim(),
    series: (j['series'] as String? ?? '').trim(),
    category: j['category'] as String,
    pages: (j['pages'] as num?)?.toInt() ?? 0,
    bytes: (j['bytes'] as num).toInt(),
    sha256: j['sha256'] as String?,
    hasCover: j['cover'] != null,
    ageMin: (j['age_min'] as num?)?.toInt(),
    ageMax: (j['age_max'] as num?)?.toInt(),
  );

  final String slug;
  final String title;
  final String series;
  final String category;
  final int pages;
  final int bytes;
  final String? sha256;
  final bool hasCover;
  final int? ageMin;
  final int? ageMax;

  String get coverUrl => '${kidsMediaBaseUrl}covers/$slug.jpg';

  PdfAsset get pdf => PdfAsset(
    key: 'kids_$slug',
    url: '${kidsMediaBaseUrl}books/$slug.pdf',
    bytes: bytes,
    sha256: sha256,
  );
}

List<KidsBook> parseKidsBooks(String raw) => [
  for (final b in (jsonDecode(raw) as Map<String, dynamic>)['books'] as List)
    KidsBook.fromJson(b as Map<String, dynamic>),
];

final kidsBooksProvider = FutureProvider<List<KidsBook>>(
  (ref) async =>
      parseKidsBooks(await rootBundle.loadString('assets/kids/books.json')),
);
