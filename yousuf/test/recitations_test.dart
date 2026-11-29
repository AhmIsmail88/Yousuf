import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yousuf/features/recitations/domain/recitation_catalog.dart';

/// فهرس التلاوات الكاملة المضمَّن (recitations.py).
void main() {
  final reciters = parseRecitations(
    File('assets/audio/recitations.json').readAsStringSync(),
  );

  test('٥٦ مصحفاً، لكل منها ١١٤ سورة بحجم ومدة', () {
    expect(reciters, hasLength(57));
    for (final r in reciters) {
      expect(r.bytes, hasLength(114), reason: r.id);
      expect(r.seconds, hasLength(114), reason: r.id);
      expect(r.bytes.every((b) => b > 10000), isTrue, reason: r.id);
      expect(recitationStyles, contains(r.style), reason: r.id);
    }
    expect(reciters.map((r) => r.id).toSet(), hasLength(57));
  });

  test('رابط السورة على Hugging Face', () {
    final r = reciters.firstWhere((r) => r.id == 'minshawi_murattal');
    expect(
      r.urlFor(2).toString(),
      endsWith(
        '/datasets/Ahm20/yousuf-quran-audio/resolve/main/'
        'minshawi_murattal/002.mp3',
      ),
    );
    expect(r.bytesOf(1), r.bytes.first);
    expect(SurahRecitation.fileName(114), '114.mp3');
  });

  test('الترتيب: المرتل أولاً ثم المجود ثم المعلم', () {
    final order = reciters.map((r) => recitationStyles.indexOf(r.style));
    expect(order.toList(), [...order]..sort());
    expect(reciters.first.id, 'minshawi_murattal');
  });

  group('توقيت الآيات', () {
    // بسملة حتى ٤٨٥٢، ثم ٣ آيات، ونهاية الأخيرة ٣٠٠٠٠.
    const timings = AyahTimings([4852, 12792, 20000, 30000]);

    test('الآية عند موضع التشغيل', () {
      expect(timings.ayahCount, 3);
      expect(timings.ayahAt(0), 0); // الاستعاذة/البسملة
      expect(timings.ayahAt(4851), 0);
      expect(timings.ayahAt(4852), 1);
      expect(timings.ayahAt(12791), 1);
      expect(timings.ayahAt(12792), 2);
      expect(timings.ayahAt(25000), 3);
      expect(timings.ayahAt(999999), 3); // بعد النهاية تبقى الأخيرة
    });

    test('بداية كل آية', () {
      expect(timings.startOf(1), 4852);
      expect(timings.startOf(3), 20000);
      expect(timings.startOf(9), 20000); // خارج المدى ← الأخيرة
    });

    test('الملف المخزَّن فروق متتالية تُجمع عند القراءة', () {
      final library = RecitationLibrary.parse(
        File('assets/audio/recitations.json').readAsStringSync(),
        '{"timings":{"minshawi_murattal":[[4852,7940,7208,10000]]}}',
      );
      expect(library.isTimed('minshawi_murattal'), isTrue);
      expect(library.isTimed('muaiqly_murattal'), isFalse);
      expect(library.timings('minshawi_murattal', 1)!.points, [
        4852,
        12792,
        20000,
        30000,
      ]);
      expect(library.timed.map((r) => r.id), ['minshawi_murattal']);
      // سورة مخزّنة فارغة = بلا توقيت (تُتلى دون تظليل).
      expect(library.timings('minshawi_murattal', 2), isNull);
      expect(library.untimed, hasLength(56));
    });
  });

  group('روايات أخرى ومجموعات', () {
    final raw = File('assets/audio/recitations.json').readAsStringSync();

    test('رواية ورش: مسارها في مجلد ورش ولا تُعدّ حفصاً', () {
      final warsh = reciters.where((r) => !r.isHafs).toList();
      expect(warsh, hasLength(10));
      for (final r in warsh) {
        expect(r.rewaya, contains('ورش'));
        expect(r.path, startsWith('ورش/'));
      }
      // المسار العربي يُرمَّز في الرابط.
      expect(
        warsh.first.urlFor(1).toString(),
        contains('/${Uri.encodeComponent('ورش')}/${warsh.first.id}/001.mp3'),
      );
    });

    test('ورش لا يدخل المصحف ولو وُجد له توقيت', () {
      final warsh = reciters.firstWhere((r) => !r.isHafs);
      final library = RecitationLibrary.parse(
        raw,
        '{"timings":{"${warsh.id}":[[0,1000,1000]]}}',
      );
      expect(library.isTimed(warsh.id), isFalse);
    });

    test('التلاوات النادرة والروايات المتواترة بعناوين نظيفة', () {
      final collections = parseCollections(raw);
      final rare = collections.where((c) => c.group == rareGroup).toList();
      final mutawatir = collections
          .where((c) => c.group == mutawatirGroup)
          .toList();
      expect(rare, hasLength(27));
      expect(mutawatir, hasLength(1));
      expect(mutawatir.single.items, hasLength(31));
      for (final c in collections) {
        expect(c.items, isNotEmpty, reason: c.id);
        for (final item in c.items) {
          expect(item.bytes, greaterThan(0));
          expect(item.title.trim(), isNotEmpty);
          expect(item.title, isNot(contains('HD')));
        }
      }
      final first = rare.first.items.first;
      expect(
        rare.first.urlFor(first).toString(),
        contains(Uri.encodeComponent('تلاوات')),
      );
    });
  });
}
