import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yousuf/app/app.dart';
import 'package:yousuf/core/db/content_db.dart';
import 'package:yousuf/features/prayer/data/prayer_settings_repository.dart';
import 'package:yousuf/features/prayer/presentation/prayer_providers.dart';
import 'package:yousuf/features/quran/presentation/quran_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('التطبيق يُبنى مع شريط التنقل السفلي بأربعة تبويبات', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // تجنّب plugins غير المتاحة في بيئة الاختبار.
          prayerSettingsProvider.overrideWith((ref) async => const PrayerSettings()),
          lastReadPageProvider.overrideWith((ref) async => 1),
          contentDbProvider.overrideWith(
            (ref) async => ContentDb.openFile('assets/db/content.sqlite'),
          ),
        ],
        child: const YousufApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    // لغة بيئة الاختبار الافتراضية en
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Quran'), findsOneWidget);
    expect(find.text('Adhkar'), findsOneWidget);
    expect(find.text('My Prayer'), findsOneWidget);
  });
}
