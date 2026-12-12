import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';
import 'package:yousuf/core/platform/adhan_channel.dart';

import '../../qibla/domain/qibla_math.dart';
import '../../qibla/presentation/qibla_screen.dart'
    show qiblaCompassStreamProvider, smoothHeading;
import '../domain/haramain_data.dart';
import 'haramain_providers.dart';

/// الانحراف المغناطيسي عند الحرم (يصحّح البوصلة إلى الشمال الجغرافي).
final haramDeclinationProvider = FutureProvider.family<double, String>((
  ref,
  key,
) async {
  final data = await ref.watch(haramainDataProvider.future);
  final c = data.mosques[key]?.center;
  if (c == null) return 0;
  try {
    return await AdhanChannel().magneticDeclination(c.lat, c.lon);
  } catch (_) {
    return 0;
  }
});

/// يبني واجهته باتجاه الهاتف الحالي (درجات من الشمال الجغرافي) أو null.
class HeadingBuilder extends ConsumerStatefulWidget {
  const HeadingBuilder({
    super.key,
    required this.haramKey,
    required this.builder,
  });

  final String haramKey;
  final Widget Function(BuildContext context, double? heading) builder;

  @override
  ConsumerState<HeadingBuilder> createState() => _HeadingBuilderState();
}

class _HeadingBuilderState extends ConsumerState<HeadingBuilder> {
  StreamSubscription<CompassEvent>? _sub;
  double? _heading;
  double? _painted;

  @override
  void initState() {
    super.initState();
    _sub = ref.read(qiblaCompassStreamProvider)?.listen((event) {
      final reading = event.heading;
      if (reading == null) return;
      final declination =
          ref.read(haramDeclinationProvider(widget.haramKey)).value ?? 0;
      _heading = smoothHeading(_heading, normalizeAngle(reading + declination));
      final painted = _painted;
      if (painted == null || shortestDelta(painted, _heading!).abs() >= 1) {
        if (mounted) setState(() => _painted = _heading);
      }
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // يبدأ جلب الانحراف مبكراً.
    ref.watch(haramDeclinationProvider(widget.haramKey));
    return widget.builder(context, _painted);
  }
}

/// المسافة بصيغة مقروءة («٨٥ م»، «١٫٢ كم»).
String formatDistance(BuildContext context, double meters) {
  if (meters < 1000) {
    final m = (meters / 5).round() * 5;
    return context.digits(context.tr('$m م', '$m m'));
  }
  final km = (meters / 1000).toStringAsFixed(meters >= 10000 ? 0 : 1);
  return context.digits(context.tr('${km.replaceAll('.', '٫')} كم', '$km km'));
}

/// اسم الدور من رقم المستوى في OpenStreetMap.
String levelName(BuildContext context, String level) => switch (level) {
  '-2' => context.tr('البدروم الثاني', 'Basement 2'),
  '-1' => context.tr('البدروم', 'Basement'),
  '0' => context.tr('الدور الأرضي', 'Ground floor'),
  '0.5' => context.tr('الميزانين', 'Mezzanine'),
  '1' => context.tr('الدور الأول', 'First floor'),
  '2' => context.tr('الدور الثاني', 'Second floor'),
  '3' => context.tr('السطح', 'Roof'),
  _ => context.digits(context.tr('الدور $level', 'Level $level')),
};

/// سهم كبير يشير إلى الهدف، مع المسافة.
class TargetArrow extends StatelessWidget {
  const TargetArrow({
    super.key,
    required this.heading,
    required this.fix,
    required this.target,
    this.size = 220,
  });

  final double? heading;
  final PositionFix? fix;
  final GeoPoint target;
  final double size;

  /// قرب الهدف: يُعدّ وصولاً.
  static const double arrivedMeters = 15;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final fix = this.fix;
    if (fix == null) {
      return SizedBox(
        height: size,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              Text(context.tr('جارٍ تحديد موقعك…', 'Finding your location…')),
            ],
          ),
        ),
      );
    }
    final distance = distanceMeters(fix.point, target);
    final bearing = bearingDegrees(fix.point, target);
    final heading = this.heading;
    final arrived = distance <= arrivedMeters;
    final turn = heading == null ? null : shortestDelta(heading, bearing);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: arrived
              ? Icon(
                  Icons.check_circle,
                  size: size * 0.6,
                  color: scheme.primary,
                )
              : heading == null
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.explore_off_outlined,
                      size: 64,
                      color: scheme.outline,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.tr(
                        'البوصلة غير متاحة — استعن بالخريطة',
                        'Compass unavailable — use the map',
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                )
              : CustomPaint(
                  painter: _ArrowPainter(
                    angle: turn! * math.pi / 180,
                    color: turn.abs() <= 15 ? scheme.primary : scheme.secondary,
                    ring: scheme.outlineVariant,
                  ),
                ),
        ),
        const SizedBox(height: 8),
        Text(
          arrived
              ? context.tr('وصلت تقريباً', 'You have almost arrived')
              : formatDistance(context, distance),
          style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (turn != null && !arrived)
          Text(
            turn.abs() <= 15
                ? context.tr('امشِ إلى الأمام', 'Walk straight ahead')
                : (turn > 0
                      ? context.tr('انعطف يميناً', 'Turn right')
                      : context.tr('انعطف يساراً', 'Turn left')),
            style: text.titleMedium,
          ),
        const SizedBox(height: 4),
        AccuracyNote(accuracy: fix.accuracy),
      ],
    );
  }
}

