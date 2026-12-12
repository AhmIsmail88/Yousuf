import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:yousuf/features/haramain/domain/haramain_data.dart';
import 'package:yousuf/features/haramain/domain/haramain_official.dart';
import 'package:yousuf/features/haramain/domain/rite_trackers.dart';

/// نقطة على بُعد [radius] متر من [center] بزاوية رياضية [angle].
GeoPoint around(GeoPoint center, double radius, double angle) {
  final cosLat = math.cos(center.lat * math.pi / 180);
  return GeoPoint(
    center.lat + radius * math.sin(angle) / 110574.0,
    center.lon + radius * math.cos(angle) / (111320.0 * cosLat),
  );
}

void main() {
  final data = HaramainData.fromJson(
    jsonDecode(File('assets/haramain/haramain.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  final makkah = data.makkah!;

  test('بيانات الحرمين: الأبواب والكعبة والمسعى موجودة', () {
    expect(makkah.gates.length, greaterThan(100));
    expect(data.madinah!.gates.length, greaterThan(40));
    expect(makkah.hasTawaf, isTrue);
    expect(makkah.hasSai, isTrue);
    final fath = makkah.gates.firstWhere((g) => g.number == '79');
    expect(fath.arabicName, contains('الملك فھد'));
    // الحجر الأسود ملاصق للكعبة.
    expect(
      distanceMeters(makkah.blackStone!, centroid(makkah.kaaba)),
      lessThan(12),
    );
    // الصفا والمروة بينهما نحو ٤٠٠ م.
    final masa = distanceMeters(makkah.safa!, makkah.marwa!);
    expect(masa, inInclusiveRange(300, 500));
  });

  test('الركن اليماني آخر الأركان قبل الحجر الأسود', () {
    final g = TawafGeometry.of(makkah);
    expect(g.yemeniFraction, inInclusiveRange(0.6, 0.9));
    expect(
      g.fractionAt(around(g.center, 30, g.startAngle + 0.01)),
      lessThan(0.01),
    );
  });

  test('سبعة أشواط عكس عقارب الساعة تُعدّ سبعة بالضبط', () {
    final g = TawafGeometry.of(makkah);
    final counter = TawafCounter(g);
    final rnd = math.Random(1);
    var completed = 0;
    // يبدأ قبيل الخط بقليل، ويدور ٧ دورات وربعاً بخطوات ١٠° مع تذبذب.
    for (var deg = -5.0; deg <= 7 * 360 + 90; deg += 10) {
      final jitter = (rnd.nextDouble() - 0.5) * 3;
      final p = around(
        g.center,
        35 + jitter,
        g.startAngle + deg * math.pi / 180,
      );
      if (counter.update(p, 8)) completed++;
    }
    expect(counter.laps, 7);
    expect(completed, 7);
    expect(counter.done, isTrue);
  });

  test('التذبذب عند الخط والقراءات الضعيفة لا تزيد العدّ', () {
    final g = TawafGeometry.of(makkah);
    final counter = TawafCounter(g);
    for (var i = 0; i < 50; i++) {
      final deg = i.isEven ? -4.0 : 4.0;
      counter.update(
        around(g.center, 30, g.startAngle + deg * math.pi / 180),
        8,
      );
    }
    expect(counter.laps, 0);
    // قراءة ضعيفة جداً بعيدة تُهمل.
    counter.update(around(g.center, 30, g.startAngle + math.pi), 80);
    expect(counter.laps, 0);
  });

  test('التصحيح اليدوي يضيف وينقص ضمن ٠–٧', () {
    final counter = TawafCounter(TawafGeometry.of(makkah));
    counter.adjust(-1);
    expect(counter.laps, 0);
    for (var i = 0; i < 9; i++) {
      counter.adjust(1);
    }
    expect(counter.laps, 7);
    counter.adjust(-1);
    expect(counter.laps, 6);
  });

  test('السعي: سبعة أشواط تنتهي عند المروة', () {
    final sai = SaiCounter(safa: makkah.safa!, marwa: makkah.marwa!);
    GeoPoint at(double s) => GeoPoint(
      makkah.safa!.lat + (makkah.marwa!.lat - makkah.safa!.lat) * s,
      makkah.safa!.lon + (makkah.marwa!.lon - makkah.safa!.lon) * s,
    );
    expect(sai.positionOf(at(0)), closeTo(0, 0.001));
    expect(sai.positionOf(at(1)), closeTo(1, 0.001));
    var forward = true;
    for (var lap = 0; lap < 7; lap++) {
      for (var i = 0; i <= 20; i++) {
        sai.update(at(forward ? i / 20 : 1 - i / 20), 10);
      }
      forward = !forward;
    }
    expect(sai.laps, 7);
    expect(sai.done, isTrue);
  });

  test('السعي: التردد في منتصف المسعى لا يُحسب', () {
    final sai = SaiCounter(safa: makkah.safa!, marwa: makkah.marwa!);
    GeoPoint at(double s) => GeoPoint(
      makkah.safa!.lat + (makkah.marwa!.lat - makkah.safa!.lat) * s,
      makkah.safa!.lon + (makkah.marwa!.lon - makkah.safa!.lon) * s,
    );
    for (var i = 0; i < 30; i++) {
      sai.update(at(0.3 + (i % 5) / 10), 10);
    }
    expect(sai.laps, 0);
    expect(sai.headingToMarwa, isTrue);
  });

  test('أقرب باب والمسافة والاتجاه', () {
    final gate = makkah.gates.firstWhere((g) => g.number == '1');
    final near = GeoPoint(gate.position.lat + 0.00002, gate.position.lon);
    expect(nearestGate(makkah, near)!.number, '1');
    expect(data.near(near)!.key, 'makkah');
    expect(data.near(const GeoPoint(30.0, 31.0)), isNull);
    // الشمال تماماً = ٠°.
    final b = bearingDegrees(
      const GeoPoint(21.0, 39.0),
      const GeoPoint(21.01, 39.0),
    );
    expect(b, closeTo(0, 0.01));
  });

  test('الخريطة الرسمية: الأدوار والأبواب بأسمائها', () {
    final official = decodeOfficial(
      jsonDecode(File('assets/haramain/official.json').readAsStringSync())
          as Map<String, dynamic>,
      {for (final e in data.mosques.entries) e.key: e.value.center},
    );
    final mk = official['makkah']!;
    expect(mk.floors.map((f) => f.key), containsAll(['b1', 'gf', 'f1', 'rf']));
    expect(mk.ground.layers, isNotEmpty);
    final gates = mk.pois.where((p) => p.isGate).toList();
    expect(gates.length, greaterThan(100));
    final umrah = gates.firstWhere((p) => p.names['ar']!.contains('العمرة'));
    expect(umrah.number, '62');
    expect(umrah.name('fr'), 'Porte Omra');
    expect(umrah.name('de'), contains('Umrah'));
    // الأرضي على بُعد مئات الأمتار من المركز لا كيلومترات (الإسقاط صحيح).
    final ring = mk.ground.layers.first.polygons.first.first;
    expect(ring[0].abs(), lessThan(800));
    final md = official['madinah']!;
    expect(md.pois.where((p) => p.isGate).length, greaterThan(100));
  });

  test('مواضع الطواف: الحجر الأسود والركن اليماني وما بينهما', () {
    final g = TawafGeometry.of(makkah);
    GeoPoint at(double fraction, double r) =>
        around(g.center, r, g.startAngle + fraction * 2 * math.pi);
    // الموضع يتبع الزاوية لا البعد: في الصحن (٢٠م) وفي الأدوار (١٢٠م).
    for (final r in [20.0, 120.0]) {
      expect(g.spotAt(at(0.003, r)), TawafSpot.blackStone);
      expect(g.spotAt(at(0.996, r)), TawafSpot.blackStone);
      expect(g.spotAt(at(g.yemeniFraction, r)), TawafSpot.yemeni);
      expect(
        g.spotAt(at((g.yemeniFraction + 1) / 2, r)),
        TawafSpot.yemeniToBlackStone,
      );
      expect(g.spotAt(at(0.3, r)), TawafSpot.lap);
    }
  });
}
