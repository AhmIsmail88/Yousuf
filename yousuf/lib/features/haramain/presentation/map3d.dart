import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../domain/haramain_data.dart';
import '../domain/haramain_official.dart';
import 'haramain_providers.dart';
import 'official_map.dart';

/// أولوية ظهور النقطة (٠ أعلى): المعالم ثم الأبواب ثم الخدمات.
int _priority(HaramPoi p) => switch (p.category) {
  PoiCategory.kaaba || PoiCategory.landmarks || PoiCategory.rawdah => 0,
  PoiCategory.gates => 1,
  PoiCategory.health || PoiCategory.restrooms => 2,
  PoiCategory.outerGates => 4,
  PoiCategory.prayerHalls => 5,
  _ => 3,
};

/// خريطة الحرم ثلاثية الأبعاد على نمط خريطة الهيئة: MapLibre GL داخل WebView
/// من ملفات التطبيق (بلا إنترنت). المجسّمات بارتفاعات بيانات الهيئة، والإمالة
/// والدوران والتكبير بالأصابع.
class Haram3DMap extends ConsumerStatefulWidget {
  const Haram3DMap({
    super.key,
    required this.haramKey,
    this.fix,
    this.target,
    this.onPoiTap,
    this.onFallback,
  });

  final String haramKey;
  final PositionFix? fix;
  final GeoPoint? target;
  final ValueChanged<HaramPoi>? onPoiTap;

  /// يُستدعى إن تعذّر عرض ثلاثي الأبعاد (WebGL غير متاح).
  final VoidCallback? onFallback;

  @override
  ConsumerState<Haram3DMap> createState() => _Haram3DMapState();
}

