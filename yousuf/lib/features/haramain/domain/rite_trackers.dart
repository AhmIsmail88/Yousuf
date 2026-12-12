import 'dart:math' as math;

import 'haramain_data.dart';

/// أسوأ دقة GPS تُقبل للعدّ الآلي (بالأمتار) — ما فوقها يُتجاهل.
const double kRiteMaxAccuracyMeters = 30;

/// عدد الأشواط في الطواف والسعي.
const int kRiteLaps = 7;

/// هندسة الطواف المستخرجة من مضلع الكعبة وموضع الحجر الأسود.
///
/// الزوايا رياضية في الإسقاط المحلي (عكس عقارب الساعة موجب) — والطواف يجعل
/// الكعبة عن يسار الطائف، أي يدور عكس عقارب الساعة إذا نُظر من أعلى، فتزداد
/// الزاوية مع التقدّم.
class TawafGeometry {
  const TawafGeometry({
    required this.center,
    required this.startAngle,
    required this.yemeniFraction,
  });

  factory TawafGeometry.of(HaramMosque mosque) {
    final kaaba = mosque.kaaba;
    final center = centroid(kaaba);
    final blackStone = mosque.blackStone!;
    final start = _angle(center, blackStone);
    // الأركان الأربعة: أبعد رؤوس المضلع عن المركز (باب الكعبة رأس على الجدار).
    final ring = kaaba.length > 1 ? kaaba.sublist(0, kaaba.length - 1) : kaaba;
    final corners = [...ring]
      ..sort(
        (a, b) =>
            toLocal(center, b).length.compareTo(toLocal(center, a).length),
      );
    final four = corners.take(4).toList();
    // الركن اليماني آخر الأركان قبل العودة إلى الحجر الأسود.
    var yemeni = 0.0;
    for (final c in four) {
      final f = lapFraction(_angle(center, c), start);
      if (f < 0.97 && f > yemeni) yemeni = f;
    }
    return TawafGeometry(
      center: center,
      startAngle: start,
      yemeniFraction: yemeni,
    );
  }

  final GeoPoint center;

  /// زاوية خط الحجر الأسود حول مركز الكعبة (راديان).
  final double startAngle;

  /// موضع الركن اليماني من الشوط (٠–١).
  final double yemeniFraction;

  /// موضع [p] من الشوط: ٠ عند خط الحجر الأسود ويزداد مع التقدّم.
  double fractionAt(GeoPoint p) => lapFraction(_angle(center, p), startAngle);

  /// هل [p] بين الركن اليماني والحجر الأسود؟
  bool betweenYemeniAndBlackStone(GeoPoint p) =>
      fractionAt(p) >= yemeniFraction;
}

double _angle(GeoPoint center, GeoPoint p) {
  final v = toLocal(center, p);
  return math.atan2(v.y, v.x);
}

/// كسر الشوط (٠–١) لزاوية [angle] بالنسبة لزاوية البداية.
double lapFraction(double angle, double start) {
  const full = 2 * math.pi;
  return ((angle - start) % full + full) % full / full;
}

/// عدّاد الطواف الآلي من قراءات الموقع، مع تصحيح يدوي.
///
/// يُجمع الدوران حول الكعبة تراكمياً؛ يكتمل الشوط كلما تجاوز المجموع عدداً
/// صحيحاً من الدورات بدءاً من خط الحجر الأسود. القفزات الكبيرة (تذبذب GPS)
/// والقراءات الضعيفة تُهمل، وما يحسبه الجهاز لا ينقص أبداً.
class TawafCounter {
  TawafCounter(this.geometry);

  final TawafGeometry geometry;

  double? _lastAngle;
  double _turns = 0;
  int _autoLaps = 0;
  int _manual = 0;

  /// الأشواط المكتملة (٠–٧).
  int get laps => (_autoLaps + _manual).clamp(0, kRiteLaps);

  bool get done => laps >= kRiteLaps;

  /// هل بدأ العدّ الآلي (وصلت قراءة صالحة)؟
  bool get tracking => _lastAngle != null;

