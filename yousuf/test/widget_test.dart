import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yousuf/app/app.dart';

void main() {
  testWidgets('التطبيق يُبنى مع شريط التنقل السفلي بأربعة تبويبات', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: YousufApp()));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    // لغة بيئة الاختبار الافتراضية en
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Quran'), findsOneWidget);
    expect(find.text('Adhkar'), findsOneWidget);
    expect(find.text('My Prayer'), findsOneWidget);
  });
}
