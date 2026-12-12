/// قرّاء التلاوة بالآية (قسم الأطفال).
///
/// مصدران:
/// - Islamic Network CDN (معرّف الآية العام ١..٦٢٣٦) — `docs/QURAN-AUDIO.md`.
/// - EveryAyah (سورة/آية بثلاث خانات) — للمصحف المعلّم (الحصري والمنشاوي
///   مع ترديد الأطفال)، وهو ما يُعرض في قسم الأطفال.
library;

import 'package:yousuf/core/l10n/ui_strings.dart';

import 'quran_models.dart';

enum ReciterSource { islamicNetwork, everyAyah }

class QuranReciter {
  const QuranReciter({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.bitrate,
    required this.style,
    this.source = ReciterSource.islamicNetwork,
    this.folder,
    this.teacher = false,
  });

  /// معرّف القارئ (ومسار الخادم لـ Islamic Network).
  final String id;

  /// الاسم المعروض.
  final String nameAr;
  final String nameEn;

  /// جودة الملفات (kbps) — تختلف بين القرّاء على الخادم.
  final int bitrate;

  /// مرتل | مجود | معلّم
  final String style;

  final ReciterSource source;

  /// مجلد EveryAyah (لمصدر everyAyah فقط).
  final String? folder;

  /// المصحف المعلّم (تلقين للأطفال).
  final bool teacher;

  String name({required bool arabic}) =>
      arabic ? nameAr : UiStrings.localize(nameEn, ar: nameAr);

  /// وصف مختصر للعرض.
  String get subtitle => '$style · ${bitrate}kbps';

  /// رابط ملف الآية.
  Uri urlFor(int globalAyahId) {
    switch (source) {
      case ReciterSource.islamicNetwork:
        return Uri.parse(
          'https://cdn.islamic.network/quran/audio/$bitrate/$id/$globalAyahId.mp3',
        );
      case ReciterSource.everyAyah:
        final (surah, ayah) = surahAyahOf(globalAyahId);
        String three(int n) => n.toString().padLeft(3, '0');
        return Uri.parse(
          'https://everyayah.com/data/$folder/${three(surah)}${three(ayah)}.mp3',
        );
    }
  }
}

/// قرّاء التلاوة بالآية — بقي منهم المصحف المعلّم لقسم الأطفال (تلقين
/// وترديد آية آية). المصحف نفسه يتلو بملفات السور المؤقَّتة
/// (`features/recitations`).
const List<QuranReciter> kQuranReciters = [
  // المصحف المعلّم — للأطفال (تلقين وترديد).
  QuranReciter(
    id: 'everyayah.husary_muallim',
    nameAr: 'الحصري — المصحف المعلّم',
    nameEn: 'Al-Husary (teaching)',
    bitrate: 128,
    style: 'معلّم',
    source: ReciterSource.everyAyah,
    folder: 'Husary_Muallim_128kbps',
    teacher: true,
  ),
  QuranReciter(
    id: 'everyayah.minshawi_teacher',
    nameAr: 'المنشاوي — مع ترديد الأطفال',
    nameEn: 'Al-Minshawi (with children)',
    bitrate: 128,
    style: 'معلّم',
    source: ReciterSource.everyAyah,
    folder: 'Minshawy_Teacher_128kbps',
    teacher: true,
  ),
];

/// قرّاء المصحف المعلّم (قسم الأطفال).
List<QuranReciter> get kTeacherReciters =>
    kQuranReciters.where((reciter) => reciter.teacher).toList(growable: false);

/// يبحث عن قارئ بالمعرّف، ويعيد الأول إن لم يوجد.
QuranReciter reciterById(String? id) => kQuranReciters.firstWhere(
  (reciter) => reciter.id == id,
  orElse: () => kQuranReciters.first,
);
