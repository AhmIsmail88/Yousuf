import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../domain/haramain_data.dart';
import 'guide_widgets.dart';
import 'official_map.dart';
import 'services_screen.dart';
import 'haramain_providers.dart';
import 'rite_screen.dart';

/// خريطة الهيئة العامة للعناية بشؤون المسجد الحرام والمسجد النبوي التفاعلية.
Uri officialMapUri(String haramKey, {required bool arabic}) => Uri.parse(
  'https://maps.alharamain.gov.sa/navQ/default-kiosk/'
  '${haramKey == 'makkah' ? 3 : 2}?lang=${arabic ? 'ar' : 'en'}',
);

/// قسم «الحرمان»: الأبواب، حفظ المكان، الطواف والسعي.
class HaramainScreen extends ConsumerWidget {
  const HaramainScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(haramainDataProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('الحرمان الشريفان', 'The Two Holy Mosques')),
      ),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (data) => _HaramainBody(data: data),
      ),
    );
  }
}

class _HaramainBody extends ConsumerWidget {
  const _HaramainBody({required this.data});
  final HaramainData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = ref.watch(selectedHaramProvider);
    final mosque = data.mosques[key]!;
    final position = ref.watch(livePositionProvider);
    final fix = position is PositionReady ? position.fix : null;
    final spots = ref.watch(savedSpotsProvider);
    final arabic = context.isArabic;
    final text = Theme.of(context).textTheme;
    final gates = ref.watch(haramGatesProvider(key));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        SegmentedButton<String>(
          segments: [
            for (final m in data.mosques.values)
              ButtonSegment(
                value: m.key,
                label: Text(arabic ? m.nameAr : m.nameEn),
              ),
          ],
          selected: {key},
          onSelectionChanged: (s) =>
              ref.read(selectedHaramProvider.notifier).select(s.first),
        ),
        const SizedBox(height: 12),
        _StatusCard(mosque: mosque, position: position, gates: gates),
        const SizedBox(height: 12),
        OfficialHaramMap(
          haramKey: key,
          fix: fix,
          height: 300,
          interactive: false,
          onOpen: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => MapScreen(haramKey: key)),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          context.tr(
            'افتح الخريطة لتكبّر بإصبعين وتختار الدور، واضغط أي باب أو خدمة للتوجّه إليها.',
            'Open the map to pinch-zoom and pick a floor; tap any gate or service to be guided to it.',
          ),
          style: text.bodySmall,
        ),
        const SizedBox(height: 8),
        _Tile(
          icon: Icons.door_front_door_outlined,
          title: context.tr('توجّه إلى باب', 'Go to a gate'),
          subtitle: context.digits(
            context.tr(
              '${gates.length} باباً وبوابة — بالرقم أو الاسم',
              '${gates.length} gates — by number or name',
            ),
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => GatesScreen(haramKey: key)),
          ),
        ),
        _Tile(
          icon: Icons.room_service_outlined,
          title: context.tr('الخدمات القريبة', 'Nearby services'),
          subtitle: context.tr(
            'دورات المياه، المراكز الصحية، حفظ الأمتعة، العربات…',
            'Restrooms, health centres, luggage, wheelchairs…',
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ServicesScreen(haramKey: key),
            ),
          ),
        ),
        if (mosque.hasTawaf)
          _Tile(
            icon: Icons.autorenew,
            title: context.tr('الطواف', 'Tawaf'),
            subtitle: context.tr(
              'توجيه إلى خط الحجر الأسود وعدّ الأشواط مع أذكارها',
              'Guidance to the Black Stone line, lap counting and its adhkar',
            ),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const RiteScreen(kind: RiteKind.tawaf),
              ),
            ),
          ),
        if (mosque.hasSai)
          _Tile(
            icon: Icons.swap_vert,
            title: context.tr('السعي', 'Sa\'i'),
            subtitle: context.tr(
              'من الصفا إلى المروة — عدّ الأشواط مع أذكارها',
              'From Safa to Marwah — lap counting and its adhkar',
            ),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const RiteScreen(kind: RiteKind.sai),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                context.tr('أماكني المحفوظة', 'My saved places'),
                style: text.titleMedium,
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: fix == null
                  ? null
                  : () => _saveSpot(context, ref, fix),
              icon: const Icon(Icons.add_location_alt_outlined),
              label: Text(context.tr('احفظ مكاني', 'Save my spot')),
            ),
          ],
        ),
        if (spots.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              context.tr(
                'احفظ مكان عائلتك أو فندقك أو رفّ حذائك، ثم ارجع إليه بالسهم.',
                'Save where your family, hotel or shoe rack is, then follow the arrow back.',
              ),
              style: text.bodySmall,
            ),
          ),
        for (final spot in spots)
          Card(
            child: ListTile(
              leading: const Icon(Icons.place_outlined),
              title: Text(spot.label),
              subtitle: Text(
                fix == null
                    ? context.formatDate(spot.savedAt)
                    : formatDistance(
                        context,
                        distanceMeters(fix.point, spot.point),
                      ),
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => GuideScreen(
                    haramKey: key,
                    title: spot.label,
                    target: spot.point,
                  ),
                ),
              ),
              trailing: IconButton(
                tooltip: context.tr('حذف', 'Delete'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () =>
                    ref.read(savedSpotsProvider.notifier).remove(spot),
              ),
            ),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => launchUrl(
            officialMapUri(key, arabic: arabic),
            mode: LaunchMode.externalApplication,
          ),
          icon: const Icon(Icons.map_outlined),
          label: Text(
            context.tr(
              'الخريطة التفاعلية الرسمية للهيئة (بالأدوار)',
              'Official interactive map (with floors)',
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          context.tr(
            'الموقع داخل المبنى المسقوف تقريبي، ولا يميّز الأدوار — اختر دورك من الخريطة واعتمد على أرقام الأبواب واللوحات. '
                'موقعك لا يغادر جهازك.\nخرائط الأدوار والأبواب والخدمات: الهيئة العامة للعناية بشؤون المسجد الحرام والمسجد النبوي. الكعبة والمسعى: © مساهمو OpenStreetMap (ODbL).',
            'Indoors, location is approximate and floors are not detected — pick your floor on the map and rely on gate numbers and signs. '
                'Your location never leaves your device.\nFloor maps, gates and services: General Authority for the Affairs of the Two Holy Mosques. Kaaba and Mas‘a: © OpenStreetMap contributors (ODbL).',
          ),
          style: text.bodySmall,
        ),
      ],
    );
  }

  Future<void> _saveSpot(
    BuildContext context,
    WidgetRef ref,
    PositionFix fix,
  ) async {
    final controller = TextEditingController();
    final fallback = context.tr('مكاني', 'My spot');
    final label = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('احفظ مكاني', 'Save my spot')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: context.tr(
              'مثلاً: مكان العائلة، الفندق، رفّ الحذاء ٢٣٤',
              'e.g. Family spot, hotel, shoe rack 234',
            ),
          ),
          onSubmitted: (v) => Navigator.pop(dialogContext, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: Text(context.tr('حفظ', 'Save')),
          ),
        ],
      ),
    );
    if (label == null) return;
    final now = DateTime.now();
    await ref
        .read(savedSpotsProvider.notifier)
        .add(
          SavedSpot(
            label: label.trim().isEmpty ? fallback : label.trim(),
            point: fix.point,
            savedAt: now,
          ),
        );
  }
}

