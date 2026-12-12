import 'dart:math' as math;

/// نقطة جغرافية (خط عرض، خط طول) بالدرجات.
class GeoPoint {
  const GeoPoint(this.lat, this.lon);

  factory GeoPoint.fromJson(List<dynamic> json) =>
      GeoPoint((json[0] as num).toDouble(), (json[1] as num).toDouble());

  final double lat;
  final double lon;

  @override
  String toString() => 'GeoPoint($lat, $lon)';
}

/// متجه محلي بالأمتار (x شرقاً، y شمالاً).
class LocalVector {
  const LocalVector(this.x, this.y);
  final double x;
  final double y;

  double get length => math.sqrt(x * x + y * y);
}

const double _metersPerDegreeLat = 110574.0;
const double _metersPerDegreeLonEquator = 111320.0;

/// إسقاط محلي مسطح حول [origin] — دقيق جداً لمسافات بضع مئات من الأمتار.
LocalVector toLocal(GeoPoint origin, GeoPoint p) {
  final cosLat = math.cos(origin.lat * math.pi / 180);
  return LocalVector(
    (p.lon - origin.lon) * _metersPerDegreeLonEquator * cosLat,
    (p.lat - origin.lat) * _metersPerDegreeLat,
  );
}

/// المسافة بالأمتار (هافرساين).
double distanceMeters(GeoPoint a, GeoPoint b) {
  const r = 6371000.0;
  final dLat = (b.lat - a.lat) * math.pi / 180;
  final dLon = (b.lon - a.lon) * math.pi / 180;
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(a.lat * math.pi / 180) *
          math.cos(b.lat * math.pi / 180) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * r * math.asin(math.min(1, math.sqrt(h.toDouble())));
}

