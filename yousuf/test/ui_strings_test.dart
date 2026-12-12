import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yousuf/core/l10n/ui_strings.dart';

void main() {
  group('ترجمات الواجهة', () {
    setUpAll(() {
      UiStrings.register('de', {
        'Settings': 'Einstellungen',
        '{0} of {1}': '{0} von {1}',
        'Surah {0} · Ayah {1}': 'Sure {0} · Vers {1}',
      });
      UiStrings.register('ur', {'{0} of {1}': '{1} میں سے {0}'});
    });

    test('النص الثابت', () {
      expect(UiStrings.lookup('de', 'Settings'), 'Einstellungen');
      expect(UiStrings.lookup('de', 'Unknown'), isNull);
      expect(UiStrings.lookup('xx', 'Settings'), isNull);
    });

    test('القوالب تملأ المتغيرات، ويجوز تغيير ترتيبها', () {
      expect(UiStrings.lookup('de', '3 of 7'), '3 von 7');
      expect(UiStrings.lookup('ur', '3 of 7'), '7 میں سے 3');
      expect(
        UiStrings.lookup('de', 'Surah Al-Baqarah · Ayah 255'),
        'Sure Al-Baqarah · Vers 255',
      );
    });

    test('ملفات الترجمة صالحة وعلاماتها مطابقة لمفاتيحها', () {
      final mark = RegExp(r'\{\d+\}');
      for (final lang in UiStrings.languages) {
        final table = (jsonDecode(
          File('assets/l10n/ui_$lang.json').readAsStringSync(),
        ) as Map).cast<String, String>();
        expect(table.length, greaterThan(500), reason: lang);
        for (final MapEntry(:key, :value) in table.entries) {
          List<String> marks(String s) =>
              mark.allMatches(s).map((m) => m[0]!).toList()..sort();
          expect(marks(value), marks(key), reason: '$lang: $key');
        }
      }
    });
  });

  test('localize: أسماء النماذج بلغة الواجهة، والأردية تعود للعربية', () {
    UiStrings.register('de', {'Kuwait': 'Kuwait', 'Fajr': 'Fadschr'});
    UiStrings.register('ur', {'Fajr': 'فجر'});
    addTearDown(() => UiStrings.language = 'ar');
    UiStrings.language = 'de';
    expect(UiStrings.localize('Fajr', ar: 'الفجر'), 'Fadschr');
    expect(UiStrings.localize('Unknown', ar: 'مجهول'), 'Unknown');
    UiStrings.language = 'ur';
    expect(UiStrings.localize('Fajr', ar: 'الفجر'), 'فجر');
    expect(
      UiStrings.localize('Mishary Alafasy', ar: 'مشاري العفاسي'),
      'مشاري العفاسي',
    );
    UiStrings.language = 'en';
    expect(UiStrings.localize('Fajr', ar: 'الفجر'), 'Fajr');
  });

  test('القالب الذي يبدأ بنص ثابت يسبق ما يبدأ بمتغير', () {
    UiStrings.register('xx', {'{0} min': '{0} min', 'in {0}': 'dans {0}'});
    expect(UiStrings.lookup('xx', 'in 2 h 32 min'), 'dans 2 h 32 min');
    expect(UiStrings.lookup('xx', '5 min'), '5 min');
  });
}
