import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../../adhkar/presentation/adhkar_screen.dart' show DhikrCard;
import '../domain/haramain_data.dart';
import '../domain/rite_trackers.dart';
import 'guide_widgets.dart';
import 'official_map.dart';
import 'services_screen.dart' show MapScreen;
import 'haramain_providers.dart';

enum RiteKind { tawaf, sai }

/// مرافق الطواف أو السعي: يوجّه إلى نقطة البداية، ثم يعدّ الأشواط آلياً من
/// الموقع (مع تصحيح يدوي دائماً)، ويعرض أذكار الموضع من «حصن المسلم».
class RiteScreen extends ConsumerStatefulWidget {
  const RiteScreen({super.key, required this.kind});
  final RiteKind kind;

  @override
  ConsumerState<RiteScreen> createState() => _RiteScreenState();
}

class _RiteScreenState extends ConsumerState<RiteScreen> {
  TawafCounter? _tawaf;
  SaiCounter? _sai;
  bool _started = false;
  bool _auto = true;

  /// آخر موضع معروف في الطواف (للاهتزاز عند بلوغ الحجر الأسود أو الركن اليماني).
  TawafSpot? _spot;

  bool get _isTawaf => widget.kind == RiteKind.tawaf;

  int get _laps => (_isTawaf ? _tawaf?.laps : _sai?.laps) ?? 0;

  void _ensureCounters(HaramMosque m) {
    if (_isTawaf && _tawaf == null && m.hasTawaf) {
      _tawaf = TawafCounter(TawafGeometry.of(m));
    }
    if (!_isTawaf && _sai == null && m.hasSai) {
      _sai = SaiCounter(safa: m.safa!, marwa: m.marwa!);
    }
  }

  void _onFix(PositionFix fix) {
    final t = _tawaf;
    if (_started && t != null && fix.accuracy <= kRiteMaxAccuracyMeters) {
      final spot = t.geometry.spotAt(fix.point);
      if (spot != _spot) {
        if (spot == TawafSpot.blackStone || spot == TawafSpot.yemeni) {
          HapticFeedback.mediumImpact();
        }
        setState(() => _spot = spot);
      }
    }
    if (!_started || !_auto) return;
    final completed = _isTawaf
        ? _tawaf!.update(fix.point, fix.accuracy)
        : _sai!.update(fix.point, fix.accuracy);
    if (completed) {
      HapticFeedback.heavyImpact();
      setState(() {});
    }
  }

  void _adjust(int delta) {
    setState(() {
      _isTawaf ? _tawaf!.adjust(delta) : _sai!.adjust(delta);
    });
    HapticFeedback.selectionClick();
  }

  void _reset() => setState(() {
    _tawaf?.reset();
    _sai?.reset();
    _started = false;
    _spot = null;
  });

