import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yousuf/app/app.dart';
import 'package:yousuf/core/prefs/shared_preferences_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('شاشة صلاتي تعرض المواقيت الستة والضحى والثلث الأخير', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'onboarding.done': true});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const YousufApp(),
      ),
    );
    await tester.pumpAndSettle();

    // الانتقال إلى تبويب صلاتي (لغة الاختبار الافتراضية en).
    await tester.tap(find.text('My Prayer'));
    await tester.pumpAndSettle();

    // الصلوات الستة بأسمائها العربية (الواجهة عربية دائماً للمحتوى الشرعي).
    for (final label in [
      'الفجر',
      'الشروق',
      'الظهر',
      'العصر',
      'المغرب',
      'العشاء',
    ]) {
      expect(find.text(label), findsOneWidget, reason: 'الصلاة $label');
    }

    expect(find.text('الضحى'), findsOneWidget);
    expect(find.text('الثلث الأخير من الليل'), findsOneWidget);
  });
}
