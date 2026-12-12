/// التلاوات الكاملة: ملف MP3 لكل سورة لكل قارئ، على Hugging Face
/// (`datasets/Ahm20/yousuf-quran-audio/<المعرّف>/001.mp3`). تُبثّ أو تُنزَّل
/// سورةً سورة وتُسمع دون إنترنت. الفهرس (الأسماء والأحجام والمدد) مضمَّن في
/// `assets/audio/recitations.json` ويُبنى بـ `tools/content_builder/recitations.py`.
library;

import 'package:yousuf/core/l10n/ui_strings.dart';

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// مكان الملفات — يمكن تغييره وقت البناء: `--dart-define=RECITATIONS_URL=...`.
const String recitationsBaseUrl = String.fromEnvironment(
  'RECITATIONS_URL',
  defaultValue:
      'https://huggingface.co/datasets/Ahm20/yousuf-quran-audio/resolve/main/',
);

/// تلاوة كاملة لقارئ (مرتل/مجود/معلم).
class SurahRecitation {
  const SurahRecitation({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.style,
    required this.rewaya,
    required this.bytes,
    required this.seconds,
    String? path,
  }) : path = path ?? id;

  final String id;

  /// مجلد الملفات على الخادم (`ورش/<المعرّف>` لرواية ورش، وإلا المعرّف).
  final String path;
  final String nameAr;
  final String nameEn;

  /// مرتل | مجود | معلم
  final String style;
  final String rewaya;

  /// حجم ملف كل سورة (الفهرس صفري: السورة ١ في الموضع ٠).
  final List<int> bytes;

  /// مدة كل سورة بالثواني.
  final List<int> seconds;

  String name({required bool arabic}) =>
      arabic ? nameAr : UiStrings.localize(nameEn, ar: nameAr);

  /// وصف مختصر: نوع الأداء والرواية.
  String get subtitle => '$style · $rewaya';

  /// رواية حفص (نص المصحف في التطبيق) — غيرها للاستماع فقط.
  bool get isHafs => rewaya.contains('حفص');

  int bytesOf(int surah) => bytes[surah - 1];
  int secondsOf(int surah) => seconds[surah - 1];
  int get totalBytes => bytes.fold(0, (a, b) => a + b);

  static String fileName(int surah) =>
      '${surah.toString().padLeft(3, '0')}.mp3';

  Uri urlFor(int surah) => recitationUrl(path, fileName(surah));

  factory SurahRecitation.fromJson(Map<String, dynamic> json) =>
      SurahRecitation(
        id: json['id'] as String,
        nameAr: json['ar'] as String,
        nameEn: json['en'] as String,
        style: json['style'] as String,
        rewaya: json['rewaya'] as String? ?? 'حفص عن عاصم',
        bytes: (json['bytes'] as List).cast<int>(),
        seconds: (json['secs'] as List).cast<int>(),
        path: json['path'] as String?,
      );
}

/// رابط ملف على الخادم — كل جزء من المسار مُرمَّز (المجلدات العربية).
Uri recitationUrl(String path, String file) => Uri.parse(
  recitationsBaseUrl +
      [...path.split('/'), file].map(Uri.encodeComponent).join('/'),
);

/// ملف واحد في مجموعة (تلاوة نادرة أو حلقة).
class CollectionItem {
  const CollectionItem({
    required this.file,
    required this.title,
    required this.bytes,
    required this.seconds,
  });

  final String file;
  final String title;
  final int bytes;
  final int seconds;
}

/// مجموعة تسجيلات ليست مصحفاً كاملاً: «تلاوات نادرة» لقارئ، أو حلقات
/// «روايات متواترة». تُسمع بالترتيب وتُنزَّل ملفاً ملفاً.
class AudioCollection {
  const AudioCollection({
    required this.id,
    required this.group,
    required this.nameAr,
    required this.nameEn,
    required this.path,
    required this.items,
  });

  final String id;

  /// «تلاوات نادرة» أو «روايات متواترة» — تبويبها في شاشة التلاوات.
  final String group;
  final String nameAr;
  final String nameEn;
  final String path;
  final List<CollectionItem> items;

  String name({required bool arabic}) =>
      arabic ? nameAr : UiStrings.localize(nameEn, ar: nameAr);

  int get totalBytes => items.fold(0, (a, i) => a + i.bytes);
  int get totalSeconds => items.fold(0, (a, i) => a + i.seconds);

  Uri urlFor(CollectionItem item) => recitationUrl(path, item.file);

  factory AudioCollection.fromJson(Map<String, dynamic> json) =>
      AudioCollection(
        id: json['id'] as String,
        group: json['group'] as String,
        nameAr: json['ar'] as String,
        nameEn: json['en'] as String,
        path: json['path'] as String,
        items: [
          for (final item
              in (json['items'] as List).cast<Map<String, dynamic>>())
            CollectionItem(
              file: item['f'] as String,
              title: item['t'] as String,
              bytes: item['b'] as int,
              seconds: item['s'] as int,
            ),
        ],
      );
}