class _StatusCard extends ConsumerWidget {
  const _StatusCard({
    required this.mosque,
    required this.position,
    required this.gates,
  });
  final HaramMosque mosque;
  final LivePosition position;
  final List<HaramGate> gates;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (IconData icon, String line) = switch (position) {
      PositionWaiting() => (
        Icons.my_location,
        context.tr('جارٍ تحديد موقعك…', 'Finding your location…'),
      ),
      PositionDenied() => (
        Icons.location_disabled,
        context.tr(
          'لم يُسمح بالوصول إلى الموقع — القوائم والخريطة تعمل بدونه.',
          'Location permission denied — lists and map still work.',
        ),
      ),
      PositionUnavailable() => (
        Icons.location_off,
        context.tr(
          'تعذّر تحديد الموقع — فعّل خدمة الموقع.',
          'Location unavailable — turn on location services.',
        ),
      ),
      PositionReady(:final fix) => _describe(context, fix),
    };
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(line),
        trailing: position is PositionDenied || position is PositionUnavailable
            ? TextButton(
                onPressed: () =>
                    ref.read(livePositionProvider.notifier).retry(),
                child: Text(context.tr('إعادة', 'Retry')),
              )
            : null,
      ),
    );
  }

  (IconData, String) _describe(BuildContext context, PositionFix fix) {
    final d = distanceMeters(fix.point, mosque.center);
    final name = context.isArabic ? mosque.nameAr : mosque.nameEn;
    if (d > 3000) {
      return (
        Icons.public,
        context.tr(
          'أنت على بُعد ${formatDistance(context, d)} من $name',
          'You are ${formatDistance(context, d)} from $name',
        ),
      );
    }
    HaramGate? gate;
    var best = double.infinity;
    for (final g in gates) {
      if (g.plaza) continue;
      final dd = distanceMeters(fix.point, g.position);
      if (dd < best) {
        best = dd;
        gate = g;
      }
    }
    if (gate == null) {
      return (Icons.my_location, formatDistance(context, d));
    }
    return (
      Icons.door_front_door_outlined,
      context.tr(
        'أقرب باب إليك: ${gateTitle(context, gate)} — ${formatDistance(context, distanceMeters(fix.point, gate.position))}',
        'Nearest gate: ${gateTitle(context, gate)} — ${formatDistance(context, distanceMeters(fix.point, gate.position))}',
      ),
    );
  }
}

