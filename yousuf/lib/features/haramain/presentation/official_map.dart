import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../domain/haramain_data.dart';
import '../domain/haramain_official.dart';
import 'guide_widgets.dart' show HaramMiniMap;
import 'haramain_providers.dart';

/// بكسل لكل متر في عالم الرسم (قبل التكبير).
const double _pxPerMeter = 2.0;

/// ارتفاع المجسّم على الشاشة لكل متر من «height» في بيانات الهيئة.
const double _extrudePerMeter = 2.2;

/// لون الأرضية خارج المباني (قريب من خريطة الهيئة).
const Color _ground = Color(0xFFEDEEEF);

/// أيقونة ولون احتياطيان لكل فئة (حين لا تتوفر أيقونة الهيئة).
(IconData, Color) poiStyle(int category) => switch (category) {
  PoiCategory.gates => (Icons.door_front_door, const Color(0xFF5E7389)),
  PoiCategory.outerGates => (Icons.fence, const Color(0xFF5E7389)),
  PoiCategory.restrooms ||
  PoiCategory.accessibleToilets => (Icons.wc, const Color(0xFF3A6EA5)),
  PoiCategory.prayerHalls ||
  PoiCategory.disabledPrayer => (Icons.mosque, const Color(0xFF8A6D3B)),
  PoiCategory.health => (Icons.local_hospital, const Color(0xFFC0392B)),
  PoiCategory.luggage => (Icons.luggage, const Color(0xFF6D4C41)),
  PoiCategory.children => (Icons.child_care, const Color(0xFFD35400)),
  PoiCategory.wheelchairs ||
  PoiCategory.carts => (Icons.accessible, const Color(0xFF2C3E50)),
  PoiCategory.escalators => (Icons.escalator, const Color(0xFF7F8C8D)),
  PoiCategory.kaaba ||
  PoiCategory.landmarks ||
  PoiCategory.rawdah ||
  PoiCategory.baqi => (Icons.star, const Color(0xFFB8860B)),
  _ => (Icons.info, const Color(0xFF607D8B)),
};