/// تنبيه دقة الموقع.
class AccuracyNote extends StatelessWidget {
  const AccuracyNote({super.key, required this.accuracy});
  final double accuracy;

  @override
  Widget build(BuildContext context) {
    final weak = accuracy > 25;
    final color = weak
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.outline;
    return Text(
      weak
          ? context.digits(
              context.tr(
                'الإشارة ضعيفة (± ${accuracy.round()} م) — الاتجاه تقريبي؛ إن كنت عند باب فاختره من «الأبواب» ← أنا عند هذا الباب',
                'Weak signal (± ${accuracy.round()} m) — direction is approximate; if you are at a gate, pick it in Gates → I\'m at this gate',
              ),
            )
          : context.digits(
              context.tr(
                'دقة الموقع ± ${accuracy.round()} م',
                'Location accuracy ± ${accuracy.round()} m',
              ),
            ),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter({required this.angle, required this.color, required this.ring});

  final double angle;
  final Color color;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(
      c,
      r - 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = ring,
    );
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);
    final path = Path()
      ..moveTo(0, -r * 0.78)
      ..lineTo(r * 0.36, r * 0.12)
      ..lineTo(r * 0.12, r * 0.04)
      ..lineTo(r * 0.12, r * 0.6)
      ..lineTo(-r * 0.12, r * 0.6)
      ..lineTo(-r * 0.12, r * 0.04)
      ..lineTo(-r * 0.36, r * 0.12)
      ..close();
    canvas.drawShadow(path, Colors.black, 4, false);
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ArrowPainter old) =>
      old.angle != angle || old.color != color;
}

/// خريطة مبسّطة للحرم (الشمال إلى أعلى): حدود المسجد، الكعبة، المسعى،
/// الأبواب، موقعك والهدف. ترسم من بيانات OpenStreetMap بلا إنترنت.
class HaramMiniMap extends StatelessWidget {
  const HaramMiniMap({
    super.key,
    required this.mosque,
    this.fix,
    this.target,
    this.height = 260,
  });

