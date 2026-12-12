import 'dart:math' as math;
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/prefs/shared_preferences_provider.dart';
import '../../adhkar/domain/adhkar_models.dart';
import '../../quran/presentation/quran_providers.dart' show contentDbProvider;
import '../domain/haramain_data.dart';
import '../domain/haramain_official.dart';

/// بيانات الحرمين المدمجة (من OpenStreetMap — انظر tools/content_builder/haramain_osm.py).
final haramainDataProvider = FutureProvider<HaramainData>((ref) async {
  final raw = await rootBundle.loadString('assets/haramain/haramain.json');
  return HaramainData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
});

/// الحرم المختار في الشاشة (makkah / madinah).
class SelectedHaramNotifier extends Notifier<String> {
  @override
  String build() => 'makkah';

  void select(String key) => state = key;
}

final selectedHaramProvider = NotifierProvider<SelectedHaramNotifier, String>(
  SelectedHaramNotifier.new,
);

/// قراءة موقع واحدة مع دقتها.
class PositionFix {
  const PositionFix(this.point, this.accuracy, {this.calibrated = false});
  final GeoPoint point;
  final double accuracy;

  /// مصحَّح بباب اختاره المستخدم («أنا عند هذا الباب»).
  final bool calibrated;
}

/// حالة الموقع الحي.
sealed class LivePosition {
  const LivePosition();
}

class PositionWaiting extends LivePosition {
  const PositionWaiting();
}

class PositionDenied extends LivePosition {
  const PositionDenied();
}

class PositionUnavailable extends LivePosition {
  const PositionUnavailable();
}

class PositionReady extends LivePosition {
  const PositionReady(this.fix);
  final PositionFix fix;
}

/// مصدر الموقع — يُستبدل في الاختبارات.
final positionSourceProvider = Provider<Stream<PositionFix> Function()>(
  (ref) => _devicePositions,
);

Stream<PositionFix> _devicePositions() async* {
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    throw const _PermissionDenied();
  }
  yield* Geolocator.getPositionStream(
    locationSettings: const LocationSettings(accuracy: LocationAccuracy.best),
  ).map((p) => PositionFix(GeoPoint(p.latitude, p.longitude), p.accuracy));
}

class _PermissionDenied implements Exception {
  const _PermissionDenied();
}

/// الموقع الحي — يعمل ما دامت شاشة من شاشات القسم مفتوحة، ولا يغادر الجهاز.
final livePositionProvider =
    NotifierProvider.autoDispose<LivePositionNotifier, LivePosition>(
      LivePositionNotifier.new,
    );

class LivePositionNotifier extends Notifier<LivePosition> {
  StreamSubscription<PositionFix>? _sub;

  /// آخر قراءة بعد التنعيم، ووقتها.
  PositionFix? _smooth;
  DateTime? _smoothAt;

  /// تصحيح يدوي: الفرق بين الباب الذي اختاره المستخدم وقراءة GPS حينها.
  /// خطأ GPS حول الحرمين (انعكاس الإشارة عن المباني والمظلات) متقارب في
  /// المكان الواحد، فيُطرح من القراءات التالية فتبقى الحركة صحيحة.
  ({double dLat, double dLon, DateTime at})? _correction;
  static const _correctionLife = Duration(minutes: 10);

  @override
  LivePosition build() {
    ref.onDispose(() => _sub?.cancel());
    _listen();
    return const PositionWaiting();
  }

  void _listen() {
    _sub?.cancel();
    _sub = ref
        .read(positionSourceProvider)()
        .listen(
          (fix) => state = PositionReady(_filter(fix)),
          onError: (Object error) => state = error is _PermissionDenied
              ? const PositionDenied()
              : const PositionUnavailable(),
        );
  }

  void retry() {
    state = const PositionWaiting();
    _listen();
  }

