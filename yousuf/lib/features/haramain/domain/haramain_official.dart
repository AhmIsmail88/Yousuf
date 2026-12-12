import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'haramain_data.dart';

/// فئات نقاط الخريطة الرسمية (كما في الخريطة التفاعلية للهيئة).
abstract final class PoiCategory {
  static const restrooms = 1;
  static const prayerHalls = 3;
  static const kaaba = 8;
  static const services = 9;
  static const luggage = 10;
  static const gates = 11;
  static const children = 14;
  static const accessibleToilets = 16;
  static const escalators = 26;
  static const outerGates = 28;
  static const health = 30;
  static const disabledPrayer = 35;
  static const carts = 36;
  static const landmarks = 41;
  static const rawdah = 43;
  static const baqi = 44;
  static const wheelchairs = 80;
}

/// نقطة من الخريطة الرسمية (باب، دورة مياه، مركز صحي…) بأسمائها الرسمية.
class HaramPoi {
  const HaramPoi({
    required this.category,
    required this.position,
    required this.names,
  });

  /// [فئة، lat، lon، ar، en، ur؟، fr؟، tr؟]
  factory HaramPoi.fromJson(List<dynamic> row) {
    const langs = ['ar', 'en', 'ur', 'fr', 'tr'];
    final names = <String, String>{};
    for (var i = 0; i < langs.length && 3 + i < row.length; i++) {
      final v = (row[3 + i] as String).trim();
      if (v.isNotEmpty) names[langs[i]] = v;
    }
    return HaramPoi(
      category: row[0] as int,
      position: GeoPoint(
        (row[1] as num).toDouble(),
        (row[2] as num).toDouble(),
      ),
      names: names,
    );
  }

  final int category;
  final GeoPoint position;
  final Map<String, String> names;

  static final _arabic = RegExp(r'[؀-ۿ]');

  /// الاسم بلغة الواجهة (الألمانية وغيرها: الإنجليزي).
  String name(String language) {
    final n = names[language];
    if (n != null &&
        (language == 'ar' || language == 'ur' || !_arabic.hasMatch(n))) {
      return n;
    }
    return names['en'] != null && !_arabic.hasMatch(names['en']!)
        ? names['en']!
        : names['ar'] ?? names.values.first;
  }

  bool get isGate =>
      category == PoiCategory.gates || category == PoiCategory.outerGates;

  /// رقم الباب الأول في الاسم العربي ثم الإنجليزي.
  String? get number {
    for (final n in [names['ar'], names['en']]) {
      final m = RegExp(r'\d+').firstMatch(n ?? '');
      if (m != null) return m.group(0);
    }
    return null;
  }

  String get searchText => names.values.join(' ').toLowerCase();
}

/// طبقة مضلعات بلون واحد (أرضية، أعمدة، مصليات…).
class FloorLayer {
  const FloorLayer({
    required this.color,
    required this.height,
    required this.polygons,
    Color? extrusion,
  }) : extrusion = extrusion ?? color;

  final Color color;

  /// لون جوانب المجسّم (الارتفاع) كما في الخريطة الرسمية.
  final Color extrusion;
  final double height;

  /// كل مضلع حلقات، وكل حلقة إحداثيات محلية بالأمتار متتالية (x شرقاً، y شمالاً).
  final List<List<Float32List>> polygons;
}

/// دور من أدوار المسجد بخريطته.
class HaramFloor {
  const HaramFloor({
    required this.key,
    required this.nameAr,
    required this.nameEn,
    required this.level,
    required this.layers,
    this.lines = const [],
  });

  final String key;
  final String nameAr;
  final String nameEn;
  final double level;
  final List<FloorLayer> layers;

  /// خطوط الدور (صفوف وممرات): (اللون، السُّمك بالبكسل، الخطوط بالأمتار).
  final List<(Color, double, List<Float32List>)> lines;

  bool get isGround => key == 'gf';
}

/// بيانات الخريطة الرسمية لحرم واحد.
class OfficialHaram {
  const OfficialHaram({required this.floors, required this.pois});

  final List<HaramFloor> floors;
  final List<HaramPoi> pois;

  List<HaramFloor> get floorsByLevel =>
      [...floors]..sort((a, b) => b.level.compareTo(a.level));

  HaramFloor get ground =>
      floors.firstWhere((f) => f.isGround, orElse: () => floors.first);
}

Color _hex(String hex) {
  final h = hex.replaceFirst('#', '');
  return Color(int.parse(h.length == 6 ? 'ff$h' : h, radix: 16));
}

/// يفك assets/haramain/official.json. الإحداثيات أعداد صحيحة تفاضلية بوحدة
/// ١/scale درجة حول مركز [center] لكل حرم؛ تُحوَّل هنا إلى أمتار محلية.
Map<String, OfficialHaram> decodeOfficial(
  Map<String, dynamic> json,
  Map<String, GeoPoint> centers,
) {
  final scale = (json['scale'] as num).toDouble();
  final out = <String, OfficialHaram>{};
  final mosques = json['mosques'] as Map<String, dynamic>;
  for (final entry in mosques.entries) {
    final m = entry.value as Map<String, dynamic>;
    final origin = m['origin'] as List;
    final originPoint = GeoPoint(
      (origin[0] as num) / scale,
      (origin[1] as num) / scale,
    );
    // مركز الرسم: مركز الحرم في بيانات OpenStreetMap (لتتطابق الطبقتان).
    final center = centers[entry.key] ?? originPoint;
    final shift = toLocal(center, originPoint);
    final mx = 111320.0 * _cos(center.lat);
    const my = 110574.0;
    Float32List decodeRing(List ints) {
      final pts = Float32List(ints.length);
      var x = 0, y = 0;
      for (var i = 0; i + 1 < ints.length; i += 2) {
        x += ints[i] as int;
        y += ints[i + 1] as int;
        pts[i] = (x / scale * mx + shift.x);
        pts[i + 1] = (y / scale * my + shift.y);
      }
      return pts;
    }

    final floors = <HaramFloor>[];
    for (final f in m['floors'] as List) {
      final fm = f as Map<String, dynamic>;
      final layers = <FloorLayer>[];
      for (final l in fm['layers'] as List) {
        final lm = l as Map<String, dynamic>;
        final polys = <List<Float32List>>[];
        for (final poly in lm['p'] as List) {
          final rings = <Float32List>[];
          for (final ring in poly as List) {
            rings.add(decodeRing(ring as List));
          }
          polys.add(rings);
        }
        layers.add(
          FloorLayer(
            color: _hex(lm['c'] as String),
            extrusion: lm['e'] == null ? null : _hex(lm['e'] as String),
            height: (lm['h'] as num).toDouble(),
            polygons: polys,
          ),
        );
      }
      final lines = <(Color, double, List<Float32List>)>[];
      for (final l in fm['lines'] as List? ?? const []) {
        final lm = l as Map<String, dynamic>;
        lines.add((
          _hex(lm['c'] as String),
          (lm['w'] as num).toDouble(),
          [for (final line in lm['l'] as List) decodeRing(line as List)],
        ));
      }
      floors.add(
        HaramFloor(
          lines: lines,
          key: fm['key'] as String,
          nameAr: fm['ar'] as String,
          nameEn: fm['en'] as String,
          level: (fm['level'] as num).toDouble(),
          layers: layers,
        ),
      );
    }
    out[entry.key] = OfficialHaram(
      floors: floors,
      pois: [
        for (final p in m['pois'] as List? ?? const [])
          HaramPoi.fromJson(p as List),
      ],
    );
  }
  return out;
}

double _cos(double degrees) => math.cos(degrees * math.pi / 180);