  final HaramMosque mosque;
  final PositionFix? fix;
  final GeoPoint? target;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: height,
        color: scheme.surfaceContainerHighest,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _MiniMapPainter(
                  mosque: mosque,
                  fix: fix,
                  target: target,
                  outline: scheme.outline,
                  fill: scheme.surfaceContainerLow,
                  gate: scheme.tertiary,
                  me: Colors.blue,
                  targetColor: scheme.error,
                ),
              ),
            ),
            PositionedDirectional(
              top: 8,
              end: 8,
              child: Column(
                children: [
                  Icon(
                    Icons.navigation,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  Text(
                    context.tr('ش', 'N'),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniMapPainter extends CustomPainter {
  _MiniMapPainter({
    required this.mosque,
    required this.fix,
    required this.target,
    required this.outline,
    required this.fill,
    required this.gate,
    required this.me,
    required this.targetColor,
  });

  final HaramMosque mosque;
  final PositionFix? fix;
  final GeoPoint? target;
  final Color outline;
  final Color fill;
  final Color gate;
  final Color me;
  final Color targetColor;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = mosque.center;
    // الحدود: المسجد كله، ويتسع ليشمل موقعك والهدف إن كانا قريبين (≤ ١٫٥ كم).
    final pts = <LocalVector>[
      for (final ring in mosque.outline)
        for (final p in ring) toLocal(origin, p),
      for (final g in mosque.gates) toLocal(origin, g.position),
    ];
    for (final p in [fix?.point, target]) {
      if (p != null && distanceMeters(origin, p) < 1500) {
        pts.add(toLocal(origin, p));
      }
    }
    if (pts.isEmpty) return;
    var minX = pts.first.x, maxX = minX, minY = pts.first.y, maxY = minY;
    for (final p in pts) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minY = math.min(minY, p.y);
      maxY = math.max(maxY, p.y);
    }
    const pad = 18.0;
    final scale = math.min(
      (size.width - 2 * pad) / math.max(1, maxX - minX),
      (size.height - 2 * pad) / math.max(1, maxY - minY),
    );
    final cx = (minX + maxX) / 2, cy = (minY + maxY) / 2;
    Offset map(GeoPoint p) {
      final v = toLocal(origin, p);
      return Offset(
        size.width / 2 + (v.x - cx) * scale,
        size.height / 2 - (v.y - cy) * scale,
      );
    }

    Path ring(List<GeoPoint> points) {
      final path = Path();
      for (var i = 0; i < points.length; i++) {
        final o = map(points[i]);
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      return path;
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = outline;
    for (final r in mosque.outline) {
      final path = ring(r);
      canvas.drawPath(path, Paint()..color = fill);
      canvas.drawPath(path, stroke);
    }
    if (mosque.masa.length > 1) {
      canvas.drawPath(
        ring(mosque.masa),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..color = gate.withValues(alpha: 0.35),
      );
    }
    if (mosque.kaaba.length > 2) {
      // الكعبة: رمز ثابت الحجم (مضلعها الحقيقي أصغر من بكسلات قليلة).
      final k = map(centroid(mosque.kaaba));
      final rect = Rect.fromCenter(center: k, width: 9, height: 9);
      canvas.drawRect(rect, Paint()..color = Colors.black);
      canvas.drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xFFD4AF37),
      );
    }
    final gatePaint = Paint()..color = gate.withValues(alpha: 0.7);
    for (final g in mosque.gates) {
      canvas.drawCircle(map(g.position), g.plaza ? 1.5 : 2.2, gatePaint);
    }
    final t = target;
    if (t != null) {
      final o = map(t);
      canvas.drawCircle(o, 7, Paint()..color = targetColor);
      canvas.drawCircle(o, 3, Paint()..color = Colors.white);
    }
    final f = fix;
    if (f != null) {
      final o = map(f.point);
      canvas.drawCircle(
        o,
        math.max(6, f.accuracy * scale),
        Paint()..color = me.withValues(alpha: 0.15),
      );
      canvas.drawCircle(o, 6, Paint()..color = Colors.white);
      canvas.drawCircle(o, 4.5, Paint()..color = me);
    }
  }

  @override
  bool shouldRepaint(_MiniMapPainter old) =>
      old.fix?.point.lat != fix?.point.lat ||
      old.fix?.point.lon != fix?.point.lon ||
      old.target != target ||
      old.mosque != mosque;
}