/// عنوان الباب: «باب الفتح (٤٥)» أو «باب ٤٥».
String gateTitle(BuildContext context, HaramGate gate) {
  if (gate.names.isNotEmpty) {
    final lang = context.uiLanguage;
    final n = gate.names[lang] ?? gate.names['en'] ?? gate.names['ar']!;
    return context.digits(n);
  }
  final name = context.isArabic ? gate.arabicName : gate.englishName;
  final number = gate.number?.replaceAll(',', '، ');
  if (name != null && number != null) {
    return context.digits('$name ($number)');
  }
  if (name != null) return name;
  return context.digits(
    gate.plaza
        ? context.tr('بوابة $number', 'Gate $number')
        : context.tr('باب $number', 'Gate $number'),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}

/// قائمة الأبواب مع البحث والمسافة.
class GatesScreen extends ConsumerStatefulWidget {
  const GatesScreen({super.key, required this.haramKey});
  final String haramKey;

  @override
  ConsumerState<GatesScreen> createState() => _GatesScreenState();
}

class _GatesScreenState extends ConsumerState<GatesScreen> {
  String _query = '';

  static const _arabicDigits = '٠١٢٣٤٥٦٧٨٩';

  String _normalize(String s) {
    final b = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      final i = _arabicDigits.indexOf(ch);
      b.write(i >= 0 ? '$i' : ch);
    }
    return b.toString().trim();
  }

  @override
  Widget build(BuildContext context) {
    final position = ref.watch(livePositionProvider);
    final fix = position is PositionReady ? position.fix : null;
    final q = _normalize(_query);
    final gates = [
      for (final g in ref.watch(haramGatesProvider(widget.haramKey)))
        if (q.isEmpty || _matches(g, q)) g,
    ];
    if (fix != null && q.isEmpty) {
      gates.sort(
        (a, b) => distanceMeters(
          fix.point,
          a.position,
        ).compareTo(distanceMeters(fix.point, b.position)),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('الأبواب', 'Gates'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: context.tr(
                  'رقم الباب أو اسمه',
                  'Gate number or name',
                ),
              ),
              keyboardType: TextInputType.text,
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          if (fix != null && q.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  context.tr('مرتبة من الأقرب إليك', 'Sorted by distance'),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ),
          Expanded(
            child: ListView.builder(
              itemCount: gates.length,
              itemBuilder: (context, i) {
                final g = gates[i];
                final subtitle = [
                  if (g.plaza)
                    context.tr('بوابة ساحة خارجية', 'Outer plaza gate'),
                  for (final l in g.levels) levelName(context, l),
                  if (fix != null)
                    formatDistance(
                      context,
                      distanceMeters(fix.point, g.position),
                    ),
                ].join(' · ');
                return ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      context.digits((g.number ?? '•').split(',').first),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  title: Text(gateTitle(context, g)),
                  subtitle: subtitle.isEmpty ? null : Text(subtitle),
                  // GPS داخل الحرمين وحولهما قد ينحرف عشرات الأمتار: من يقف
                  // عند باب يعرفه يصحّح موقعه به.
                  trailing: IconButton(
                    tooltip: context.tr(
                      'أنا عند هذا الباب',
                      "I'm at this gate",
                    ),
                    icon: const Icon(Icons.my_location),
                    onPressed: () {
                      ref
                          .read(livePositionProvider.notifier)
                          .calibrate(g.position);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            context.tr(
                              'صُحّح موقعك على ${gateTitle(context, g)}',
                              'Location set to ${gateTitle(context, g)}',
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => GuideScreen(
                        haramKey: widget.haramKey,
                        title: gateTitle(context, g),
                        target: g.position,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  bool _matches(HaramGate g, String q) {
    final number = g.number;
    if (RegExp(r'^\d+$').hasMatch(q) && number != null) {
      return number.split(',').contains(q);
    }
    return _normalize(g.searchText).contains(q);
  }
}

/// التوجيه إلى نقطة: سهم + مسافة + خريطة.
class GuideScreen extends ConsumerWidget {
  const GuideScreen({
    super.key,
    required this.haramKey,
    required this.title,
    required this.target,
  });

  final String haramKey;
  final String title;
  final GeoPoint target;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mosque = ref.watch(haramainDataProvider).value?.mosques[haramKey];
    final position = ref.watch(livePositionProvider);
    final fix = position is PositionReady ? position.fix : null;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (position is PositionDenied || position is PositionUnavailable)
            Card(
              child: ListTile(
                leading: const Icon(Icons.location_disabled),
                title: Text(
                  context.tr(
                    'التوجيه يحتاج إلى خدمة الموقع.',
                    'Guidance needs location services.',
                  ),
                ),
                trailing: TextButton(
                  onPressed: () =>
                      ref.read(livePositionProvider.notifier).retry(),
                  child: Text(context.tr('إعادة', 'Retry')),
                ),
              ),
            )
          else
            HeadingBuilder(
              haramKey: haramKey,
              builder: (context, heading) =>
                  TargetArrow(heading: heading, fix: fix, target: target),
            ),
          const SizedBox(height: 16),
          if (mosque != null)
            OfficialHaramMap(
              haramKey: haramKey,
              fix: fix,
              target: target,
              height: 300,
              interactive: false,
              onOpen: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MapScreen(
                    haramKey: haramKey,
                    target: target,
                    title: title,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              'أمسك الهاتف أفقياً أمامك. السهم تقريبي داخل المبنى.',
              'Hold the phone flat in front of you. The arrow is approximate indoors.',
            ),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
