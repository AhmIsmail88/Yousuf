import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yousuf/core/db/content_db.dart';
import 'package:yousuf/core/prefs/shared_preferences_provider.dart';
import 'package:yousuf/features/recitations/data/recitation_store.dart';
import 'package:yousuf/features/quran/presentation/downloads_screen.dart';
import 'package:yousuf/features/quran/presentation/quran_providers.dart';

import 'recitation_test_helpers.dart';

/// اختبار ودجت لمركز التحميلات: العرض، تغيير القارئ، وتأكيد التحميل.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ContentDb content;
  late Directory temp;

  setUpAll(() {
    content = ContentDb.openFile(
      File('assets/db/content.sqlite').absolute.path,
    );
  });

  tearDownAll(() => content.dispose());

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('yousuf_downloads_test');
  });

  tearDown(() async {
    if (temp.existsSync()) await temp.delete(recursive: true);
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    loadTestRecitationLibrary();
    RecitationStore.supportDirectory = () async => temp;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          contentDbProvider.overrideWith((ref) async => content),
        ],
        child: const MaterialApp(home: DownloadsScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('يعرض القارئ وخيارات التحميل', (tester) async {
    await pumpScreen(tester);
    await _settleIo(tester);

    expect(find.text('التحميلات'), findsOneWidget);
    expect(find.text('محمد صديق المنشاوي'), findsOneWidget);
    expect(find.text('المصحف كاملاً'), findsOneWidget);
    expect(find.text('جزء'), findsOneWidget);
    expect(find.text('سورة'), findsOneWidget);
    expect(find.text('صفحة'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('المحمّل على جهازك'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await _settleIo(tester);
    // محتوى القسم يعتمد على قراءة ملفات حقيقية — يُختبر في اختبارات المستودع.
    expect(find.text('المحمّل على جهازك'), findsOneWidget);
  });

  testWidgets('تأكيد تحميل المصحف يوضّح الحجم ويلغي بلا تنزيل', (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.text('المصحف كاملاً'));
    for (var i = 0; i < 5 && find.text('إلغاء').evaluate().isEmpty; i++) {
      await _settleIo(tester);
    }

    expect(find.textContaining('١١٤ سورة'), findsWidgets);
    expect(find.textContaining('الحجم'), findsOneWidget);

    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(find.textContaining('جارٍ تحميل'), findsNothing);
  });

  testWidgets('تغيير القارئ يحدّث العنوان ويُحفظ', (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.text('تغيير'));
    await tester.pumpAndSettle();

    expect(find.text('مشاري العفاسي'), findsOneWidget);
    await tester.tap(find.text('مشاري العفاسي'));
    await tester.pumpAndSettle();

    expect(find.text('مشاري العفاسي'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('quran.mushaf_reciter'), 'afasy_murattal');
  });
}

/// يمنح عمليات الملفات الحقيقية فرصة الاكتمال ثم يُعيد الاستقرار.
Future<void> _settleIo(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 40)),
  );
  await tester.pumpAndSettle();
}
