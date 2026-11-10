import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/db/content_db.dart';
import '../data/quran_repository.dart';
import '../domain/quran_models.dart';

/// قاعدة المحتوى (تُفتح مرة واحدة لكل تشغيل).
final contentDbProvider = FutureProvider<ContentDb>((ref) async {
  final content = await ContentDb.openFromAsset();
  ref.onDispose(content.dispose);
  return content;
});

/// مستودع المصحف.
final quranRepositoryProvider = FutureProvider<QuranRepository>((ref) async {
  final content = await ref.watch(contentDbProvider.future);
  return QuranRepository(content);
});

/// السور الـ114.
final surahsProvider = FutureProvider<List<Surah>>((ref) async {
  final repository = await ref.watch(quranRepositoryProvider.future);
  return repository.surahs();
});

/// نص البحث الحالي.
class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void update(String query) => state = query;
}

final searchQueryProvider =
    NotifierProvider<SearchQueryNotifier, String>(SearchQueryNotifier.new);

/// نتائج البحث (فارغة لأقل من حرفين).
final searchResultsProvider =
    FutureProvider<List<AyahSearchHit>>((ref) async {
  final query = ref.watch(searchQueryProvider).trim();
  if (query.length < 2) return const [];
  final repository = await ref.watch(quranRepositoryProvider.future);
  return repository.search(query);
});

/// آيات صفحة مصحف.
final quranPageProvider =
    FutureProvider.family<QuranPage, int>((ref, pageNumber) async {
  final repository = await ref.watch(quranRepositoryProvider.future);
  return repository.page(pageNumber);
});

const _lastPageKey = 'quran.last_page';

/// آخر صفحة قراءة (لمتابعة القراءة).
final lastReadPageProvider = FutureProvider<int>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getInt(_lastPageKey) ?? 1;
});

/// يحفظ آخر صفحة قراءة.
Future<void> saveLastReadPage(int page) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setInt(_lastPageKey, page);
}