  /// تنعيم القراءات: مرشّح بسيط يزن القراءة الجديدة بدقتها مقابل ما يُتوقع
  /// من حركة المشي منذ القراءة السابقة؛ فالقفزات الكاذبة لا تحرّك النقطة كثيراً.
  PositionFix _filter(PositionFix raw) {
    final now = DateTime.now();
    var fix = raw;
    final c = _correction;
    if (c != null) {
      if (now.difference(c.at) > _correctionLife || raw.accuracy <= 6) {
        _correction = null;
      } else {
        fix = PositionFix(
          GeoPoint(raw.point.lat + c.dLat, raw.point.lon + c.dLon),
          raw.accuracy,
          calibrated: true,
        );
      }
    }
    final last = _smooth;
    final lastAt = _smoothAt;
    _smoothAt = now;
    if (last == null || lastAt == null) return _smooth = fix;
    final dt = now.difference(lastAt).inMilliseconds / 1000.0;
    if (dt > 30) return _smooth = fix;
    // تباين الموضع السابق + أقصى ما يقطعه الماشي (≈ ١٫٥ م/ث).
    final walk = 1.5 * dt;
    final prior = last.accuracy * last.accuracy + walk * walk;
    final measured = math.max(fix.accuracy, 3.0);
    final r = measured * measured;
    final k = prior / (prior + r);
    final point = GeoPoint(
      last.point.lat + k * (fix.point.lat - last.point.lat),
      last.point.lon + k * (fix.point.lon - last.point.lon),
    );
    final accuracy = math.max(math.sqrt(prior * r / (prior + r)), 3.0);
    return _smooth = PositionFix(point, accuracy, calibrated: fix.calibrated);
  }

  /// «أنا عند هذا الباب»: يضع النقطة على الباب ويصحّح القراءات التالية.
  void calibrate(GeoPoint actual) {
    final current = state is PositionReady
        ? (state as PositionReady).fix
        : null;
    // الفرق عن القراءة الخام (قبل أي تصحيح سابق).
    final old = _correction;
    final rawLat = current == null
        ? actual.lat
        : current.point.lat -
              (current.calibrated && old != null ? old.dLat : 0);
    final rawLon = current == null
        ? actual.lon
        : current.point.lon -
              (current.calibrated && old != null ? old.dLon : 0);
    _correction = (
      dLat: actual.lat - rawLat,
      dLon: actual.lon - rawLon,
      at: DateTime.now(),
    );
    final fix = PositionFix(actual, 5, calibrated: true);
    _smooth = fix;
    _smoothAt = DateTime.now();
    state = PositionReady(fix);
  }
}

/// مكان محفوظ («مكان العائلة»، «الفندق»…) — على الجهاز فقط.
class SavedSpot {
  const SavedSpot({
    required this.label,
    required this.point,
    required this.savedAt,
  });

  factory SavedSpot.fromJson(Map<String, dynamic> json) => SavedSpot(
    label: json['label'] as String,
    point: GeoPoint(
      (json['lat'] as num).toDouble(),
      (json['lon'] as num).toDouble(),
    ),
    savedAt: DateTime.fromMillisecondsSinceEpoch(json['at'] as int),
  );

  final String label;
  final GeoPoint point;
  final DateTime savedAt;

  Map<String, dynamic> toJson() => {
    'label': label,
    'lat': point.lat,
    'lon': point.lon,
    'at': savedAt.millisecondsSinceEpoch,
  };
}

const String _spotsKey = 'haramain.saved_spots';
const int kMaxSavedSpots = 10;

