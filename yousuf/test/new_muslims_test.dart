import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yousuf/core/prefs/shared_preferences_provider.dart';
import 'package:yousuf/features/history/domain/library_catalog.dart';
import 'package:yousuf/features/new_muslims/domain/new_muslims_catalog.dart';
import 'package:yousuf/features/new_muslims/presentation/new_muslims_screen.dart';
import 'package:yousuf/l10n/generated/app_localizations.dart';

void main() {
  test('فهرس المسلمين الجدد: كتب بلغاتها ومرئيات بأحجامها', () {
    expect(newMuslimBooks, hasLength(15));
    for (final book in newMuslimBooks) {
      expect(contentLanguageNames, contains(book.language), reason: book.slug);
      expect(
        newMuslimTopics.map((t) => t.$1),
        contains(book.topic),
        reason: book.slug,
      );
    }
    expect(
      newMuslimBooks.where((b) => b.isRtl).map((b) => b.language).toSet(),
      {'ar'},
    );
    // لا تظهر تبويباً في المكتبة.
    expect(librarySections, isNot(contains(newMuslimsSection)));

    expect(newMuslimVideos, hasLength(11));
    expect(newMuslimVideos.map((v) => v.slug).toSet(), hasLength(11));
    for (final video in newMuslimVideos) {
      expect(video.bytes, greaterThan(1000000));
      expect(video.url, endsWith('/new_muslims/videos/${video.slug}.mp4'));
    }
  });

  Future<void> pump(WidgetTester tester, Locale locale) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          locale: locale,
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const NewMuslimsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('الواجهة الإنجليزية تبدأ بكتب الإنجليزية، والتصفية تعمل', (
    tester,
  ) async {
    await pump(tester, const Locale('en'));
    expect(
      find.text('A Brief Illustrated Guide to Understanding Islam'),
      findsOneWidget,
    );
    expect(
      find.text('Petit guide illustré pour comprendre l\'islam'),
      findsNothing,
    );

    await tester.tap(find.text('Français'));
    await tester.pumpAndSettle();
    expect(
      find.text('Petit guide illustré pour comprendre l\'islam'),
      findsOneWidget,
    );
    expect(find.text('Kitab at-Tawheed'), findsNothing);

    // لا مرئيات بالفرنسية.
    await tester.tap(find.text('Videos'));
    await tester.pumpAndSettle();
    expect(find.text('No videos in this language yet'), findsOneWidget);

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('How to Make Wudu — Step by Step'), findsOneWidget);
  });

  testWidgets('الواجهة العربية تعرض كل اللغات', (tester) async {
    await pump(tester, const Locale('ar'));
    // كل اللغات: أول الكتب إنجليزية (أساسيات الإيمان).
    expect(
      find.text('A Brief Illustrated Guide to Understanding Islam'),
      findsOneWidget,
    );
    await tester.tap(find.text('العربية'));
    await tester.pumpAndSettle();
    expect(find.text('فقه الطهارة'), findsOneWidget);
    expect(find.text('Kitab at-Tawheed'), findsNothing);
    await tester.tap(find.text('المرئيات'));
    await tester.pumpAndSettle();
    expect(find.text('كيفية الاستنجاء'), findsOneWidget);
  });
}