/// الاتجاه من [from] إلى [to] بالدرجات من الشمال الجغرافي (٠–٣٦٠).
double bearingDegrees(GeoPoint from, GeoPoint to) {
  final lat1 = from.lat * math.pi / 180;
  final lat2 = to.lat * math.pi / 180;
  final dLon = (to.lon - from.lon) * math.pi / 180;
  final y = math.sin(dLon) * math.cos(lat2);
  final x =
      math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

GeoPoint centroid(List<GeoPoint> points) {
  // الحلقة المغلقة تكرر أول نقطة في آخرها.
  final ring =
      points.length > 1 &&
          points.first.lat == points.last.lat &&
          points.first.lon == points.last.lon
      ? points.sublist(0, points.length - 1)
      : points;
  var lat = 0.0, lon = 0.0;
  for (final p in ring) {
    lat += p.lat;
    lon += p.lon;
  }
  return GeoPoint(lat / ring.length, lon / ring.length);
}

/// باب من أبواب الحرمين كما في OpenStreetMap.
class HaramGate {
  const HaramGate({
    required this.position,
    this.number,
    this.nameAr,
    this.nameEn,
    this.plaza = false,
    this.levels = const [],
    this.names = const {},
  });

  factory HaramGate.fromJson(Map<String, dynamic> json) => HaramGate(
    position: GeoPoint(
      (json['lat'] as num).toDouble(),
      (json['lon'] as num).toDouble(),
    ),
    number: json['number'] as String?,
    nameAr: json['name_ar'] as String?,
    nameEn: json['name_en'] as String?,
    plaza: json['kind'] == 'plaza',
    levels: [for (final l in json['levels'] as List? ?? const []) '$l'],
  );

  final GeoPoint position;

  /// رقم الباب («79»، أو «7,8,9» لمجموعة أبواب).
  final String? number;
  final String? nameAr;
  final String? nameEn;

  /// بوابة ساحة خارجية (المسجد النبوي ٣٠١…) لا باب المبنى.
  final bool plaza;
  final List<String> levels;

  /// الأسماء الرسمية بلغات الهيئة (ar، en، ur، fr، tr) إن وُجدت.
  final Map<String, String> names;

  static final _arabicLetters = RegExp(r'[؀-ۿ]');

  /// الاسم العربي إن كان مكتوباً بالعربية فعلاً.
  String? get arabicName =>
      nameAr != null && _arabicLetters.hasMatch(nameAr!) ? nameAr : null;

  /// الاسم الإنجليزي (أو الاسم المسجّل بحروف لاتينية).
  String? get englishName =>
      nameEn ??
      (nameAr != null && !_arabicLetters.hasMatch(nameAr!) ? nameAr : null);

  /// نص البحث: الرقم والأسماء.
  String get searchText =>
      '${number ?? ''} ${nameAr ?? ''} ${nameEn ?? ''} ${names.values.join(' ')}'
          .toLowerCase();
}

/// أحد الحرمين ببياناته.
class HaramMosque {
  const HaramMosque({
    required this.key,
    required this.nameAr,
    required this.nameEn,
    required this.center,
    required this.gates,
    required this.outline,
    this.kaaba = const [],
    this.blackStone,
    this.safa,
    this.marwa,
    this.masa = const [],
    this.hijr = const [],
  });

  factory HaramMosque.fromJson(String key, Map<String, dynamic> json) {
    List<GeoPoint> line(String k) => [
      for (final p in json[k] as List? ?? const [])
        GeoPoint.fromJson(p as List),
    ];
    GeoPoint? point(String k) =>
        json[k] == null ? null : GeoPoint.fromJson(json[k] as List);
    return HaramMosque(
      key: key,
      nameAr: json['name_ar'] as String,
      nameEn: json['name_en'] as String,
      center: GeoPoint.fromJson(json['center'] as List),
      gates: [
        for (final g in json['gates'] as List)
          HaramGate.fromJson(g as Map<String, dynamic>),
      ],
      outline: [
        for (final ring in json['outline'] as List? ?? const [])
          [for (final p in ring as List) GeoPoint.fromJson(p as List)],
      ],
      kaaba: line('kaaba'),
      blackStone: point('black_stone'),
      safa: point('safa'),
      marwa: point('marwa'),
      masa: line('masa'),
      hijr: line('hijr'),
    );
  }

  final String key;
  final String nameAr;
  final String nameEn;
  final GeoPoint center;
  final List<HaramGate> gates;
  final List<List<GeoPoint>> outline;
  final List<GeoPoint> kaaba;
  final GeoPoint? blackStone;
  final GeoPoint? safa;
  final GeoPoint? marwa;
  final List<GeoPoint> masa;
  final List<GeoPoint> hijr;

  bool get hasTawaf => kaaba.length >= 4 && blackStone != null;
  bool get hasSai => safa != null && marwa != null;
}

/// الملف كاملاً: assets/haramain/haramain.json.
class HaramainData {
  const HaramainData({required this.source, required this.mosques});

  factory HaramainData.fromJson(Map<String, dynamic> json) {
    final mosques = json['mosques'] as Map<String, dynamic>;
    return HaramainData(
      source: json['source'] as String? ?? '',
      mosques: {
        for (final e in mosques.entries)
          e.key: HaramMosque.fromJson(e.key, e.value as Map<String, dynamic>),
      },
    );
  }

  final String source;
  final Map<String, HaramMosque> mosques;

  HaramMosque? get makkah => mosques['makkah'];
  HaramMosque? get madinah => mosques['madinah'];

  /// الحرم الأقرب إلى [p] إن كان المستخدم على بُعد ٣ كم أو أقل.
  HaramMosque? near(GeoPoint p, {double withinMeters = 3000}) {
    HaramMosque? best;
    var bestDistance = withinMeters;
    for (final m in mosques.values) {
      final d = distanceMeters(p, m.center);
      if (d <= bestDistance) {
        best = m;
        bestDistance = d;
      }
    }
    return best;
  }
}

/// أقرب باب إلى [p] (بوابات الساحات تُستبعد إن وُجد باب مبنى).
HaramGate? nearestGate(HaramMosque mosque, GeoPoint p) {
  HaramGate? best;
  var bestDistance = double.infinity;
  for (final g in mosque.gates) {
    if (g.plaza) continue;
    final d = distanceMeters(p, g.position);
    if (d < bestDistance) {
      best = g;
      bestDistance = d;
    }
  }
  return best;
}
