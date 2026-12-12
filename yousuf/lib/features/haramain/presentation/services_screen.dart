import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../domain/haramain_data.dart';
import '../domain/haramain_official.dart';
import 'guide_widgets.dart';
import 'haramain_providers.dart';
import 'haramain_screen.dart' show GuideScreen;
import 'map3d.dart';
import 'official_map.dart';

/// مجموعات الخدمات في القائمة (كل مجموعة فئة أو أكثر من الخريطة الرسمية).
List<(String, IconData, Set<int>)> serviceGroups(BuildContext context) => [
  (
    context.tr('دورات المياه', 'Restrooms'),
    Icons.wc,
    {PoiCategory.restrooms, PoiCategory.accessibleToilets},
  ),
  (
    context.tr('المراكز الصحية', 'Health centres'),
    Icons.local_hospital,
    {PoiCategory.health},
  ),
  (
    context.tr('حفظ الأمتعة', 'Luggage storage'),
    Icons.luggage,
    {PoiCategory.luggage},
  ),
  (
    context.tr('العربات', 'Wheelchairs & carts'),
    Icons.accessible,
    {PoiCategory.wheelchairs, PoiCategory.carts},
  ),
  (
    context.tr('رعاية الأطفال', 'Child care'),
    Icons.child_care,
    {PoiCategory.children},
  ),
  (
    context.tr('المصليات', 'Prayer areas'),
    Icons.mosque,
    {PoiCategory.prayerHalls, PoiCategory.disabledPrayer},
  ),
  (
    context.tr('خدمات أخرى', 'Other services'),
    Icons.info_outline,
    {PoiCategory.services, PoiCategory.escalators},
  ),
  (
    context.tr('المعالم', 'Landmarks'),
    Icons.star_outline,
    {
      PoiCategory.kaaba,
      PoiCategory.landmarks,
      PoiCategory.rawdah,
      PoiCategory.baqi,
    },
  ),
];

/// الخدمات القريبة: مجموعة ← قائمة مرتبة بالمسافة ← توجيه.
class ServicesScreen extends ConsumerStatefulWidget {
  const ServicesScreen({super.key, required this.haramKey});
  final String haramKey;

  @override
  ConsumerState<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends ConsumerState<ServicesScreen> {
  int _group = 0;

  @override
  Widget build(BuildContext context) {
    final official = ref
        .watch(officialHaramainProvider)
        .value?[widget.haramKey];
    final position = ref.watch(livePositionProvider);
    final fix = position is PositionReady ? position.fix : null;
    final groups = serviceGroups(context);
    final available = [
      for (final g in groups)
        if (official?.pois.any((p) => g.$3.contains(p.category)) ?? false) g,
    ];
    final group = available.isEmpty
        ? null
        : available[_group.clamp(0, available.length - 1)];
    final items = [
      for (final p in official?.pois ?? const <HaramPoi>[])
        if (group != null && group.$3.contains(p.category)) p,
    ];
    if (fix != null) {
      items.sort(
        (a, b) => distanceMeters(
          fix.point,
          a.position,
        ).compareTo(distanceMeters(fix.point, b.position)),
      );
    }
    final language = context.uiLanguage;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('الخدمات القريبة', 'Nearby services')),
      ),
      body: official == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                SizedBox(
                  height: 56,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    children: [
                      for (var i = 0; i < available.length; i++)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            avatar: Icon(available[i].$2, size: 18),
                            label: Text(available[i].$1),
                            selected: i == _group,
                            onSelected: (_) => setState(() => _group = i),
                          ),
                        ),
                    ],
                  ),
                ),
                if (fix != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        context.tr(
                          'مرتبة من الأقرب إليك',
                          'Sorted by distance',
                        ),
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                  ),
                Expanded(
                  child: ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final p = items[i];
                      final (icon, color) = poiStyle(p.category);
                      final name = context.digits(p.name(language));
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: color,
                          child: Icon(icon, color: Colors.white, size: 20),
                        ),
                        title: Text(name),
                        subtitle: fix == null
                            ? null
                            : Text(
                                formatDistance(
                                  context,
                                  distanceMeters(fix.point, p.position),
                                ),
                              ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => GuideScreen(
                              haramKey: widget.haramKey,
                              title: name,
                              target: p.position,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Text(
                    context.tr(
                      'المصدر: الخريطة التفاعلية للهيئة العامة للعناية بشؤون المسجد الحرام والمسجد النبوي.',
                      'Source: the interactive map of the General Authority for the Affairs of the Two Holy Mosques.',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
    );
  }
}

/// الخريطة بملء الشاشة: ثلاثية الأبعاد (كخريطة الهيئة)، وتعود إلى المسطّحة
/// إن تعذّر WebGL. الضغط على نقطة يبدأ التوجيه إليها.
class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key, required this.haramKey, this.target, this.title});
  final String haramKey;
  final GeoPoint? target;
  final String? title;

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  bool _use3d = true;

  void _openPoi(HaramPoi p) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => GuideScreen(
        haramKey: widget.haramKey,
        title: context.digits(p.name(context.uiLanguage)),
        target: p.position,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final position = ref.watch(livePositionProvider);
    final fix = position is PositionReady ? position.fix : null;
    final mosque = ref
        .watch(haramainDataProvider)
        .value
        ?.mosques[widget.haramKey];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title ??
              (mosque == null
                  ? ''
                  : (context.isArabic ? mosque.nameAr : mosque.nameEn)),
        ),
        actions: [
          IconButton(
            tooltip: _use3d
                ? context.tr('الخريطة المسطّحة', 'Flat map')
                : context.tr('الخريطة ثلاثية الأبعاد', '3D map'),
            icon: Icon(_use3d ? Icons.layers_outlined : Icons.view_in_ar),
            onPressed: () => setState(() => _use3d = !_use3d),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _use3d
            ? Haram3DMap(
                haramKey: widget.haramKey,
                fix: fix,
                target: widget.target,
                onPoiTap: _openPoi,
                onFallback: () {
                  if (mounted) setState(() => _use3d = false);
                },
              )
            : LayoutBuilder(
                builder: (context, box) => OfficialHaramMap(
                  haramKey: widget.haramKey,
                  fix: fix,
                  target: widget.target,
                  height: box.maxHeight,
                  onPoiTap: _openPoi,
                ),
              ),
      ),
    );
  }
}
