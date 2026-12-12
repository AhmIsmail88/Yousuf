import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yousuf/core/prefs/shared_preferences_provider.dart';
import 'package:yousuf/features/quran/data/printed_mushaf_store.dart';
import 'package:yousuf/features/quran/presentation/mushaf_chooser_screen.dart';
import 'package:yousuf/features/quran/presentation/mushaf_home_screen.dart';
import 'package:yousuf/features/quran/presentation/printed_mushaf_reader.dart';
import 'package:yousuf/features/quran/presentation/quran_providers.dart';

class _OfflineStore extends PrintedMushafStore {
  _OfflineStore() : super(root: () async => Directory.systemTemp);
  @override
  Future<File> page(PrintedMushaf m, int page) async =>
      throw const HttpException('offline');
  @override
  Future<Set<int>> savedPages(PrintedMushaf m) async => {};
}

PrintedMushaf _m(String id, String name, String riwaya) => PrintedMushaf(
  id: id,
  name: name,
  nameEn: name,
  riwaya: riwaya,
  riwayaEn: riwaya,
  pages: 4,
  bytes: 1,
  indexSha256: '',
  printedOffset: 0,
  surahs: [for (var i = 0; i < 114; i++) i == 0 ? 1 : 4],
);

void main() {
  testWidgets('الاختيار بالرواية، والنجمة تجعل المصحف يُفتح مباشرة', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 891);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          printedMushafStoreProvider.overrideWithValue(_OfflineStore()),
          surahsProvider.overrideWith((ref) async => throw StateError('—')),
          printedMushafsProvider.overrideWith(
            (ref) async => [
              _m('qatar', 'مصحف قطر', 'حفص عن عاصم'),
              _m('tunisia', 'مصحف تونس', 'قالون عن نافع'),
            ],
          ),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            initialLocation: '/quran',
            routes: [
              GoRoute(
                path: '/quran',
                builder: (_, _) => const MushafHomeScreen(),
              ),
              GoRoute(
                path: '/mushafs',
                builder: (_, _) => const MushafChooserScreen(),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // بلا افتراضي: شاشة الاختيار بعناوين الروايات.
    expect(find.text('حفص عن عاصم'), findsOneWidget);
    expect(find.text('قالون عن نافع'), findsOneWidget);
    expect(find.text('مصحف التطبيق'), findsOneWidget);

    Finder star(String title) => find.descendant(
      of: find.ancestor(of: find.text(title), matching: find.byType(Card)),
      matching: find.byTooltip('اجعله الافتراضي'),
    );

    await tester.tap(star('مصحف تونس'));
    await tester.pumpAndSettle();
    expect(prefs.getString('quran.default_mushaf'), 'printed:tunisia');
    expect(find.byType(PrintedMushafReader), findsOneWidget);

    // «المصاحف» ثم افتراضي آخر: نعود إلى التبويب وقد تبدّل.
    await tester.tap(find.text('المصاحف'));
    await tester.pumpAndSettle();
    await tester.tap(star('مصحف قطر'));
    await tester.pumpAndSettle();
    expect(find.byType(MushafChooserScreen), findsNothing);
    final reader = tester.widget<PrintedMushafReader>(
      find.byType(PrintedMushafReader),
    );
    expect(reader.mushaf.id, 'qatar');

    // إلغاء الافتراضي: يعود السؤال.
    await tester.tap(find.text('المصاحف'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('إلغاء الافتراضي'));
    await tester.pumpAndSettle();
    expect(prefs.getString('quran.default_mushaf'), isNull);
  });
}