class SavedSpotsNotifier extends Notifier<List<SavedSpot>> {
  @override
  List<SavedSpot> build() {
    final raw = ref.watch(sharedPreferencesProvider).getString(_spotsKey);
    if (raw == null) return const [];
    try {
      return [
        for (final e in jsonDecode(raw) as List)
          SavedSpot.fromJson(e as Map<String, dynamic>),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> add(SavedSpot spot) async {
    final next = [spot, ...state].take(kMaxSavedSpots).toList();
    await _save(next);
  }

  Future<void> remove(SavedSpot spot) async {
    await _save([
      for (final s in state)
        if (s.savedAt != spot.savedAt) s,
    ]);
  }

  Future<void> _save(List<SavedSpot> spots) async {
    await ref
        .read(sharedPreferencesProvider)
        .setString(_spotsKey, jsonEncode([for (final s in spots) s.toJson()]));
    state = spots;
  }
}

final savedSpotsProvider =
    NotifierProvider<SavedSpotsNotifier, List<SavedSpot>>(
      SavedSpotsNotifier.new,
    );

/// أذكار موضع من مواضع المناسك من «حصن المسلم» المعتمد في التطبيق
/// (hisn-119 الحجر الأسود، hisn-120 بين الركنين، hisn-121 الصفا والمروة).
final riteAdhkarProvider = FutureProvider.family<List<Dhikr>, String>((
  ref,
  slug,
) async {
  final content = await ref.watch(contentDbProvider.future);
  return content.db
      .select(
        'SELECT d.* FROM dhikr d JOIN dhikr_category c ON c.id = d.category_id '
        'WHERE c.slug = ? ORDER BY d.id',
        [slug],
      )
      .map((row) => Dhikr.fromRow(row))
      .toList(growable: false);
});

/// مواضع الأذكار في المناسك.
abstract final class RiteAdhkar {
  static const blackStone = 'hisn-119';
  static const yemeniToBlackStone = 'hisn-120';
  static const safaMarwa = 'hisn-121';

  /// أذكار عامة من «حصن المسلم» تُعرض في بقية الطواف والسعي.
  static const generalTasbih = 'hisn-133';
  static const generalIstighfar = 'hisn-132';
}

/// خرائط الأدوار والنقاط الرسمية (assets/haramain/official.json) — تُفك في عزل.
final officialHaramainProvider = FutureProvider<Map<String, OfficialHaram>>((
  ref,
) async {
  final data = await ref.watch(haramainDataProvider.future);
  final raw = await rootBundle.loadString('assets/haramain/official.json');
  final centers = {for (final e in data.mosques.entries) e.key: e.value.center};
  return compute(_decodeOfficial, (raw, centers));
});

Map<String, OfficialHaram> _decodeOfficial(
  (String, Map<String, GeoPoint>) args,
) => decodeOfficial(jsonDecode(args.$1) as Map<String, dynamic>, args.$2);

/// الدور المعروض على الخريطة لكل حرم.
class SelectedFloorNotifier extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => const {};

  void select(String haram, String floor) => state = {...state, haram: floor};
}

final selectedFloorProvider =
    NotifierProvider<SelectedFloorNotifier, Map<String, String>>(
      SelectedFloorNotifier.new,
    );

/// أبواب الحرم: من الخريطة الرسمية إن توفرت، وإلا من OpenStreetMap.
final haramGatesProvider = Provider.family<List<HaramGate>, String>((ref, key) {
  final official = ref.watch(officialHaramainProvider).value?[key];
  final osm = ref.watch(haramainDataProvider).value?.mosques[key]?.gates;
  if (official == null) return osm ?? const [];
  final gates = <HaramGate>[
    for (final p in official.pois)
      if (p.isGate)
        HaramGate(
          position: p.position,
          number: p.number,
          nameAr: p.names['ar'],
          nameEn: p.names['en'],
          plaza: p.category == PoiCategory.outerGates,
          names: p.names,
        ),
  ];
  int num(HaramGate g) => int.tryParse(g.number ?? '') ?? 9999;
  gates.sort((a, b) {
    if (a.plaza != b.plaza) return a.plaza ? 1 : -1;
    return num(a).compareTo(num(b));
  });
  return gates;
});

/// official.json كما هو (للخريطة ثلاثية الأبعاد التي تفك الترميز بنفسها).
final officialRawProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final raw = await rootBundle.loadString('assets/haramain/official.json');
  return compute(_decodeRaw, raw);
});

Map<String, dynamic> _decodeRaw(String raw) =>
    jsonDecode(raw) as Map<String, dynamic>;