/// أيقونات الفئات الرسمية (`assets/haramain/icons/cat_<id>.png`).
final poiIconsProvider = FutureProvider<Map<int, ui.Image>>((ref) async {
  const ids = [1, 3, 8, 9, 10, 11, 14, 26, 28, 30, 35, 36, 41, 43, 44, 80];
  final out = <int, ui.Image>{};
  for (final id in ids) {
    try {
      final data = await rootBundle.load('assets/haramain/icons/cat_$id.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      out[id] = (await codec.getNextFrame()).image;
    } catch (_) {}
  }
  // الفئات التي تشترك في أيقونة.
  if (out[1] != null) out[PoiCategory.accessibleToilets] = out[1]!;
  return out;
});

/// الفئات الافتراضية على الخريطة.
const Set<int> kDefaultMapCategories = {
  PoiCategory.gates,
  PoiCategory.outerGates,
  PoiCategory.restrooms,
  PoiCategory.accessibleToilets,
  PoiCategory.health,
  PoiCategory.luggage,
  PoiCategory.children,
  PoiCategory.kaaba,
  PoiCategory.landmarks,
  PoiCategory.rawdah,
  PoiCategory.baqi,
  PoiCategory.escalators,
  PoiCategory.wheelchairs,
  PoiCategory.carts,
  PoiCategory.services,
  PoiCategory.prayerHalls,
  PoiCategory.disabledPrayer,
};

/// خريطة الحرم الرسمية بالأدوار على نمط خريطة الهيئة: مجسّمات، أيقونات رسمية،
/// أسماء لا تتزاحم. [interactive] = سحب وتكبير؛ وإلا معاينة تفتح الخريطة الكاملة.
class OfficialHaramMap extends ConsumerStatefulWidget {
  const OfficialHaramMap({
    super.key,
    required this.haramKey,
    this.fix,
    this.target,
    this.height = 320,
    this.categories,
    this.onPoiTap,
    this.interactive = true,
    this.onOpen,
  });

  final String haramKey;
  final PositionFix? fix;
  final GeoPoint? target;
  final double height;
  final Set<int>? categories;
  final ValueChanged<HaramPoi>? onPoiTap;

  /// false: معاينة ثابتة داخل صفحة قابلة للتمرير؛ الضغط يستدعي [onOpen].
  final bool interactive;
  final VoidCallback? onOpen;

  @override
  ConsumerState<OfficialHaramMap> createState() => _OfficialHaramMapState();
}

class _OfficialHaramMapState extends ConsumerState<OfficialHaramMap>
    with SingleTickerProviderStateMixin {
  final _tc = TransformationController();
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  Animation<Matrix4>? _tween;
  String? _fittedFor;
  double _fitScale = 0.1;
  Offset? _doubleTapAt;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      final t = _tween;
      if (t != null) _tc.value = t.value;
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    _tc.dispose();
    super.dispose();
  }

  void _animateTo(Matrix4 target) {
    _tween = Matrix4Tween(
      begin: _tc.value,
      end: target,
    ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim
      ..reset()
      ..forward();
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(haramainDataProvider).value;
    final mosque = data?.mosques[widget.haramKey];
    final official = ref
        .watch(officialHaramainProvider)
        .value?[widget.haramKey];
    final icons = ref.watch(poiIconsProvider).value ?? const {};
    if (mosque == null) return SizedBox(height: widget.height);
    if (official == null || official.floors.isEmpty) {
      return HaramMiniMap(
        mosque: mosque,
        fix: widget.fix,
        target: widget.target,
        height: widget.height,
      );
    }
    final selectedKey = ref.watch(selectedFloorProvider)[widget.haramKey];
    final floor = official.floors.firstWhere(
      (f) => f.key == selectedKey,
      orElse: () => official.ground,
    );
    final world = FloorGeometry.of(floor, mosque, official.pois);
    final categories = widget.categories ?? kDefaultMapCategories;
    final pois = [
      for (final p in official.pois)
        if (categories.contains(p.category)) p,
    ];
    final language = context.uiLanguage;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: widget.height,
        child: LayoutBuilder(
          builder: (context, box) {
            final viewport = box.biggest;
            final fitKey = '${widget.haramKey}/${floor.key}/${viewport.width}';
            if (_fittedFor != fitKey) {
              final first = _fittedFor == null;
              _fittedFor = fitKey;
              _fitScale = _fitScaleFor(world, viewport);
              final focus = first ? widget.target : null;
              _tc.value = focus != null && widget.interactive
                  ? _focusMatrix(world, focus, viewport, _fitScale * 2.5)
                  : _fitMatrix(world, viewport);
            }
            final painter = CustomPaint(
              size: world.size,
              isComplex: true,
              willChange: false,
              painter: _MapPainter(
                world: world,
                mosque: mosque,
                pois: pois,
                icons: icons,
                fix: widget.fix,
                target: widget.target,
                transform: _tc,
                language: language,
                fitScale: _fitScale,
              ),
            );
            return Stack(
              children: [
                const Positioned.fill(child: ColoredBox(color: _ground)),
                Positioned.fill(
                  child: widget.interactive
                      ? GestureDetector(
                          onDoubleTapDown: (d) =>
                              _doubleTapAt = d.localPosition,
                          onDoubleTap: () => _zoomBy(2, viewport, _doubleTapAt),
                          child: InteractiveViewer(
                            transformationController: _tc,
                            constrained: false,
                            minScale: _fitScale * 0.7,
                            maxScale: _fitScale * 40,
                            boundaryMargin: EdgeInsets.all(
                              math.max(viewport.width, viewport.height),
                            ),
                            onInteractionStart: (_) => _anim.stop(),
                            child: GestureDetector(
                              onTapUp: widget.onPoiTap == null
                                  ? null
                                  : (d) => _tap(d.localPosition, world, pois),
                              child: RepaintBoundary(child: painter),
                            ),
                          ),
                        )
                      : GestureDetector(
                          onTap: widget.onOpen,
                          child: AbsorbPointer(
                            child: Transform(
                              transform: _tc.value,
                              child: OverflowBox(
                                alignment: Alignment.topLeft,
                                minWidth: 0,
                                minHeight: 0,
                                maxWidth: double.infinity,
                                maxHeight: double.infinity,
                                child: RepaintBoundary(child: painter),
                              ),
                            ),
                          ),
                        ),
                ),
                // الأدوار: شريط أفقي صغير.
                Positioned(
                  top: 6,
                  left: 6,
                  right: 6,
                  child: FloorBar(
                    floors: official.floorsByLevel,
                    selected: floor.key,
                    onSelect: (k) => ref
                        .read(selectedFloorProvider.notifier)
                        .select(widget.haramKey, k),
                  ),
                ),
                PositionedDirectional(
                  end: 10,
                  top: 48,
                  child: const NorthBadge(),
                ),
                if (widget.interactive)
                  PositionedDirectional(
                    start: 8,
                    bottom: 8,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MapButton(
                          icon: Icons.add,
                          tooltip: context.tr('تكبير', 'Zoom in'),
                          onTap: () => _zoomBy(1.8, viewport, null),
                        ),
                        const SizedBox(height: 6),
                        MapButton(
                          icon: Icons.remove,
                          tooltip: context.tr('تصغير', 'Zoom out'),
                          onTap: () => _zoomBy(1 / 1.8, viewport, null),
                        ),
                        const SizedBox(height: 6),
                        MapButton(
                          icon: Icons.fit_screen,
                          tooltip: context.tr(
                            'عرض الحرم كاملاً',
                            'Show whole mosque',
                          ),
                          onTap: () => _animateTo(_fitMatrix(world, viewport)),
                        ),
                        if (widget.fix != null) ...[
                          const SizedBox(height: 6),
                          MapButton(
                            icon: Icons.my_location,
                            tooltip: context.tr('موقعي', 'My location'),
                            onTap: () => _animateTo(
                              _focusMatrix(
                                world,
                                widget.fix!.point,
                                viewport,
                                _fitScale * 4,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                else
                  PositionedDirectional(
                    start: 8,
                    bottom: 8,
                    child: FilledButton.tonalIcon(
                      onPressed: widget.onOpen,
                      icon: const Icon(Icons.open_in_full, size: 18),
                      label: Text(context.tr('افتح الخريطة', 'Open map')),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  double _fitScaleFor(FloorGeometry world, Size viewport) => math.min(
    viewport.width / world.size.width,
    (viewport.height - 40) / world.size.height,
  );

  Matrix4 _fitMatrix(FloorGeometry world, Size viewport) {
    final s = _fitScaleFor(world, viewport);
    final dx = (viewport.width - world.size.width * s) / 2;
    final dy = 40 + (viewport.height - 40 - world.size.height * s) / 2;
    return Matrix4.identity()
      ..translateByDouble(dx, dy, 0, 1)
      ..scaleByDouble(s, s, s, 1);
  }

  Matrix4 _focusMatrix(
    FloorGeometry world,
    GeoPoint p,
    Size viewport,
    double s,
  ) {
    final o = world.map(p);
    return Matrix4.identity()
      ..translateByDouble(
        viewport.width / 2 - o.dx * s,
        viewport.height / 2 - o.dy * s,
        0,
        1,
      )
      ..scaleByDouble(s, s, s, 1);
  }

  void _zoomBy(double factor, Size viewport, Offset? focal) {
    final current = _tc.value.getMaxScaleOnAxis();
    final target = (current * factor).clamp(_fitScale * 0.7, _fitScale * 40);
    final f = target / current;
    final c = focal ?? viewport.center(Offset.zero);
    final m = Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(f, f, f, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
    _animateTo(m..multiply(_tc.value));
  }

  void _tap(Offset local, FloorGeometry world, List<HaramPoi> pois) {
    final zoom = _tc.value.getMaxScaleOnAxis();
    final reach = 24 / zoom;
    HaramPoi? best;
    var bestD = reach;
    for (final p in pois) {
      final d = (world.map(p.position) - local).distance;
      if (d < bestD) {
        best = p;
        bestD = d;
      }
    }
    if (best != null) widget.onPoiTap?.call(best);
  }
}

class FloorBar extends StatelessWidget {
  const FloorBar({
    super.key,
    required this.floors,
    required this.selected,
    required this.onSelect,
  });

  final List<HaramFloor> floors;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final arabic = context.isArabic;
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final f in floors.reversed)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Material(
                color: f.key == selected
                    ? const Color(0xFF1E5C66)
                    : Colors.white.withValues(alpha: 0.95),
                shape: const StadiumBorder(),
                elevation: 1.5,
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onSelect(f.key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    child: Text(
                      arabic ? f.nameAr : f.nameEn,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: f.key == selected
                            ? Colors.white
                            : const Color(0xFF33424A),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class NorthBadge extends StatelessWidget {
  const NorthBadge({super.key});

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: const CircleBorder(),
    elevation: 1.5,
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.navigation, size: 16, color: Color(0xFFC0392B)),
          Text(
            context.tr('ش', 'N'),
            style: const TextStyle(fontSize: 10, color: Color(0xFF33424A)),
          ),
        ],
      ),
    ),
  );
}

class MapButton extends StatelessWidget {
  const MapButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      elevation: 2,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(icon, color: const Color(0xFF33424A)),
        ),
      ),
    ),
  );
}

/// هندسة دور جاهزة للرسم: صورة متجهية (Picture) مسجّلة مرة واحدة لكل دور،
/// فلا يُعاد بناء آلاف المضلعات مع كل حركة تكبير أو سحب.
class FloorGeometry {
  FloorGeometry._(this.mosque, this.bounds, this.picture);

  static final _cache = Expando<FloorGeometry>();

  factory FloorGeometry.of(
    HaramFloor floor,
    HaramMosque mosque,
    List<HaramPoi> pois,
  ) {
    final cached = _cache[floor];
    if (cached != null) return cached;
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    void grow(double x, double y) {
      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      minY = math.min(minY, y);
      maxY = math.max(maxY, y);
    }

    for (final l in floor.layers) {
      for (final poly in l.polygons) {
        for (final ring in poly) {
          for (var i = 0; i + 1 < ring.length; i += 2) {
            grow(ring[i], ring[i + 1]);
          }
        }
      }
    }
    for (final p in pois) {
      final v = toLocal(mosque.center, p.position);
      if (v.length < 420) grow(v.x, v.y);
    }
    const margin = 25.0;
    final bounds = Rect.fromLTRB(
      minX - margin,
      minY - margin,
      maxX + margin,
      maxY + margin,
    );
    Offset w(double x, double y) => Offset(
      (x - bounds.left) * _pxPerMeter,
      (bounds.bottom - y) * _pxPerMeter,
    );

    Path pathOf(List<List<Float32List>> polygons, {double dy = 0}) {
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final poly in polygons) {
        for (final ring in poly) {
          for (var i = 0; i + 1 < ring.length; i += 2) {
            final o = w(ring[i], ring[i + 1]);
            i == 0
                ? path.moveTo(o.dx, o.dy + dy)
                : path.lineTo(o.dx, o.dy + dy);
          }
          path.close();
        }
      }
      return path;
    }

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    // ظل خفيف تحت المبنى كله.
    final layers = [...floor.layers]
      ..sort((a, b) => a.height.compareTo(b.height));
    for (final l in layers) {
      if (l.height <= 0) {
        canvas.drawPath(pathOf(l.polygons), Paint()..color = l.color);
        continue;
      }
      // مجسّم: الجوانب بلون «extrusion» أغمق، ثم السطح مرفوعاً.
      final lift = l.height * _extrudePerMeter;
      final side = Color.lerp(l.extrusion, Colors.black, 0.22)!;
      final base = pathOf(l.polygons);
      final top = pathOf(l.polygons, dy: -lift);
      canvas.drawPath(
        base,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.10)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
      for (var k = 1; k <= 3; k++) {
        canvas.drawPath(
          pathOf(l.polygons, dy: -lift * k / 4),
          Paint()..color = side,
        );
      }
      canvas.drawPath(top, Paint()..color = l.color);
    }
    for (final (color, width, lines) in floor.lines) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.6, width * 0.6)
        ..color = color.withValues(alpha: 0.55);
      final path = Path();
      for (final line in lines) {
        for (var i = 0; i + 1 < line.length; i += 2) {
          final o = w(line[i], line[i + 1]);
          i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
        }
      }
      canvas.drawPath(path, paint);
    }
    // الكعبة (من OpenStreetMap): الصحن غير مرسوم في ملفات الأدوار.
    if (mosque.kaaba.length > 2) {
      final path = Path();
      for (var i = 0; i < mosque.kaaba.length; i++) {
        final v = toLocal(mosque.center, mosque.kaaba[i]);
        final o = w(v.x, v.y);
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      path.close();
      final lift = 12.0;
      for (var k = 0; k <= 4; k++) {
        canvas.drawPath(
          path.shift(Offset(0, -lift * k / 4)),
          Paint()..color = const Color(0xFF1A1A1A),
        );
      }
      final topPath = path.shift(Offset(0, -lift));
      canvas.drawPath(topPath, Paint()..color = Colors.black);
      // حزام الكسوة الذهبي.
      canvas.drawPath(
        path.shift(Offset(0, -lift * 0.7)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0xFFD4AF37),
      );
    }
    final geometry = FloorGeometry._(mosque, bounds, recorder.endRecording());
    return _cache[floor] = geometry;
  }

  final HaramMosque mosque;
  final Rect bounds;
  final ui.Picture picture;

  Size get size =>
      Size(bounds.width * _pxPerMeter, bounds.height * _pxPerMeter);

  Offset map(GeoPoint p) {
    final v = toLocal(mosque.center, p);
    return Offset(
      (v.x - bounds.left) * _pxPerMeter,
      (bounds.bottom - v.y) * _pxPerMeter,
    );
  }
}

/// تسميات مخزّنة (تُقاس مرة واحدة).
final Map<String, TextPainter> _labelCache = {};

TextPainter _labelPainter(String text) => _labelCache.putIfAbsent(text, () {
  return TextPainter(
    text: TextSpan(
      text: text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: Color(0xFF2E3B42),
        shadows: [
          Shadow(color: Colors.white, blurRadius: 3),
          Shadow(color: Colors.white, blurRadius: 3),
        ],
      ),
    ),
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.center,
    maxLines: 2,
  )..layout(maxWidth: 130);
});

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.world,
    required this.mosque,
    required this.pois,
    required this.icons,
    required this.fix,
    required this.target,
    required this.transform,
    required this.language,
    required this.fitScale,
  }) : super(repaint: transform);

  final double fitScale;

  final FloorGeometry world;
  final HaramMosque mosque;
  final List<HaramPoi> pois;
  final Map<int, ui.Image> icons;
  final PositionFix? fix;
  final GeoPoint? target;
  final TransformationController transform;
  final String language;

  /// أولوية التسمية: الأبواب والمعالم أولاً.
  static int _priority(HaramPoi p) => switch (p.category) {
    PoiCategory.kaaba || PoiCategory.landmarks || PoiCategory.rawdah => 0,
    PoiCategory.gates => 1,
    PoiCategory.health || PoiCategory.restrooms => 2,
    PoiCategory.outerGates => 4,
    PoiCategory.prayerHalls => 5,
    _ => 3,
  };

  @override
  void paint(Canvas canvas, Size size) {
    final zoom = transform.value.getMaxScaleOnAxis();
    canvas.drawPicture(world.picture);

    // حجم الأيقونة ثابت على الشاشة: أصغر في العرض الكامل، ٢٦ بكسل عند التكبير.
    final detail = zoom / fitScale; // ١ = الحرم كاملاً
    final icon = (detail < 1.8 ? 17 : (detail < 3.5 ? 22 : 26)) / zoom;
    final inv = 1 / zoom;
    final placed = <Rect>[];
    final sorted = [...pois]
      ..sort((a, b) => _priority(a).compareTo(_priority(b)));
    final paint = Paint()..filterQuality = FilterQuality.medium;
    for (final p in sorted) {
      // العرض البعيد: الأبواب والمعالم والصحة فقط؛ الباقي يظهر مع التكبير.
      final pr = _priority(p);
      if ((detail < 1.8 && pr > 2) || (detail < 3 && pr > 3)) continue;
      final o = world.map(p.position);
      final iconRect = Rect.fromCenter(center: o, width: icon, height: icon);
      if (placed.any((r) => r.overlaps(iconRect))) {
        continue; // أيقونات متراكبة: تظهر مع التكبير.
      }
      final image = icons[p.category];
      if (image != null) {
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          iconRect,
          paint,
        );
      } else {
        final (_, color) = poiStyle(p.category);
        canvas.drawCircle(o, icon / 2, Paint()..color = Colors.white);
        canvas.drawCircle(o, icon * 0.42, Paint()..color = color);
      }
      placed.add(iconRect);
      // التسمية تحت الأيقونة إن وُجد لها مكان.
      if (detail < 1.8 && !(p.isGate || pr == 0)) continue;
      final text = p.isGate && p.number != null && detail < 3
          ? p.number!
          : p.name(language);
      final tp = _labelPainter(text);
      final lw = tp.width * inv, lh = tp.height * inv;
      final labelRect = Rect.fromLTWH(
        o.dx - lw / 2,
        iconRect.bottom + 1 * inv,
        lw,
        lh,
      );
      if (!placed.any((r) => r.overlaps(labelRect))) {
        canvas.save();
        canvas.translate(labelRect.left, labelRect.top);
        canvas.scale(inv);
        tp.paint(canvas, Offset.zero);
        canvas.restore();
        placed.add(labelRect);
      }
    }

    final t = target;
    if (t != null) {
      final o = world.map(t);
      final pin = Path()
        ..moveTo(o.dx, o.dy)
        ..relativeLineTo(-9 * inv, -16 * inv)
        ..arcToPoint(
          Offset(o.dx + 9 * inv, o.dy - 16 * inv),
          radius: Radius.circular(10 * inv),
        )
        ..close();
      canvas.drawPath(pin, Paint()..color = const Color(0xFFD7263D));
      canvas.drawCircle(
        o.translate(0, -18 * inv),
        4 * inv,
        Paint()..color = Colors.white,
      );
    }
    final f = fix;
    if (f != null) {
      final o = world.map(f.point);
      canvas.drawCircle(
        o,
        math.max(10 * inv, f.accuracy * _pxPerMeter),
        Paint()..color = const Color(0xFF1E88E5).withValues(alpha: 0.15),
      );
      canvas.drawCircle(o, 9 * inv, Paint()..color = Colors.white);
      canvas.drawCircle(o, 6.5 * inv, Paint()..color = const Color(0xFF1E88E5));
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.world != world ||
      old.fix?.point.lat != fix?.point.lat ||
      old.fix?.point.lon != fix?.point.lon ||
      old.fix?.accuracy != fix?.accuracy ||
      old.target != target ||
      old.pois.length != pois.length ||
      old.icons.length != icons.length ||
      old.language != language;
}
