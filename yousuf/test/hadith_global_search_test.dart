import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:yousuf/features/hadith/presentation/hadith_global_search.dart';

void main() {
  test('البحث في كتاب مكتبة: يتجاهل التشكيل ويطابق كل الكلمات', () async {
    final dir = Directory.systemTemp.createTempSync('yousuf_search');
    final path = '${dir.path}/book.sqlite';
    final db = sqlite3.open(path)
      ..execute('CREATE TABLE page (id INTEGER PRIMARY KEY, text TEXT)')
      ..execute('INSERT INTO page VALUES (1, ?)', [
        'حَدَّثَنَا الْحُمَيْدِيُّ قَالَ: «إِنَّمَا الأَعْمَالُ بِالنِّيَّاتِ»',
      ])
      ..execute('INSERT INTO page VALUES (2, ?)', ['باب الوضوء ثلاثا ثلاثا'])
      ..execute('INSERT INTO page VALUES (3, ?)', ['الأعمال الصالحة']);
    db.close();

    final hits = await searchLibraryFile(path, 'الاعمال بالنيات');
    expect(hits.map((h) => h.page), [1]);
    expect(hits.first.snippet, contains('بالنيات'));

    expect(await searchLibraryFile(path, 'الوضوء'), hasLength(1));
    expect(await searchLibraryFile(path, 'زكاة'), isEmpty);
    dir.deleteSync(recursive: true);
  });

  test('كلمات البحث تُطبَّع ويُهمل الحرف الواحد', () {
    expect(searchWords('إِنَّمَا الأَعْمَالُ و'), ['انما', 'اعمال']);
    // «النية» تطابق «بالنيات» كما في فهرس الكتب.
    expect(searchWords('النية'), ['ني']);
    expect(matchesAll('انما الاعمال بالنيات', searchWords('النية')), isTrue);
    expect(matchesAll('باب الوضوء', searchWords('النية')), isFalse);
  });
}
