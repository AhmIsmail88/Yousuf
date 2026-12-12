import 'package:flutter_test/flutter_test.dart';
import 'package:yousuf/features/quran/domain/mushaf_qpc.dart';
import 'package:yousuf/features/quran/presentation/mushaf_reader_screen.dart'
    show surahNameGlyph;

void main() {
  // آيات وهمية: الآية العامة ← (سورة، رقم).
  (int, int) surahOf(int id) => switch (id) {
    1 => (1, 1),
    8 => (2, 1),
    9 => (2, 2),
    290 => (3, 1),
    289 => (2, 286),
    _ => (2, 5),
  };

  QpcMushaf mushaf(List<List<List<QpcToken>>> pages) =>
      QpcMushaf(ayat: const ['بِسۡمِ ٱللَّهِ'], rawPages: pages);

  test('الفاتحة: سطر الترويسة وحده بلا بسملة', () {
    final m = mushaf([
      [
        [],
        [const QpcToken(1, 1)],
      ],
    ]);
    final lines = m.linesOf(1, surahOf);
    expect(lines[0].kind, QpcLineKind.surahBanner);
    expect(lines[0].surahId, 1);
    expect(lines[1].kind, QpcLineKind.text);
  });

  test('بداية سورة: ترويسة ثم بسملة', () {
    final m = mushaf([
      [
        [],
        [],
        [const QpcToken(8, 1), const QpcToken(8, 0)],
      ],
    ]);
    final lines = m.linesOf(1, surahOf);
    expect(lines[0].kind, QpcLineKind.surahBanner);
    expect(lines[0].surahId, 2);
    expect(lines[1].kind, QpcLineKind.basmala);
    expect(lines[2].tokens.last.isEnd, isTrue);
  });

  test('آخر الصفحة: ترويسة السورة التالية', () {
    final m = mushaf([
      [
        [const QpcToken(289, 1)],
        [],
        [],
      ],
    ]);
    final lines = m.linesOf(1, surahOf);
    expect(lines[1].kind, QpcLineKind.surahBanner);
    expect(lines[1].surahId, 3);
    expect(lines[2].kind, QpcLineKind.basmala);
  });

  test('محارف أسماء السور في خط QCF_BSML', () {
    int code(int s) => surahNameGlyph(s)!.codeUnitAt(0);
    expect(code(1), 0x5D);
    expect(code(35), 0x7F);
    expect(code(36), 0xA1);
    expect(code(48), 0xAE); // U+00AD ليس اسماً
    expect(code(56), 0xB6);
    expect(code(57), 0xB8); // U+00B7 ليس اسماً
    expect(code(114), 0xF1);
    expect(surahNameGlyph(0), isNull);
    expect({for (var s = 1; s <= 114; s++) code(s)}.length, 114);
  });
}
