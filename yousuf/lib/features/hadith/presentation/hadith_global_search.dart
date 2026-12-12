import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../../history/data/library_store.dart';
import '../../history/domain/library_catalog.dart';
import '../../history/presentation/history_screen.dart';
import '../../quran/domain/recitation_matcher.dart' show normalizeForMatch;
import '../data/hadith_book_store.dart';
import '../domain/hadith_library.dart';
import '../domain/hadith_models.dart';
import 'hadith_providers.dart';
import 'hadith_screen.dart';

/// جذع الكلمة للمطابقة كما في فهرس كتب الحديث: بلا «ال» وما يسبقها من حرف
/// عطف أو جر (و، ف، ب، ك، ل).
String _stem(String word) {
  final m = RegExp(r'^[وفبكل]?ال(.{2,})$').firstMatch(word);
  if (m != null) return m.group(1)!;
  if (word.startsWith('لل') && word.length > 3) return word.substring(2);
  return word;
}

/// كلمات البحث: تُحذف التاء المربوطة الأخيرة («النية» تطابق «النيات»)، ثم
/// التطبيع والجذع. كل كلمة تُطابَق بادئةً لكلمة في النص.
List<String> searchWords(String query) =>
    normalizeForMatch(query.replaceAll(RegExp(r'ة(?=[ً-ْ]*(\s|$))'), ''))
        .split(' ')
        .map(_stem)
        .where((w) => w.length >= 2)
        .toList(growable: false);

/// هل يحوي النص (المطبَّع) كل الكلمات بادئاتٍ لكلماته؟
bool matchesAll(String normalized, List<String> words) {
  final stems = normalized.split(' ').map(_stem).toList(growable: false);
  return words.every((w) => stems.any((s) => s.startsWith(w)));
}

/// مقتطف حول أول تطابق في نص مطبَّع.
String snippetAround(String normalized, List<String> words, {int span = 90}) {
  final at = normalized.indexOf(words.first);
  final start = (at - span ~/ 2).clamp(0, normalized.length);
  final end = (start + span).clamp(0, normalized.length);
  return '${start > 0 ? '… ' : ''}${normalized.substring(start, end)}'
      '${end < normalized.length ? ' …' : ''}';
}

/// نتيجة من كتاب مكتبة (نص بصفحات): الصفحة ومقتطفها.
typedef PageHit = ({int page, String snippet});

/// يبحث في صفحات كتاب مكتبة منزَّل (في معزل حتى لا تتجمد الواجهة).
Future<List<PageHit>> searchLibraryFile(
  String path,
  String query, {
  int limit = 40,
}) => Isolate.run(() {
  final words = searchWords(query);
  if (words.isEmpty) return const <PageHit>[];
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    final hits = <PageHit>[];
    for (final row in db.select('SELECT id, text FROM page ORDER BY id')) {
      final normalized = normalizeForMatch(row['text'] as String);
      if (matchesAll(normalized, words)) {
        hits.add((
          page: row['id'] as int,
          snippet: snippetAround(normalized, words),
        ));
        if (hits.length >= limit) break;
      }
    }
    return hits;
  } finally {
    db.close();
  }
});

/// يبحث في كتاب حديث منزَّل (فهرس FTS) في معزل.
Future<List<BookHadith>> searchHadithFile(String path, String query) =>
    Isolate.run(() {
      final db = HadithBookDb.open(path);
      try {
        return db.search(query, limit: 40);
      } finally {
        db.close();
      }
    });

/// البحث العام: الأربعينات المضمّنة + كل كتب الحديث المنزَّلة + كتب الحديث
/// وشروحه المنزَّلة من المكتبة. البحث داخل كتاب واحد باقٍ في شاشة الكتاب.
class HadithGlobalSearchScreen extends ConsumerStatefulWidget {
  const HadithGlobalSearchScreen({super.key});

  @override
  ConsumerState<HadithGlobalSearchScreen> createState() =>
      _HadithGlobalSearchState();
}

sealed class _Group {
  const _Group(this.title);
  final String title;
  int get count;
}

class _HadithGroup extends _Group {
  const _HadithGroup(super.title, this.bookName, this.hits);
  final String bookName;
  final List<BookHadith> hits;
  @override
  int get count => hits.length;
}

class _BundledGroup extends _Group {
  const _BundledGroup(super.title, this.hits);
  final List<Hadith> hits;
  @override
  int get count => hits.length;
}

class _LibraryGroup extends _Group {
  const _LibraryGroup(super.title, this.book, this.hits);
  final LibraryBook book;
  final List<PageHit> hits;
  @override
  int get count => hits.length;
}

