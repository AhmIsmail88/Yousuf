import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yousuf/features/quran/presentation/mushaf_frames_printed.dart';
import 'package:yousuf/features/quran/presentation/mushaf_style.dart';

void main() {
  const printed = [
    MushafFrameStyle.printMadinah,
    MushafFrameStyle.printOman,
    MushafFrameStyle.printQatar,
    MushafFrameStyle.printShamarly,
  ];

  test('صور الإطارات موجودة والأطر القديمة لم تتأثر', () {
    expect(Directory('assets/mushaf_frames').listSync(), hasLength(5));
    for (final s in MushafFrameStyle.values) {
      expect(PrintedFrames.handles(s), printed.contains(s), reason: s.id);
    }
    // المعرّفات محفوظة في إعدادات المستخدمين.
    expect(MushafFrameStyle.fromId('madinah'), MushafFrameStyle.madinah);
    expect(MushafFrameStyle.fromId('محذوف'), MushafFrameStyle.ornate);
  });

  testWidgets('يُرسم كصفحة وكمعاينة مصغّرة بلا أخطاء', (tester) async {
    for (final s in printed) {
      for (final size in const [Size(360, 700), Size(70, 90)]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox.fromSize(
                size: size,
                child: MushafPageFrame(
                  style: s,
                  paper: Colors.white,
                  padding: const EdgeInsets.all(2),
                  title: 'البقرة',
                  pageLabel: '٢',
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '${s.id} $size');
      }
    }
  });
}
