import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'mushaf_style.dart' show MushafFrameStyle;

/// مواصفات إطار مأخوذ من طبعة مصوّرة (وحدات القياس بكسل الصورة).
///
/// الصورة: ركن علوي أيسر، وعن يمينه وحدة زخرفة أفقية، وتحته وحدة رأسية؛ تُقصّ
/// بـ tools/content_builder/mushaf_frames.py.
class _Spec {
  const _Spec({
    required this.asset,
    required this.corner,
    required this.band,
    required this.tile,
    required this.scale,
  });

  final String asset;
  final Size corner;
  final Size band;
  final Size tile;

  /// نقطة شاشة لكل بكسل.
  final double scale;
}

class PrintedFrames {
  PrintedFrames._();

  static const _dir = 'assets/mushaf_frames';

  static const _specs = {
    MushafFrameStyle.printMadinah: _Spec(
      asset: '$_dir/madinah.webp',
      corner: Size(228, 241),
      band: Size(77, 81),
      tile: Size(180, 189),
      scale: 0.25,
    ),
    MushafFrameStyle.printOman: _Spec(
      asset: '$_dir/oman.webp',
      corner: Size(200, 149),
      band: Size(106, 105),
      tile: Size(206, 211),
      scale: 0.21,
    ),
    MushafFrameStyle.printQatar: _Spec(
      asset: '$_dir/qatar.webp',
      corner: Size(222, 216),
      band: Size(117, 113),
      tile: Size(141, 140),
      scale: 0.19,
    ),
  };

  static bool handles(MushafFrameStyle s) =>
      hasCartouches(s) || _specs.containsKey(s);

  /// إطار فيه خرطوشة لاسم السورة وأخرى لرقم الصفحة.
  static bool hasCartouches(MushafFrameStyle s) =>
      s == MushafFrameStyle.printShamarly;

  /// ما يحجزه الإطار من كل جهة.
  static EdgeInsets insets(MushafFrameStyle s) {
    if (hasCartouches(s)) return _ShamarlyPainter.insets;
    final spec = _specs[s];
    if (spec == null) return EdgeInsets.zero;
    return EdgeInsets.symmetric(
      horizontal: spec.band.width * spec.scale,
      vertical: spec.band.height * spec.scale,
    );
  }
}

class PrintedFrame extends StatefulWidget {
  const PrintedFrame({
    super.key,
    required this.style,
    required this.paper,
    required this.child,
    this.title,
    this.pageLabel,
  });

  final MushafFrameStyle style;
  final Color paper;
  final Widget child;

  /// نصّا الخرطوشتين إن كانتا في الإطار.
  final String? title;
  final String? pageLabel;

  @override
  State<PrintedFrame> createState() => _PrintedFrameState();
}

class _PrintedFrameState extends State<PrintedFrame> {
  final _images = <String, ui.Image>{};
  final _streams = <(ImageStream, ImageStreamListener)>[];

  List<String> get _assets => PrintedFrames.hasCartouches(widget.style)
      ? const [_ShamarlyPainter.topAsset, _ShamarlyPainter.bottomAsset]
      : [PrintedFrames._specs[widget.style]!.asset];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(PrintedFrame old) {
    super.didUpdateWidget(old);
    if (old.style != widget.style) _resolve();
  }

  void _resolve() {
    _release();
    for (final asset in _assets) {
      final stream = AssetImage(asset).resolve(ImageConfiguration.empty);
      final listener = ImageStreamListener((info, sync) {
        _images[asset]?.dispose();
        _images[asset] = info.image.clone();
        info.dispose();
        if (!sync && mounted) setState(() {});
      });
      stream.addListener(listener);
      _streams.add((stream, listener));
    }
  }