  /// يغذّي قراءة موقع. يعيد true إن اكتمل شوط جديد.
  bool update(GeoPoint p, double accuracyMeters) {
    if (accuracyMeters > kRiteMaxAccuracyMeters) return false;
    final v = toLocal(geometry.center, p);
    // داخل الكعبة أو ملاصق لمركزها: الزاوية بلا معنى.
    if (v.length < 6) return false;
    final angle = math.atan2(v.y, v.x);
    final last = _lastAngle;
    if (last == null) {
      _lastAngle = angle;
      final f = lapFraction(angle, geometry.startAngle);
      // بدأ قبيل الخط بقليل: لا يُحسب عبوره الأول شوطاً.
      _turns = f > 0.75 ? f - 1 : f;
      return false;
    }
    var delta = angle - last;
    while (delta > math.pi) {
      delta -= 2 * math.pi;
    }
    while (delta <= -math.pi) {
      delta += 2 * math.pi;
    }
    _lastAngle = angle;
    // أكثر من ربع دورة بين قراءتين متتاليتين = تذبذب لا حركة.
    if (delta.abs() > math.pi / 2) return false;
    _turns += delta / (2 * math.pi);
    final completed = _turns.floor().clamp(0, kRiteLaps);
    if (completed > _autoLaps) {
      final before = laps;
      _autoLaps = completed;
      return laps > before;
    }
    return false;
  }

  /// تصحيح يدوي (+١ أو -١).
  void adjust(int delta) {
    final target = (laps + delta).clamp(0, kRiteLaps);
    _manual += target - laps;
  }

  void reset() {
    _lastAngle = null;
    _turns = 0;
    _autoLaps = 0;
    _manual = 0;
  }
}

/// عدّاد السعي: الشوط من الصفا إلى المروة، والعودة شوط ثانٍ.
class SaiCounter {
  SaiCounter({required this.safa, required this.marwa});

  final GeoPoint safa;
  final GeoPoint marwa;

  /// نهاية المسعى المطلوب بلوغها لإكمال الشوط التالي.
  bool _towardMarwa = true;
  int _autoLaps = 0;
  int _manual = 0;

  /// طرفا المسعى: ما دون هذا الكسر من أي طرف يُعدّ وصولاً إليه.
  static const double endZone = 0.1;

  int get laps => (_autoLaps + _manual).clamp(0, kRiteLaps);

  bool get done => laps >= kRiteLaps;

  /// الوجهة الحالية: المروة في الأشواط الفردية.
  bool get headingToMarwa => laps.isEven;

  /// موضع [p] على المسعى: ٠ عند الصفا و١ عند المروة.
  double positionOf(GeoPoint p) {
    final end = toLocal(safa, marwa);
    final v = toLocal(safa, p);
    final len2 = end.x * end.x + end.y * end.y;
    if (len2 == 0) return 0;
    return ((v.x * end.x + v.y * end.y) / len2).clamp(-0.5, 1.5);
  }

  /// هل [p] عند الصفا أو المروة؟
  bool atEnd(GeoPoint p) {
    final s = positionOf(p);
    return s <= endZone || s >= 1 - endZone;
  }

  bool update(GeoPoint p, double accuracyMeters) {
    if (accuracyMeters > kRiteMaxAccuracyMeters || done) return false;
    final s = positionOf(p);
    final arrived = _towardMarwa ? s >= 1 - endZone : s <= endZone;
    if (!arrived) return false;
    _towardMarwa = !_towardMarwa;
    final before = laps;
    _autoLaps = math.min(kRiteLaps, _autoLaps + 1);
    return laps > before;
  }

  void adjust(int delta) {
    final target = (laps + delta).clamp(0, kRiteLaps);
    _manual += target - laps;
    // الوجهة تتبع العدد المعروض.
    _towardMarwa = laps.isEven;
  }

  void reset() {
    _towardMarwa = true;
    _autoLaps = 0;
    _manual = 0;
  }
}

/// موضع الطائف من الشوط.
enum TawafSpot {
  /// محاذاة الحجر الأسود (بداية الشوط ونهايته).
  blackStone,

  /// بلغ الركن اليماني.
  yemeni,

  /// بين الركن اليماني والحجر الأسود.
  yemeniToBlackStone,

  /// بقية الشوط.
  lap,
}

/// نصف عرض نافذة «المحاذاة» من الشوط (٠٫٠١٢ ≈ ٤° حول الكعبة؛ لا يتعلق بالبُعد عنها).
const double kTawafSpotWindow = 0.012;

extension TawafSpotOf on TawafGeometry {
  /// موضع [p]: الزاوية حول الكعبة وحدها تحدده، فيصح في الصحن والأدوار.
  TawafSpot spotAt(GeoPoint p) {
    final f = fractionAt(p);
    if (f <= kTawafSpotWindow || f >= 1 - kTawafSpotWindow) {
      return TawafSpot.blackStone;
    }
    if ((f - yemeniFraction).abs() <= kTawafSpotWindow) return TawafSpot.yemeni;
    if (f > yemeniFraction) return TawafSpot.yemeniToBlackStone;
    return TawafSpot.lap;
  }
}
