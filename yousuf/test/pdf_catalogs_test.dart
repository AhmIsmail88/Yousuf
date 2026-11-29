import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yousuf/features/history/domain/fiqh_catalog.dart';
import 'package:yousuf/features/kids/domain/kids_books.dart';

void main() {
  test('كتب الأطفال: ملفات PDF ببصمات وروابط وأغلفة', () {
    final books = parseKidsBooks(
      File('assets/kids/books.json').readAsStringSync(),
    );
    expect(books, hasLength(227));
    expect(books.map((b) => b.slug).toSet(), hasLength(227));
    // كتيّب الأذكار المولّد آلياً لا يُنشر قبل المراجعة.
    expect(books.map((b) => b.slug), isNot(contains('adhkar-001')));
    for (final b in books) {
      expect(b.sha256, matches(RegExp(r'^[0-9a-f]{64}$')), reason: b.slug);
      expect(b.pdf.url, endsWith('/books/${b.slug}.pdf'));
      expect(b.pdf.key, 'kids_${b.slug}');
      expect(b.bytes, greaterThan(1000));
    }
    expect(books.where((b) => b.hasCover), hasLength(227));
  });

  test('كتب المذاهب: كل مجلد بملف وبصمة ومفتاح فريد', () {
    final works = parseFiqhWorks(
      File('assets/library/fiqh.json').readAsStringSync(),
    );
    expect(works, hasLength(41));
    expect(works.map((w) => w.madhab).toSet(), hasLength(4));
    final volumes = [for (final w in works) ...w.volumes];
    expect(volumes, hasLength(285));
    expect(volumes.map((v) => v.pdf.key).toSet(), hasLength(285));
    for (final v in volumes) {
      expect(v.pdf.url, contains('/fiqh/${v.file}'));
      expect(v.sha256, matches(RegExp(r'^[0-9a-f]{64}$')));
    }
  });

  test('المتون: سبعة متون بأبياتها (تحفة الأطفال لها شاشتها)', () {
    final books =
        (jsonDecode(File('assets/library/mutoon.json').readAsStringSync())
                as Map<String, dynamic>)['books']
            as List;
    expect(books, hasLength(7));
    expect(books.map((b) => b['id']), isNot(contains('tuhfat_al_atfal')));
    final verses = books.fold<int>(
      0,
      (n, b) =>
          n +
          (b['sections'] as List).fold<int>(
            0,
            (m, s) => m + (s['verses'] as List).length,
          ),
    );
    expect(verses, 999);
  });
}