  void _release() {
    for (final (stream, listener) in _streams) {
      stream.removeListener(listener);
    }
    _streams.clear();
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cartouches = PrintedFrames.hasCartouches(widget.style);
    final ink = dark ? const Color(0xFFC9B394) : const Color(0xFFA15240);
    return LayoutBuilder(
      builder: (context, box) {
        // المعاينة المصغّرة: هامش صغير بدل هامش الصفحة.
        final small = box.maxWidth < 200;
        final insets = small
            ? const EdgeInsets.all(12)
            : PrintedFrames.insets(widget.style);
        Widget label(String text, double size) => Text(
          text,
          textDirection: TextDirection.rtl,
          maxLines: 1,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: size,
            height: 1.2,
            color: ink,
          ),
        );
        return CustomPaint(
          painter: cartouches
              ? _ShamarlyPainter(
                  top: _images[_ShamarlyPainter.topAsset],
                  bottom: _images[_ShamarlyPainter.bottomAsset],
                  ink: ink,
                  fill: widget.paper,
                )
              : _TiledFramePainter(
                  spec: PrintedFrames._specs[widget.style]!,
                  image: _images[_assets.single],
                  fill: widget.paper,
                ),
          child: Stack(
            children: [
              Padding(padding: insets, child: widget.child),
              if (cartouches && !small && widget.title != null)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: _ShamarlyPainter.titleBottom,
                  child: Align(
                    alignment: const Alignment(0, 0.35),
                    child: label(widget.title!, 14),
                  ),
                ),
              if (cartouches && !small && widget.pageLabel != null)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  height: _ShamarlyPainter.bottomHeight,
                  child: Center(child: label(widget.pageLabel!, 12)),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// أركان ثابتة ووحدات تتكرر على الأضلاع (تُمدّ قليلاً لتنتهي عند مركز وحدة).
class _TiledFramePainter extends CustomPainter {
  const _TiledFramePainter({
    required this.spec,
    required this.image,
    required this.fill,
  });

  final _Spec spec;
  final ui.Image? image;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = fill);
    final image = this.image;
    if (image == null) return;
    final c = spec.corner, t = spec.tile;
    // صفوف شفافة بعد الشريط: حافته تُنعَّم كما في الركن فلا يظهر فرق بينهما.
    final b = Size(spec.band.width + 4, spec.band.height + 4);
    final s = [
      spec.scale,
      size.width / (c.width * 2 + t.width),
      size.height / (c.height * 2 + t.height),
    ].reduce(math.min);
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..isAntiAlias = false;

    final lenX = size.width - 2 * c.width * s;
    final lenY = size.height - 2 * c.height * s;
    final nx = math.max(1, (lenX / (t.width * s)).round());
    final ny = math.max(1, (lenY / (t.height * s)).round());
    final stepX = lenX / nx, stepY = lenY / ny;

    final cornerSrc = Offset.zero & c;
    final topSrc = Rect.fromLTWH(c.width, 0, t.width, b.height);
    final leftSrc = Rect.fromLTWH(0, c.height, b.width, t.height);

    void flipped(bool x, bool y, VoidCallback draw) {
      canvas
        ..save()
        ..translate(x ? size.width : 0, y ? size.height : 0)
        ..scale(x ? -1 : 1, y ? -1 : 1);
      draw();
      canvas.restore();
    }

    for (final y in [false, true]) {
      flipped(false, y, () {
        for (var i = 0; i < nx; i++) {
          canvas.drawImageRect(
            image,
            topSrc,
            Rect.fromLTWH(
              c.width * s + i * stepX,
              0,
              stepX + 0.4,
              b.height * s,
            ),
            paint,
          );
        }
      });
    }
    for (final x in [false, true]) {
      flipped(x, false, () {
        for (var i = 0; i < ny; i++) {
          canvas.drawImageRect(
            image,
            leftSrc,
            Rect.fromLTWH(
              0,
              c.height * s + i * stepY,
              b.width * s,
              stepY + 0.4,
            ),
            paint,
          );
        }
      });
      for (final y in [false, true]) {
        flipped(x, y, () {
          canvas.drawImageRect(image, cornerSrc, Offset.zero & (c * s), paint);
        });
      }
    }
  }

  @override
  bool shouldRepaint(_TiledFramePainter old) =>
      old.image != image || old.fill != fill || old.spec != spec;
}

/// إطار الشمرلي: خطّان وخرطوشة علوية للسورة وسفلية لرقم الصفحة.
class _ShamarlyPainter extends CustomPainter {
  const _ShamarlyPainter({
    required this.top,
    required this.bottom,
    required this.ink,
    required this.fill,
  });

  static const topAsset = 'assets/mushaf_frames/shamarly_top.webp';
  static const bottomAsset = 'assets/mushaf_frames/shamarly_bottom.webp';

  static const _s = 0.3;
  // مواضع الخطوط من صورتي الخرطوشتين (بكسل).
  static const _outerTop = 45.0, _outerW = 9.0;
  static const _innerTop = 84.0, _innerW = 4.0;
  static const _bottomH = 76.0;
  static const _innerBottom = 18.0, _outerBottom = 54.0;

  /// المسافة بين الخطين على الجانبين.
  static const _gap = 43.0;

  static const titleBottom = _innerTop * _s;
  static const bottomHeight = _bottomH * _s;

  static const insets = EdgeInsets.fromLTRB(
    (_gap + _innerW) * _s + 2,
    (_innerTop + _innerW) * _s,
    (_gap + _innerW) * _s + 2,
    _bottomH * _s,
  );

  final ui.Image? top;
  final ui.Image? bottom;
  final Color ink;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = fill);
    final top = this.top, bottom = this.bottom;
    if (top == null || bottom == null) return;
    final s = math.min(_s, size.width / (top.width + 4 * _gap));
    final w = size.width, h = size.height;
    final line = Paint()..color = ink;
    final image = Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = ColorFilter.mode(ink, BlendMode.srcIn);

    final topRect = Rect.fromLTWH(
      (w - top.width * s) / 2,
      0,
      top.width * s,
      top.height * s,
    );
    final bottomRect = Rect.fromLTWH(
      (w - bottom.width * s) / 2,
      h - bottom.height * s,
      bottom.width * s,
      bottom.height * s,
    );
    for (final (img, rect) in [(top, topRect), (bottom, bottomRect)]) {
      canvas.drawImageRect(
        img,
        Offset.zero & Size(img.width.toDouble(), img.height.toDouble()),
        rect,
        image,
      );
    }

    final bottomY = h - bottom.height * s;
    // (بعد الجانب، سمك، أعلى، أسفل) لكل خط، ويقف عند طرفي الخرطوشة.
    for (final (x, t, yTop, yBottom) in [
      (0.0, _outerW * s, _outerTop * s, bottomY + _outerBottom * s),
      (_gap * s, _innerW * s, _innerTop * s, bottomY + _innerBottom * s),
    ]) {
      for (final (y, gapRect) in [(yTop, topRect), (yBottom, bottomRect)]) {
        canvas
          ..drawRect(Rect.fromLTRB(x, y, gapRect.left + 0.5, y + t), line)
          ..drawRect(Rect.fromLTRB(gapRect.right - 0.5, y, w - x, y + t), line);
      }
      canvas
        ..drawRect(Rect.fromLTRB(x, yTop, x + t, yBottom + t), line)
        ..drawRect(Rect.fromLTRB(w - x - t, yTop, w - x, yBottom + t), line);
    }
  }

  @override
  bool shouldRepaint(_ShamarlyPainter old) =>
      old.top != top ||
      old.bottom != bottom ||
      old.ink != ink ||
      old.fill != fill;
}