class _Haram3DMapState extends ConsumerState<Haram3DMap> {
  late final WebViewController _web;
  bool _ready = false;
  bool _tilted = true;
  double _bearing = 0;
  String? _sentFloor;
  List<HaramPoi> _pois = const [];

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFEDEEEF))
      ..addJavaScriptChannel('Yousuf', onMessageReceived: _onMessage)
      ..setOnConsoleMessage(
        (m) => debugPrint('map3d console ${m.level.name}: ${m.message}'),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onWebResourceError: (e) {
            if (e.isForMainFrame ?? false) widget.onFallback?.call();
          },
        ),
      );
    _load();
  }

  /// تُحمَّل الصفحة نصاً بعنوان https افتراضي: من file:// لا تعمل عمّال
  /// MapLibre (أصل الصفحة null)، فتُدمج المكتبة وأنماطها في الصفحة نفسها.
  Future<void> _load() async {
    final bundle = rootBundle;
    const dir = 'assets/haramain/map3d';
    var html = await bundle.loadString('$dir/index.html');
    final js = await bundle.loadString('$dir/maplibre-gl.js');
    final css = await bundle.loadString('$dir/maplibre-gl.css');
    html = html
        .replaceFirst(
          '<link rel="stylesheet" href="maplibre-gl.css"><!--CSS-->',
          '<style>$css</style>',
        )
        .replaceFirst(
          '<script src="maplibre-gl.js"></script><!--JS-->',
          '<script>${js.replaceAll('//# sourceMappingURL=maplibre-gl.js.map', '')}</script>',
        );
    if (!mounted) return;
    await _web.loadHtmlString(html, baseUrl: 'https://yousuf.app/map3d/');
  }

  Future<String> _iconsJson() async {
    final bundle = rootBundle;
    final out = <String, String>{};
    for (final id in const [
      1,
      3,
      8,
      9,
      10,
      11,
      14,
      26,
      28,
      30,
      35,
      36,
      41,
      43,
      44,
      80,
    ]) {
      try {
        final data = await bundle.load('assets/haramain/icons/cat_$id.png');
        out['$id'] =
            'data:image/png;base64,${base64Encode(data.buffer.asUint8List())}';
      } catch (_) {}
    }
    return jsonEncode(out);
  }

  void _onMessage(JavaScriptMessage m) {
    final msg = jsonDecode(m.message) as Map<String, dynamic>;
    switch (msg['type']) {
      case 'ready':
        if (mounted) setState(() => _ready = true);
        _sentFloor = null;
        _sync(fit: true);
      case 'poi':
        final i = msg['i'] as int;
        if (i >= 0 && i < _pois.length) widget.onPoiTap?.call(_pois[i]);
      case 'error' || 'log':
        debugPrint('map3d ${msg['type']}: ${msg['m']}');
      case 'bearing':
        final b = (msg['value'] as num).toDouble();
        if ((b - _bearing).abs() > 3 && mounted) setState(() => _bearing = b);
    }
  }

  Future<void> _js(String code) async {
    try {
      await _web.runJavaScript(code);
    } catch (_) {}
  }

  @override
  void didUpdateWidget(Haram3DMap old) {
    super.didUpdateWidget(old);
    if (!_ready) return;
    if (old.haramKey != widget.haramKey) {
      _sentFloor = null;
      _sync(fit: true);
      return;
    }
    final f = widget.fix;
    if (f?.point.lat != old.fix?.point.lat ||
        f?.point.lon != old.fix?.point.lon) {
      _js(f == null ? 'setMe(null)' : 'setMe(${f.point.lat},${f.point.lon})');
    }
    if (widget.target != old.target) _sendTarget(fly: false);
  }

  void _sendTarget({required bool fly}) {
    final t = widget.target;
    _js(t == null ? 'setTarget(null)' : 'setTarget(${t.lat},${t.lon},$fly)');
  }

  /// يرسل الدور المختار والنقاط والموقع إلى الصفحة.
  Future<void> _sync({bool fit = false}) async {
    final raw = await ref.read(officialRawProvider.future);
    final data = await ref.read(haramainDataProvider.future);
    final official = (await ref.read(
      officialHaramainProvider.future,
    ))[widget.haramKey];
    if (!mounted || official == null) return;
    final mosque = data.mosques[widget.haramKey]!;
    final m =
        (raw['mosques'] as Map<String, dynamic>)[widget.haramKey]
            as Map<String, dynamic>;
    final selected =
        ref.read(selectedFloorProvider)[widget.haramKey] ?? official.ground.key;
    final floor = (m['floors'] as List).cast<Map<String, dynamic>>().firstWhere(
      (f) => f['key'] == selected,
      orElse: () => (m['floors'] as List).first as Map<String, dynamic>,
    );
    if (_sentFloor != selected) {
      _sentFloor = selected;
      final payload = jsonEncode({
        'origin': [
          (m['origin'] as List)[0] / raw['scale'],
          (m['origin'] as List)[1] / raw['scale'],
        ],
        'scale': raw['scale'],
        'layers': floor['layers'],
        'lines': floor['lines'] ?? const [],
        'kaaba': [
          for (final p in mosque.kaaba) [p.lat, p.lon],
        ],
        'fit': fit,
      });
      await _js('setFloor($payload)');
    }
    if (fit || _pois.isEmpty) {
      if (!mounted) return;
      final language = context.uiLanguage;
      _pois = [
        for (final p in official.pois)
          if (kDefaultMapCategories.contains(p.category)) p,
      ];
      final list = [
        for (var i = 0; i < _pois.length; i++)
          {
            'i': i,
            'icon': _pois[i].category == PoiCategory.accessibleToilets
                ? PoiCategory.restrooms
                : _pois[i].category,
            'lat': _pois[i].position.lat,
            'lon': _pois[i].position.lon,
            'name': context.digits(_pois[i].name(language)),
            'num': _pois[i].number == null
                ? null
                : context.digits(_pois[i].number!),
            'pr': _priority(_pois[i]),
            'gate': _pois[i].isGate,
          },
      ];
      await _js('setIcons(${await _iconsJson()})');
      await _js('setPois(${jsonEncode(list)}, ${jsonEncode(language)})');
    }
    final f = widget.fix;
    if (f != null) await _js('setMe(${f.point.lat},${f.point.lon})');
    if (widget.target != null) _sendTarget(fly: fit);
  }

  @override
  Widget build(BuildContext context) {
    final official = ref
        .watch(officialHaramainProvider)
        .value?[widget.haramKey];
    final selected = ref.watch(selectedFloorProvider)[widget.haramKey];
    ref.listen(selectedFloorProvider, (_, _) {
      if (_ready) _sync();
    });
    return Stack(
      children: [
        Positioned.fill(child: WebViewWidget(controller: _web)),
        if (!_ready)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0xFFEDEEEF),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        if (official != null)
          Positioned(
            top: 6,
            left: 6,
            right: 6,
            child: FloorBar(
              floors: official.floorsByLevel,
              selected: selected ?? official.ground.key,
              onSelect: (k) => ref
                  .read(selectedFloorProvider.notifier)
                  .select(widget.haramKey, k),
            ),
          ),
        // البوصلة: تدور مع الخريطة، والضغط يعيد الشمال.
        PositionedDirectional(
          end: 10,
          top: 48,
          child: GestureDetector(
            onTap: () => _js('resetNorth()'),
            child: Transform.rotate(
              angle: -_bearing * 3.141592653589793 / 180,
              child: const NorthBadge(),
            ),
          ),
        ),
        PositionedDirectional(
          start: 8,
          bottom: 8,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MapButton(
                icon: _tilted ? Icons.map_outlined : Icons.view_in_ar,
                tooltip: _tilted
                    ? context.tr('عرض مسطّح', 'Flat view')
                    : context.tr('عرض ثلاثي الأبعاد', '3D view'),
                onTap: () {
                  setState(() => _tilted = !_tilted);
                  _js('setPitch3d($_tilted)');
                },
              ),
              const SizedBox(height: 6),
              MapButton(
                icon: Icons.add,
                tooltip: context.tr('تكبير', 'Zoom in'),
                onTap: () => _js('zoomBy(1)'),
              ),
              const SizedBox(height: 6),
              MapButton(
                icon: Icons.remove,
                tooltip: context.tr('تصغير', 'Zoom out'),
                onTap: () => _js('zoomBy(-1)'),
              ),
              const SizedBox(height: 6),
              MapButton(
                icon: Icons.fit_screen,
                tooltip: context.tr('عرض الحرم كاملاً', 'Show whole mosque'),
                onTap: () => _js('fit(true)'),
              ),
              if (widget.fix != null) ...[
                const SizedBox(height: 6),
                MapButton(
                  icon: Icons.my_location,
                  tooltip: context.tr('موقعي', 'My location'),
                  onTap: () => _js(
                    'flyTo(${widget.fix!.point.lat},${widget.fix!.point.lon})',
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
