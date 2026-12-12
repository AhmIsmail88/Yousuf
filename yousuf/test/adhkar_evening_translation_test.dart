import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('ترجمة أذكار المساء بصيغة المساء لا الصباح', () {
    final db = sqlite3.open(
      'assets/db/content.sqlite',
      mode: OpenMode.readOnly,
    );
    addTearDown(db.close);
    List<String> of(String slug) => [
      for (final r in db.select(
        'SELECT d.translation_en t, d.transliteration_en l FROM dhikr d '
        'JOIN dhikr_category c ON c.id = d.category_id WHERE c.slug = ?',
        [slug],
      ))
        '${r['t'] ?? ''} ${r['l'] ?? ''}'.toLowerCase(),
    ];
    final evening = of('evening');
    expect(
      evening.where((t) => t.contains('reached the evening')),
      hasLength(5),
    );
    for (final t in evening) {
      expect(t, isNot(contains('asbahal-mulku')));
      expect(t, isNot(contains('asbahtu')));
      expect(t, isNot(contains('we rise upon')));
      if (t.contains('reached the morning')) {
        // «اللهم بك أمسينا وبك أصبحنا» يجمعهما، والمساء أولاً.
        expect(
          t.indexOf('reached the evening'),
          inInclusiveRange(0, t.indexOf('reached the morning')),
        );
      }
    }
    expect(of('morning').where((t) => t.contains('amsayna wa-amsal')), isEmpty);
  });
}
