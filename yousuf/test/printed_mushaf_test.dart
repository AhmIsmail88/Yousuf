import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yousuf/core/prefs/shared_preferences_provider.dart';
import 'package:yousuf/features/quran/data/printed_mushaf_store.dart';
import 'package:yousuf/features/quran/domain/quran_models.dart';
import 'package:yousuf/features/quran/presentation/printed_mushaf_reader.dart';
import 'package:yousuf/features/quran/presentation/quran_providers.dart';

PrintedMushaf _mushaf({int pages = 5, String index = ''}) => PrintedMushaf(
  id: 'test',
  name: 'طبعة',
  nameEn: 'Edition',
  riwaya: 'حفص',
  riwayaEn: 'Hafs',
  pages: pages,
  bytes: 10,
  indexSha256: index,
  printedOffset: 1,
  surahs: [1, 2, for (var i = 0; i < 112; i++) pages],
);

class _OfflineStore extends PrintedMushafStore {
  _OfflineStore() : super(root: () async => Directory.systemTemp);
  @override
  Future<File> page(PrintedMushaf m, int page) async =>
      throw const HttpException('offline');
}

void main() {
  test('فهرس الطبعات: ١١٤ سورة مرتبة تبدأ بالأولى وتنتهي بالأخيرة', () {
    final list = [
      for (final j in jsonDecode(
        File('assets/mushaf_editions/catalog.json').readAsStringSync(),
      ) as List)
        PrintedMushaf.fromJson(j as Map<String, dynamic>),
    ];
    expect(list, hasLength(10));
    for (final m in list) {
      expect(m.surahs, hasLength(114), reason: m.id);
      expect(m.surahs.first, 1, reason: m.id);
      expect(m.surahs.last, m.pages, reason: m.id);
      expect(m.surahs, [...m.surahs]..sort(), reason: m.id);
      expect(m.indexSha256, hasLength(64));
      expect(File(m.thumbnail).existsSync(), isTrue, reason: m.id);
    }
  });

  test('عنوان الصفحة: السورة التي تبدأ فيها وإلا المستمرّة', () {
    final m = _mushaf();
    expect(m.surahAt(1), 1);
    expect(m.surahAt(2), 2);
    expect(m.surahAt(4), 2);
    expect(m.surahAt(5), 3);
  });

  group('التنزيل', () {
    late HttpServer server;
    late Directory root;
    late Map<String, List<int>> files;
    late PrintedMushaf m;
    late PrintedMushafStore store;
    var requests = 0;

    setUp(() async {
      // ربط اختبارات الودجت يعطّل الشبكة؛ نحتاج الخادم المحلي.
      HttpOverrides.global = null;
      requests = 0;
      root = await Directory.systemTemp.createTemp('printed');
      final pages = [for (var i = 1; i <= 5; i++) utf8.encode('صفحة $i')];
      final index = utf8.encode(
        jsonEncode({
          'pages': [
            for (final p in pages) [p.length, sha256.convert(p).toString()],
          ],
        }),
      );
      files = {
        '/test/index.json': index,
        for (var i = 0; i < 5; i++) '/test/00${i + 1}.webp': pages[i],
      };
      m = _mushaf(index: sha256.convert(index).toString());
      server = await HttpServer.bind('127.0.0.1', 0);
      server.listen((r) async {
        requests++;
        final body = files[r.uri.path];
        if (body == null) {
          r.response.statusCode = 404;
        } else {
          r.response.add(body);
        }
        await r.response.close();
      });
      store = PrintedMushafStore(
        root: () async => root,
        baseUrl: 'http://127.0.0.1:${server.port}/',
      );
    });
    tearDown(() async {
      await server.close(force: true);
      await root.delete(recursive: true);
    });

    test('الصفحة تُنزَّل مرة واحدة ثم من الجهاز', () async {
      final both = await Future.wait([store.page(m, 2), store.page(m, 2)]);
      expect(both.first.readAsStringSync(), 'صفحة 2');
      expect(requests, 2); // الفهرس والصفحة
      await store.page(m, 2);
      expect(requests, 2);
      expect(await store.savedPages(m), {2});
    });

    test('صفحة تغيّرت على الخادم تُرفض ولا تُحفظ', () async {
      files['/test/003.webp'] = utf8.encode('صفحة 9');
      await expectLater(store.page(m, 3), throwsStateError);
      expect(await store.savedPages(m), isEmpty);
    });

    test('الطبعة كاملة ثم حذفها، والفشل يُبلَّغ', () async {
      final removed = files.remove('/test/005.webp')!;
      await expectLater(
        store.downloadAll(
          m,
          onProgress: (_) {},
          cancelled: () => false,
          tolerance: 1,
        ),
        throwsA(isA<HttpException>()),
      );
      files['/test/005.webp'] = removed;
      var last = 0.0;
      await store.downloadAll(
        m,
        onProgress: (p) => last = p,
        cancelled: () => false,
      );
      expect(last, 1);
      expect(await store.savedPages(m), {1, 2, 3, 4, 5});
      await store.delete(m);
      expect(await store.savedPages(m), isEmpty);
    });
  });

  testWidgets('يفتح على آخر صفحة، يقلّب من اليمين، ويحفظ الموضع', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'printed_mushaf.last.test': 2});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          printedMushafStoreProvider.overrideWithValue(_OfflineStore()),
          surahsProvider.overrideWith(
            (ref) async => [
              for (var i = 1; i <= 114; i++)
                Surah(
                  id: i,
                  nameAr: 'س$i',
                  nameEn: 'S$i',
                  revelation: 'makki',
                  ayahCount: 1,
                  startPage: 1,
                ),
            ],
          ),
        ],
        child: MaterialApp(home: PrintedMushafReader(mushaf: _mushaf())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('س2 · '), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);

    // السحب إلى اليمين = الصفحة التالية في المصحف.
    await tester.fling(find.byType(PageView), const Offset(400, 0), 1500);
    await tester.pumpAndSettle();
    expect(prefs.getInt('printed_mushaf.last.test'), 3);

    await tester.tap(find.byTooltip('فهرس السور'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('س3'));
    await tester.pumpAndSettle();
    expect(prefs.getInt('printed_mushaf.last.test'), 5);
  });
}
