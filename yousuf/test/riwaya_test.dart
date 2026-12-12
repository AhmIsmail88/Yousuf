import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yousuf/features/quran/data/riwaya_store.dart';

void main() {
  test('آيات السورة وأسماؤها وبسملتها من حزمة الرواية', () {
    final m = RiwayaMushaf.fromJson({
      'basmala': 'ب',
      'basmalaOf': {'2': 'ب٢'},
      'surahNames': [
        'سُورَةُ اُ۬لْفَاتِحَةِ',
        'سُورَةُ اُ۬لْبَقَرَةِ',
        'سُورَةُ ءَالِ عِمْرَانَ',
      ],
      'counts': [2, 3, 1],
      'withBasmala': [true, true, false],
      'ayat': ['f1', 'f2', 'b1', 'b2', 'b3', 'a1'],
    });
    expect(m.ayatOf(1), ['f1', 'f2']);
    expect(m.ayatOf(2), ['b1', 'b2', 'b3']);
    expect(m.ayatOf(3), ['a1']);
    expect(m.shortName(3), 'ءَالِ عِمْرَانَ');
    expect(m.basmalaFor(1), 'ب');
    expect(m.basmalaFor(2), 'ب٢');
    expect(m.basmalaFor(3), isNull);
  });

  test('ما حُفظ لورش قبل تعميم الروايات يبقى', () {
    final warsh = Riwaya.byId('warsh')!;
    expect(warsh.lastSurahKey, 'warsh.last_surah');
    expect(warsh.fontFamily, 'QpcWarsh');
    expect(Riwaya.byId('text'), isNull);
  });

  // الحزم خارج git؛ يُفحص ما وُجد منها.
  for (final (id, total) in [
    ('warsh', 6214),
    ('qaloun', 6214),
    ('douri', 6217),
    ('sousi', 6217),
    ('shuba', 6236),
    ('bazzi', 6220),
  ]) {
    final r = Riwaya.byId(id)!;
    const dir = 'tools/content_builder/out/mushaf_qpc';
    test('حزمة $id مطابقة للفهرس وكاملة', () {
      for (final f in r.files) {
        final data = File('$dir/${f.name}').readAsBytesSync();
        expect(data.length, f.bytes);
        expect(sha256.convert(data).toString(), f.sha256);
      }
      final m = RiwayaMushaf.fromJson(
        jsonDecode(
          utf8.decode(
            gzip.decode(File('$dir/${r.pack.name}').readAsBytesSync()),
          ),
        ) as Map<String, dynamic>,
      );
      expect(m.surahNames.length, 114);
      expect(m.counts.reduce((a, b) => a + b), total);
      expect(m.ayat.length, total);
      expect(m.basmalaFor(9), isNull);
    }, skip: !r.files.every((f) => File('$dir/${f.name}').existsSync()));
  }
}
