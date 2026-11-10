/// نماذج المصحف — Dart خالص (SPEC §5).
library;

/// سورة من قاعدة المحتوى.
class Surah {
  const Surah({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.revelation,
    required this.ayahCount,
    required this.startPage,
  });

  final int id;
  final String nameAr;
  final String nameEn;

  /// makki | madani
  final String revelation;
  final int ayahCount;

  /// صفحة بداية السورة في المصحف (1..604).
  final int startPage;

  bool get isMakki => revelation == 'makki';

  factory Surah.fromRow(Map<String, Object?> row) => Surah(
        id: row['id']! as int,
        nameAr: _cleanName(row['name_ar']! as String),
        nameEn: row['name_en']! as String,
        revelation: row['revelation']! as String,
        ayahCount: row['ayah_count']! as int,
        startPage: row['start_page']! as int,
      );

  /// المصدر يسمّي السورة «سُورَةُ الفَاتِحَةِ» — نزيل البادئة للعرض.
  static String _cleanName(String raw) {
    final trimmed = raw.trim();
    final withoutDiacritics =
        trimmed.replaceAll(RegExp('[\u064B-\u0652\u0670]'), '');
    if (withoutDiacritics.startsWith('سورة ')) {
      final spaceIndex = trimmed.indexOf(' ');
      if (spaceIndex > 0) return trimmed.substring(spaceIndex + 1).trim();
    }
    return trimmed;
  }
}

/// آية من قاعدة المحتوى.
class Ayah {
  const Ayah({
    required this.id,
    required this.surahId,
    required this.number,
    required this.text,
    required this.page,
    this.juz,
  });

  final int id;
  final int surahId;

  /// رقم الآية داخل السورة.
  final int number;

  /// النص العثماني (يُنسخ حرفياً من المصدر).
  final String text;
  final int page;
  final int? juz;

  factory Ayah.fromRow(Map<String, Object?> row) => Ayah(
        id: row['id']! as int,
        surahId: row['surah_id']! as int,
        number: row['number']! as int,
        text: row['text_uthmani']! as String,
        page: (row['page'] as int?) ?? 0,
        juz: row['juz'] as int?,
      );
}

/// صفحة مصحف كاملة.
class QuranPage {
  const QuranPage({required this.page, required this.ayat});

  final int page;
  final List<Ayah> ayat;

  /// هل تبدأ الصفحة بسورة جديدة؟
  Ayah? get firstAyah => ayat.isEmpty ? null : ayat.first;
}

/// نتيجة بحث في المصحف.
class AyahSearchHit {
  const AyahSearchHit({
    required this.ayah,
    required this.surahNameAr,
    required this.snippet,
  });

  final Ayah ayah;
  final String surahNameAr;

  /// مقتطف حول الكلمة المطابقة (وسوم «»).
  final String snippet;
}
