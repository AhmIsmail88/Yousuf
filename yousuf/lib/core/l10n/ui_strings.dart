import 'dart:convert';

import 'package:flutter/services.dart';

/// ترجمات الواجهة للغات غير العربية والإنجليزية (tr, ur, de, fr).
///
/// المفتاح هو النص الإنجليزي في نداء `context.tr` (الوسيط الثاني)، فلا تتغير
/// مواضع الاستدعاء. النصوص ذات المتغيرات تُطابَق بقوالب `{0}` `{1}` (يجوز
/// أن يختلف ترتيبها في الترجمة). ما لا ترجمة له يُعرض بالإنجليزية.
/// الملفات: `assets/l10n/ui_<lang>.json` ← `tools/l10n/build.py`.
/// ترجمة واجهة فقط — القرآن والأذكار والأحاديث تبقى بنصها.
class UiStrings {
  UiStrings._();

  /// اللغات المترجمة (إضافة إلى العربية والإنجليزية).
  static const languages = ['tr', 'ur', 'de', 'fr'];

  static final Map<String, _Table> _tables = {};

  /// يحمّل كل الجداول من الأصول (مرة عند بدء التطبيق).
  static Future<void> load() async {
    for (final lang in languages) {
      try {
        final raw = await rootBundle.loadString('assets/l10n/ui_$lang.json');
        register(lang, (jsonDecode(raw) as Map).cast<String, String>());
      } catch (_) {
        // جدول مفقود: الواجهة تعرض الإنجليزية لهذه اللغة.
      }
    }
  }

  /// يسجّل جدول لغة (للاختبارات أيضاً).
  static void register(String lang, Map<String, String> table) =>
      _tables[lang] = _Table(table);

  /// ترجمة [en] إلى [lang]، أو null إن لم توجد.
  static String? lookup(String lang, String en) => _tables[lang]?.lookup(en);

  /// لغة الواجهة الحالية — يضبطها التطبيق عند بناء MaterialApp، لنصوص النماذج
  /// التي لا تصلها BuildContext (أسماء الطرق والمؤذنين والمناسبات…).
  static String language = 'ar';

  /// [en] بلغة الواجهة غير العربية. ما لا ترجمة له: الأردية تعرض [ar] (أسماء
  /// الأعلام بالحرف العربي أقرب لقارئها)، وغيرها الإنجليزية.
  static String localize(String en, {String? ar}) {
    if (language == 'en') return en;
    final translated = lookup(language, en);
    if (translated != null) return translated;
    if (language == 'ur' && ar != null) return ar;
    return en;
  }
}

class _Table {
  _Table(this._exact) {
    final placeholder = RegExp(r'\{(\d+)\}');
    for (final entry in _exact.entries) {
      final key = entry.key;
      final marks = placeholder.allMatches(key).toList();
      if (marks.isEmpty) continue;
      final pattern = StringBuffer('^');
      final order = <int>[];
      var last = 0;
      for (final m in marks) {
        pattern
          ..write(RegExp.escape(key.substring(last, m.start)))
          ..write('(.*?)');
        order.add(int.parse(m.group(1)!));
        last = m.end;
      }
      pattern
        ..write(RegExp.escape(key.substring(last)))
        ..write(r'$');
      _templates.add((
        RegExp(pattern.toString(), dotAll: true),
        order,
        entry.value,
      ));
    }
    // القالب الذي يبدأ بنص ثابت يسبق ما يبدأ بمتغير («in {0}» قبل «{0} min»
    // لـ «in 2 h 32 min»)، ثم الأطول نصاً ثابتاً (الأكثر تحديداً).
    _templates.sort((a, b) {
      final prefixA = a.$1.pattern.startsWith('^(') ? 0 : 1;
      final prefixB = b.$1.pattern.startsWith('^(') ? 0 : 1;
      if (prefixA != prefixB) return prefixB.compareTo(prefixA);
      return _literalLength(b.$1).compareTo(_literalLength(a.$1));
    });
  }

  static int _literalLength(RegExp r) =>
      r.pattern.replaceAll('(.*?)', '').length;

  final Map<String, String> _exact;
  final List<(RegExp, List<int>, String)> _templates = [];
  final Map<String, String?> _cache = {};

  String? lookup(String en) {
    final exact = _exact[en];
    if (exact != null) return exact;
    return _cache.putIfAbsent(en, () {
      for (final (pattern, order, value) in _templates) {
        final m = pattern.firstMatch(en);
        if (m == null) continue;
        var out = value;
        for (var i = 0; i < order.length; i++) {
          out = out.replaceAll('{${order[i]}}', m.group(i + 1)!);
        }
        return out;
      }
      return null;
    });
  }
}
