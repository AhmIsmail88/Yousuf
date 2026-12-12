import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/mushaf_qpc_store.dart';
import '../domain/mushaf_qpc.dart';
import '../domain/quran_models.dart';

/// متن صفحة المصحف برسم مجمع الملك فهد: السطور كما في مصحف المدينة المطبوع
/// (١٥ سطراً، والكلمة نفسها في السطر نفسه)، وكل سطر مضبوط على عرض الصفحة.
///
/// كل كلمة عنصر مستقل: اللمس يختار آيتها، والتظليل والإخفاء (وضع الحفظ) على
/// مستوى الآية أو الكلمة.
class QpcPageBody extends StatelessWidget {
  const QpcPageBody({
    super.key,
    required this.page,
    required this.lines,
    required this.mushaf,
    required this.ayahById,
    required this.width,
    required this.height,
    required this.ink,
    required this.numberColor,
    required this.bannerBuilder,
    required this.onAyahTap,
    required this.isMasked,
    this.revealedWords = const {},
    this.playingAyahId,
    this.highlightAyahId,
    this.playingTint,
    this.highlightTint,
    this.revealedTint,
  });

  final int page;
  final List<QpcLine> lines;
  final QpcMushaf mushaf;
  final Map<int, Ayah> ayahById;
  final double width;
  final double height;
  final Color ink;
  final Color numberColor;
  final Widget Function(int surahId, double height) bannerBuilder;
  final void Function(Ayah ayah) onAyahTap;
  final bool Function(int ayahId) isMasked;
  final Map<int, int> revealedWords;
  final int? playingAyahId;
  final int? highlightAyahId;
  final Color? playingTint;
  final Color? highlightTint;
  final Color? revealedTint;

  static const _lineCount = 15;

  /// حجم الخط المحسوب لكل (صفحة، عرض، ارتفاع).
  static final Map<String, double> _fontCache = {};

  static const _arabicDigits = '٠١٢٣٤٥٦٧٨٩';

  static String _number(int n) =>
      n.toString().split('').map((d) => _arabicDigits[int.parse(d)]).join();

  String _tokenText(QpcToken t) {
    if (t.isEnd) return _number(ayahById[t.ayahId]?.number ?? 0);
    final words = mushaf.wordsOf(t.ayahId);
    if (t.word > words.length) return '';
    return words
        .sublist(t.word - 1, (t.word - 1 + t.span).clamp(0, words.length))
        .join(' ');
  }

  TextStyle _style(double size, {Color? color}) => TextStyle(
    fontFamily: QpcMushafStore.fontFamily,
    fontSize: size,
    height: 1.0,
    // صفر صريح: أي تباعد يعطّل ربطات الخط (الألف الخنجرية مع المد وغيرها).
    letterSpacing: 0,
    wordSpacing: 0,
    color: color ?? ink,
  );

  /// أكبر خط تتسع به أطول السطور، ولا يتجاوز ما يسمح به ارتفاع السطر.
  double _fontSize(double lineHeight, TextScaler scaler) {
    final key =
        '$page:${width.round()}:${lineHeight.round()}:${scaler.scale(10)}';
    return _fontCache[key] ??= () {
      var size = lineHeight * 0.58;
      const probe = 40.0;
      var widest = 0.0;
      for (final line in lines) {
        if (line.kind != QpcLineKind.text) continue;
        final painter = TextPainter(
          text: TextSpan(
            text: line.tokens.map(_tokenText).join(' '),
            style: _style(probe),
          ),
          textDirection: TextDirection.rtl,
          textScaler: scaler,
        )..layout();
        widest = math.max(widest, painter.width);
        painter.dispose();
      }
      if (widest > 0) {
        // ٢٪ هامش للمسافات الدنيا بين الكلمات.
        size = math.min(size, probe * width * 0.98 / widest);
      }
      return size;
    }();
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final lineHeight = height / _lineCount;
    final size = _fontSize(lineHeight, scaler);
    final rows = <Widget>[
      for (final line in lines) _line(line, lineHeight, size),
    ];
    // الفاتحة وأول البقرة: سطورها في وسط الصفحة كالمطبوع.
    return SizedBox(
      width: width,
      height: height,
      child: Column(
        mainAxisAlignment: lines.length < _lineCount
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: rows,
      ),
    );
  }

  Widget _line(QpcLine line, double lineHeight, double size) {
    switch (line.kind) {
      case QpcLineKind.blank:
        return SizedBox(height: lineHeight);
      case QpcLineKind.surahBanner:
        return SizedBox(
          height: lineHeight,
          child: Center(child: bannerBuilder(line.surahId!, lineHeight * 0.92)),
        );
      case QpcLineKind.basmala:
        return SizedBox(
          height: lineHeight,
          child: Center(
            child: Text(
              mushaf.basmala,
              textDirection: TextDirection.rtl,
              style: _style(size),
            ),
          ),
        );
      case QpcLineKind.text:
        final words = <Widget>[];
        for (final t in line.tokens) {
          words.add(_word(t, size));
        }
        // سطر قصير جداً (آخر سورة مثلاً في بعض الصفحات): يتوسط بلا تمديد.
        final short = line.tokens.length <= 2;
        if (short || page <= 2) {
          // سطر متوسَّط: مسافات ثابتة، ويُصغَّر إن زاد عن العرض بدل أن يُقصّ.
          return SizedBox(
            height: lineHeight,
            width: width,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  textDirection: TextDirection.rtl,
                  children: [
                    for (var i = 0; i < words.length; i++) ...[
                      if (i > 0) SizedBox(width: size * 0.22),
                      words[i],
                    ],
                  ],
                ),
              ),
            ),
          );
        }
        return SizedBox(
          height: lineHeight,
          width: width,
          child: Row(
            textDirection: TextDirection.rtl,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: words,
          ),
        );
    }
  }

  Widget _word(QpcToken t, double size) {
    final ayah = ayahById[t.ayahId];
    final masked = isMasked(t.ayahId);
    final shown = masked ? revealedWords[t.ayahId] ?? 0 : 0;
    final hiddenWord = masked && !t.isEnd && t.word > shown;
    Color? background;
    if (!hiddenWord) {
      if (t.ayahId == playingAyahId) {
        background = playingTint;
      } else if (t.ayahId == highlightAyahId) {
        background = highlightTint;
      } else if (masked && !t.isEnd) {
        background = revealedTint; // كلمة كُشفت بالتسميع
      }
    }
    final text = Text(
      _tokenText(t),
      textDirection: TextDirection.rtl,
      softWrap: false,
      style: _style(
        size,
        color: hiddenWord ? Colors.transparent : (t.isEnd ? numberColor : ink),
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: ayah == null ? null : () => onAyahTap(ayah),
      child: background == null
          ? text
          : DecoratedBox(
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(size * 0.15),
              ),
              child: text,
            ),
    );
  }
}