class _HadithGlobalSearchState extends ConsumerState<HadithGlobalSearchScreen> {
  List<_Group>? _groups;
  bool _searching = false;
  int _searched = 0;

  Future<void> _search(String query) async {
    final words = searchWords(query);
    if (words.isEmpty) return;
    setState(() => _searching = true);
    final groups = <_Group>[];
    var searched = 0;

    // الأربعينات المضمّنة.
    final bundled = await ref.read(hadithBooksProvider.future);
    for (final book in bundled) {
      final hadiths = await ref.read(bundledHadithProvider(book.id).future);
      searched++;
      final hits = hadiths
          .where((h) => matchesAll(normalizeForMatch(h.text), words))
          .toList();
      if (hits.isNotEmpty) groups.add(_BundledGroup(book.nameAr, hits));
    }

    // الكتب التسعة المنزَّلة.
    final downloaded = await ref.read(downloadedHadithBooksProvider.future);
    for (final book in hadithCatalog) {
      if (!downloaded.contains(book.slug)) continue;
      final file = await HadithBookStore.fileFor(book.slug);
      searched++;
      final hits = await searchHadithFile(file.path, query);
      if (hits.isNotEmpty) {
        groups.add(_HadithGroup(book.nameAr, book.nameAr, hits));
      }
    }

    // كتب الحديث وشروحه من المكتبة.
    final library = await ref.read(downloadedLibraryProvider.future);
    for (final book in hadithLibraryBooks) {
      if (!library.contains(book.slug)) continue;
      final file = await LibraryStore.fileFor(book.slug);
      searched++;
      final hits = await searchLibraryFile(file.path, query);
      if (hits.isNotEmpty) groups.add(_LibraryGroup(book.title, book, hits));
    }

    if (!mounted) return;
    setState(() {
      _groups = groups;
      _searched = searched;
      _searching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = _groups;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: _search,
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: context.tr(
              'ابحث في كل كتب الحديث المحمَّلة…',
              'Search all downloaded hadith books…',
            ),
          ),
        ),
      ),
      body: _searching
          ? const Center(child: CircularProgressIndicator())
          : groups == null
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                context.tr(
                  'يشمل البحث الأربعين النووية وكل كتاب حديث نزّلته — من مكتبة الحديث أو كتب الحديث وشروحه.',
                  'Searches the Forty Hadith and every hadith book you downloaded.',
                ),
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            )
          : groups.isEmpty
          ? Center(
              child: Text(
                context.tr(
                  'لا نتائج في ${context.digits(_searched)} كتاباً محمَّلاً',
                  'No results in $_searched downloaded books',
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                for (final group in groups) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                    child: Text(
                      context.tr(
                        '${group.title} · ${context.digits(group.count)} نتيجة',
                        '${group.title} · ${group.count}',
                      ),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  ..._tiles(context, group),
                ],
              ],
            ),
    );
  }

  List<Widget> _tiles(BuildContext context, _Group group) => switch (group) {
    _HadithGroup(:final bookName, :final hits) => [
      for (final h in hits)
        _ResultTile(
          label: context.tr(
            'الحديث ${context.digits(h.number)}',
            'Hadith ${h.number}',
          ),
          text: h.text,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => HadithDetailScreen(
                number: h.number,
                text: h.text,
                bookName: bookName,
                grades: h.grades,
              ),
            ),
          ),
        ),
    ],
    _BundledGroup(:final title, :final hits) => [
      for (final h in hits)
        _ResultTile(
          label: context.tr(
            'الحديث ${context.digits(h.number)}',
            'Hadith ${h.number}',
          ),
          text: h.text,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => HadithDetailScreen(
                number: '${h.number}',
                text: h.text,
                bookName: title,
              ),
            ),
          ),
        ),
    ],
    _LibraryGroup(:final book, :final hits) => [
      for (final h in hits)
        _ResultTile(
          label: context.tr('صفحة ${context.digits(h.page)}', 'Page ${h.page}'),
          text: h.snippet,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => LibraryReader(book: book, initialPage: h.page),
            ),
          ),
        ),
    ],
  };
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.label,
    required this.text,
    required this.onTap,
  });

  final String label;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: scheme.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        child: ListTile(
          onTap: onTap,
          title: Text(label, style: Theme.of(context).textTheme.labelMedium),
          subtitle: Text(
            text,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontFamily: 'Amiri', fontSize: 16),
          ),
        ),
      ),
    );
  }
}