/// تبويبا المجموعات في شاشة التلاوات (بعد أنواع الأداء ورواية ورش).
const String rareGroup = 'تلاوات نادرة';
const String mutawatirGroup = 'روايات متواترة';
const String diasporaGroup = 'قراء المهجر';
const String iraqGroup = 'تلاوات عراقية';

List<AudioCollection> parseCollections(String raw) {
  final json = jsonDecode(raw) as Map<String, dynamic>;
  return [
    for (final item
        in ((json['collections'] as List?) ?? const [])
            .cast<Map<String, dynamic>>())
      AudioCollection.fromJson(item),
  ];
}

/// أنواع الأداء بترتيب العرض.
const List<String> recitationStyles = ['مرتل', 'مجود', 'معلم'];

List<SurahRecitation> parseRecitations(String raw) {
  final json = jsonDecode(raw) as Map<String, dynamic>;
  return [
    for (final item in (json['reciters'] as List).cast<Map<String, dynamic>>())
      SurahRecitation.fromJson(item),
  ];
}

/// توقيت آيات سورة داخل ملفها: [بداية ١، بداية ٢، …، بداية ن، نهاية ن]
/// بالملّي ثانية (ما قبل الآية ١ استعاذة/بسملة).
class AyahTimings {
  const AyahTimings(this.points);

  final List<int> points;

  int get ayahCount => points.length - 1;

  /// بداية الآية [ayah] (١..ن) بالملّي ثانية.
  int startOf(int ayah) => points[(ayah - 1).clamp(0, ayahCount - 1)];

  /// رقم الآية الجارية عند [ms] (٠ = قبل الآية الأولى: الاستعاذة/البسملة).
  int ayahAt(int ms) {
    if (ms < points.first) return 0;
    var low = 0;
    var high = ayahCount - 1;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (points[mid] <= ms) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low + 1;
  }
}

/// القرّاء وتوقيتات آياتهم — يُحمَّل مرة عند بدء التطبيق ([load]) فتقرؤه
/// شاشة المصحف والمشغّل مباشرة. القارئ «المؤقَّت» (له توقيت لكل آية) يُتلى
/// في المصحف مع تظليل الآية؛ الباقي في شاشة «التلاوات» للاستماع فقط.
class RecitationLibrary {
  RecitationLibrary(
    this.reciters,
    Map<String, List<List<int>>> timings, {
    this.collections = const [],
  }) : _timings = timings;

  final List<SurahRecitation> reciters;
  final List<AudioCollection> collections;
  final Map<String, List<List<int>>> _timings;

  static RecitationLibrary instance = RecitationLibrary(const [], const {});

  /// يقرأ الفهرس والتوقيتات من الأصول (مرة واحدة).
  static Future<void> load() async {
    if (instance.reciters.isNotEmpty) return;
    instance = parse(
      await rootBundle.loadString('assets/audio/recitations.json'),
      await rootBundle.loadString('assets/audio/recitation_timings.json'),
    );
  }

  static RecitationLibrary parse(String catalog, String timings) {
    final raw =
        (jsonDecode(timings) as Map<String, dynamic>)['timings']
            as Map<String, dynamic>;
    final decoded = <String, List<List<int>>>{};
    raw.forEach((id, surahs) {
      decoded[id] = [
        for (final deltas in (surahs as List).cast<List<dynamic>>())
          () {
            final points = <int>[];
            var t = 0;
            for (final d in deltas.cast<int>()) {
              t += d;
              points.add(t);
            }
            return points;
          }(),
      ];
    });
    return RecitationLibrary(
      parseRecitations(catalog),
      decoded,
      collections: parseCollections(catalog),
    );
  }

  /// له توقيت كل آية وبرواية حفص — يُتلى في المصحف مع التظليل.
  bool isTimed(String id) =>
      _timings.containsKey(id) && (byId(id)?.isHafs ?? false);

  List<SurahRecitation> get timed =>
      reciters.where((r) => isTimed(r.id)).toList(growable: false);
  List<SurahRecitation> get untimed =>
      reciters.where((r) => !isTimed(r.id)).toList(growable: false);

  SurahRecitation? byId(String? id) {
    for (final r in reciters) {
      if (r.id == id) return r;
    }
    return null;
  }

  AyahTimings? timings(String id, int surah) {
    final surahs = _timings[id];
    if (surahs == null || surah < 1 || surah > surahs.length) return null;
    final points = surahs[surah - 1];
    // سورة لم يصحّ توقيتها عند البناء: تُتلى دون تظليل.
    if (points.length < 2) return null;
    return AyahTimings(points);
  }
}

final recitationCatalogProvider = FutureProvider<List<SurahRecitation>>((
  ref,
) async {
  await RecitationLibrary.load();
  return RecitationLibrary.instance.reciters;
});