  @override
  Widget build(BuildContext context) {
    final mosque = ref.watch(haramainDataProvider).value?.makkah;
    final position = ref.watch(livePositionProvider);
    final fix = position is PositionReady ? position.fix : null;
    ref.listen(livePositionProvider, (_, next) {
      if (next is PositionReady) _onFix(next.fix);
    });
    final title = _isTawaf
        ? context.tr('الطواف', 'Tawaf')
        : context.tr('السعي', 'Sa\'i');
    if (mosque == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    _ensureCounters(mosque);
    final start = _isTawaf ? mosque.blackStone! : mosque.safa!;
    final done = _laps >= kRiteLaps;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (_started)
            IconButton(
              tooltip: context.tr('البدء من جديد', 'Start over'),
              icon: const Icon(Icons.restart_alt),
              onPressed: _reset,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (!_started) ...[
            Text(
              _isTawaf
                  ? context.tr(
                      'اتجه إلى خط بداية الطواف المحاذي للحجر الأسود، ثم اضغط «ابدأ».',
                      'Head to the Tawaf start line facing the Black Stone, then tap “Start”.',
                    )
                  : context.tr(
                      'اتجه إلى الصفا، ثم اضغط «ابدأ».',
                      'Head to Safa, then tap “Start”.',
                    ),
              style: text.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            HeadingBuilder(
              haramKey: 'makkah',
              builder: (context, heading) => TargetArrow(
                heading: heading,
                fix: fix,
                target: start,
                size: 180,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => setState(() {
                _started = true;
                if (fix != null) _onFix(fix);
              }),
              icon: const Icon(Icons.play_arrow),
              label: Text(context.tr('ابدأ', 'Start')),
            ),
          ] else ...[
            _LapCounter(laps: _laps, done: done),
            const SizedBox(height: 8),
            Text(
              done
                  ? (_isTawaf
                        ? context.tr(
                            'اكتملت الأشواط السبعة',
                            'All seven laps completed',
                          )
                        : context.tr(
                            'اكتملت الأشواط السبعة — انتهيت عند المروة',
                            'All seven laps completed — you finish at Marwah',
                          ))
                  : _isTawaf
                  ? context.digits(
                      context.tr('الشوط ${_laps + 1}', 'Lap ${_laps + 1}'),
                    )
                  : context.digits(
                      _sai!.headingToMarwa
                          ? context.tr(
                              'الشوط ${_laps + 1}: إلى المروة',
                              'Lap ${_laps + 1}: towards Marwah',
                            )
                          : context.tr(
                              'الشوط ${_laps + 1}: إلى الصفا',
                              'Lap ${_laps + 1}: towards Safa',
                            ),
                    ),
              textAlign: TextAlign.center,
              style: text.titleLarge,
            ),
            const SizedBox(height: 12),
            ..._current(context, fix),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filledTonal(
                  tooltip: context.tr('إنقاص شوط', 'Remove a lap'),
                  onPressed: _laps > 0 ? () => _adjust(-1) : null,
                  icon: const Icon(Icons.remove),
                ),
                const SizedBox(width: 16),
                FilledButton.icon(
                  onPressed: done ? null : () => _adjust(1),
                  icon: const Icon(Icons.add),
                  label: Text(context.tr('أتممت شوطاً', 'Lap done')),
                ),
              ],
            ),
            SwitchListTile(
              value: _auto,
              onChanged: (v) => setState(() => _auto = v),
              title: Text(
                context.tr('العدّ الآلي من الموقع', 'Auto-count from location'),
              ),
              subtitle: Text(
                fix == null
                    ? context.tr('في انتظار الموقع…', 'Waiting for location…')
                    : fix.accuracy > kRiteMaxAccuracyMeters
                    ? context.digits(
                        context.tr(
                          'الإشارة ضعيفة (± ${fix.accuracy.round()} م) — العدّ متوقف، استخدم الزر',
                          'Weak signal (± ${fix.accuracy.round()} m) — paused, use the button',
                        ),
                      )
                    : context.tr(
                        'يعمل — راجعه دائماً، والعدّ اليدوي هو المعتمد عند الشك',
                        'On — always double-check; trust your own count when in doubt',
                      ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          OfficialHaramMap(
            haramKey: 'makkah',
            fix: fix,
            target: _started ? null : start,
            height: 260,
            interactive: false,
            onOpen: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MapScreen(
                  haramKey: 'makkah',
                  target: _started ? null : start,
                ),
              ),
            ),
          ),
          if (!_started) ...[
            const SizedBox(height: 16),
            ..._current(context, fix),
          ],
          const SizedBox(height: 12),
          Text(
            context.tr(
              'يظهر ذكر كل موضع حين تبلغه: عند الحجر الأسود، وبين الركن اليماني والحجر الأسود، '
                  'وعلى الصفا والمروة؛ وفي بقية الطواف والسعي أذكار عامة من «حصن المسلم». '
                  'تحديد الموضع والعدّ الآلي مساعدان فقط وقد يخطئان داخل المبنى أو في الأدوار العليا.',
              'Each place shows its dhikr when you reach it: the Black Stone, between the Yemeni Corner '
                  'and the Black Stone, and Safa and Marwah; elsewhere general adhkar from Hisn al-Muslim. '
                  'Place detection and auto-counting are only aids and may be wrong indoors or on upper floors.',
            ),
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }

  /// موضع الطائف أو الساعي الآن، وذكر هذا الموضع وحده.
  List<Widget> _current(BuildContext context, PositionFix? fix) {
    final RitePlace place;
    if (_isTawaf) {
      final t = _tawaf;
      final known =
          _started &&
          fix != null &&
          t != null &&
          fix.accuracy <= kRiteMaxAccuracyMeters;
      final spot = !_started
          ? TawafSpot.blackStone
          : (known ? t.geometry.spotAt(fix.point) : null);
      place = switch (spot) {
        TawafSpot.blackStone => RitePlace.blackStone,
        TawafSpot.yemeni => RitePlace.yemeni,
        TawafSpot.yemeniToBlackStone => RitePlace.yemeniToBlackStone,
        TawafSpot.lap => RitePlace.lap,
        null => RitePlace.unknown,
      };
    } else {
      final s = _sai;
      final atEnd =
          !_started ||
          (fix != null &&
              s != null &&
              fix.accuracy <= kRiteMaxAccuracyMeters &&
              s.atEnd(fix.point));
      place = atEnd ? RitePlace.safaMarwa : RitePlace.saiWay;
    }
    final slugs = switch (place) {
      RitePlace.blackStone => const [RiteAdhkar.blackStone],
      RitePlace.yemeni ||
      RitePlace.yemeniToBlackStone => const [RiteAdhkar.yemeniToBlackStone],
      RitePlace.safaMarwa => const [RiteAdhkar.safaMarwa],
      _ => const [RiteAdhkar.generalTasbih, RiteAdhkar.generalIstighfar],
    };
    return [
      if (_started)
        PlaceBanner(place: place)
      else
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            _isTawaf
                ? context.tr(
                    'ذكر بداية الطواف عند الحجر الأسود',
                    'Dhikr at the start of Tawaf, at the Black Stone',
                  )
                : context.tr(
                    'ذكر الوقوف على الصفا والمروة',
                    'Dhikr while standing on Safa and Marwah',
                  ),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      if (place == RitePlace.blackStone) const BlackStoneDhikr(),
      for (final slug in slugs) ...[
        ...ref
            .watch(riteAdhkarProvider(slug))
            .maybeWhen(
              data: (items) => [
                for (final d in items)
                  DhikrCard(
                    text: d.text,
                    repeat: d.repeatCount,
                    progressKey: 'rite-${d.id}',
                    source: d.source,
                    virtue: d.virtue,
                    instruction: d.instruction,
                    translation: d.translationEn,
                    transliteration: d.transliterationEn,
                  ),
              ],
              orElse: () => const <Widget>[],
            ),
      ],
    ];
  }
}

/// مواضع الطواف والسعي في الواجهة.
enum RitePlace {
  blackStone,
  yemeni,
  yemeniToBlackStone,
  lap,
  unknown,
  safaMarwa,
  saiWay,
}

/// شريط بارز بموضع المستخدم الآن.
class PlaceBanner extends StatelessWidget {
  const PlaceBanner({super.key, required this.place});
  final RitePlace place;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (
      IconData icon,
      String title,
      String? hint,
      bool strong,
    ) = switch (place) {
      RitePlace.blackStone => (
        Icons.flag_circle,
        context.tr('أنت عند الحجر الأسود', 'You are at the Black Stone'),
        null,
        true,
      ),
      RitePlace.yemeni => (
        Icons.location_on,
        context.tr('وصلت إلى الركن اليماني', 'You reached the Yemeni Corner'),
        null,
        true,
      ),
      RitePlace.yemeniToBlackStone => (
        Icons.trending_flat,
        context.tr(
          'بين الركن اليماني والحجر الأسود',
          'Between the Yemeni Corner and the Black Stone',
        ),
        null,
        true,
      ),
      RitePlace.lap => (
        Icons.autorenew,
        context.tr('أذكار عامة أثناء الطواف', 'General adhkar during Tawaf'),
        context.tr(
          'يظهر الذكر الخاص حين تبلغ الركن اليماني والحجر الأسود',
          'The special dhikr appears at the Yemeni Corner and the Black Stone',
        ),
        false,
      ),
      RitePlace.unknown => (
        Icons.location_searching,
        context.tr('في انتظار موقع أدق', 'Waiting for a more precise location'),
        context.tr(
          'تظهر أذكار المواضع حين تتحسّن الإشارة',
          'Place-specific adhkar appear when the signal improves',
        ),
        false,
      ),
      RitePlace.safaMarwa => (
        Icons.landscape,
        context.tr('أنت على الصفا أو المروة', 'You are on Safa or Marwah'),
        null,
        true,
      ),
      RitePlace.saiWay => (
        Icons.swap_vert,
        context.tr('أذكار عامة أثناء السعي', 'General adhkar during Sa\'i'),
        context.tr(
          'يظهر ذكر الصفا والمروة حين تبلغهما',
          'The dhikr of Safa and Marwah appears when you reach them',
        ),
        false,
      ),
    };
    return Card(
      color: strong ? scheme.primaryContainer : scheme.surfaceContainerHigh,
      child: ListTile(
        leading: Icon(
          icon,
          size: 32,
          color: strong ? scheme.onPrimaryContainer : scheme.primary,
        ),
        title: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: strong ? scheme.onPrimaryContainer : null,
          ),
        ),
        subtitle: hint == null ? null : Text(hint),
      ),
    );
  }
}

/// ذكر استلام الحجر الأسود كما طلبه صاحب التطبيق: «بسم الله، والله أكبر».
/// يُعرض قبل حديث التكبير من «حصن المسلم».
class BlackStoneDhikr extends StatelessWidget {
  const BlackStoneDhikr({super.key});

  @override
  Widget build(BuildContext context) => const DhikrCard(
    text: 'بِسْمِ اللَّهِ، وَاللَّهُ أَكْبَرُ',
    repeat: 1,
    progressKey: 'rite-black-stone-bismillah',
    transliteration: 'Bismillāh, wallāhu akbar',
    translation: 'In the name of Allah, and Allah is the Greatest.',
  );
}

class _LapCounter extends StatelessWidget {
  const _LapCounter({required this.laps, required this.done});
  final int laps;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SizedBox(
        width: 190,
        height: 190,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: laps / kRiteLaps,
              strokeWidth: 12,
              backgroundColor: scheme.surfaceContainerHighest,
              color: done ? scheme.tertiary : scheme.primary,
            ),
            Center(
              child: Text(
                context.digits('$laps / $kRiteLaps'),
                style: Theme.of(context).textTheme.displaySmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
