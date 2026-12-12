/// كلمة من سطر مصحف المدينة: رقم الآية العام (١..٦٢٣٦) وموضع الكلمة فيها،
/// والموضع ٠ علامة نهاية الآية (رقمها).
class QpcToken {
  const QpcToken(this.ayahId, this.word, [this.span = 1]);
  final int ayahId;
  final int word;

  /// عدد كلمات نص المجمع التي يجمعها هذا الموضع في السطر («بَعۡدَ مَا»).
  final int span;

  bool get isEnd => word == 0;
}

/// نوع السطر في الصفحة.
enum QpcLineKind { text, surahBanner, basmala, blank }

/// سطر من الصفحة.
class QpcLine {
  const QpcLine(this.kind, {this.tokens = const [], this.surahId});

  final QpcLineKind kind;
  final List<QpcToken> tokens;

  /// للترويسة والبسملة: السورة التي تبدأ.
  final int? surahId;
}

/// حزمة رسم المصحف: نص المجمع لكل آية، وكلمات كل سطر في كل صفحة.
class QpcMushaf {
  QpcMushaf({required this.ayat, required this.rawPages});

  factory QpcMushaf.fromJson(Map<String, dynamic> json) => QpcMushaf(
    ayat: (json['ayat'] as List).cast<String>(),
    rawPages: [
      for (final page in json['pages'] as List)
        [
          for (final line in page as List)
            [
              for (final t in line as List)
                QpcToken(
                  (t as List)[0] as int,
                  t[1] as int,
                  t.length > 2 ? t[2] as int : 1,
                ),
            ],
        ],
    ],
  );

  /// نص كل آية برسم المجمع، بالترتيب (الفهرس = الرقم العام − ١).
  final List<String> ayat;

  /// الصفحات ← السطور ← الكلمات؛ السطر الفارغ ترويسة سورة أو بسملة.
  final List<List<List<QpcToken>>> rawPages;

  final Map<int, List<String>> _words = {};

  /// كلمات آية برسم المجمع.
  List<String> wordsOf(int ayahId) =>
      _words.putIfAbsent(ayahId, () => splitQpcWords(ayat[ayahId - 1]));

  /// نص البسملة برسم المجمع (الآية الأولى من الفاتحة).
  String get basmala => ayat[0];

  /// سطور الصفحة [page] (١..٦٠٤) بأنواعها.
  ///
  /// [surahOf] يعيد سورة الآية ورقمها فيها. السطور الفارغة قبل أول آية من سورة
  /// هي ترويستها (والأخير منها البسملة، إلا في الفاتحة والتوبة)، والفارغة في
  /// آخر الصفحة ترويسة السورة التالية.
  List<QpcLine> linesOf(
    int page,
    (int surah, int number) Function(int) surahOf,
  ) {
    final raw = rawPages[page - 1];
    final out = List<QpcLine>.filled(
      raw.length,
      const QpcLine(QpcLineKind.blank),
    );
    var i = 0;
    while (i < raw.length) {
      if (raw[i].isNotEmpty) {
        out[i] = QpcLine(QpcLineKind.text, tokens: raw[i]);
        i++;
        continue;
      }
      var j = i;
      while (j < raw.length && raw[j].isEmpty) {
        j++;
      }
      // سورة الترويسة: صاحبة أول كلمة بعد الفراغ، أو التالية لآخر سورة في الصفحة.
      int? surah;
      if (j < raw.length) {
        final (s, n) = surahOf(raw[j].first.ayahId);
        if (n == 1) surah = s;
      } else {
        for (var k = i - 1; k >= 0; k--) {
          if (raw[k].isNotEmpty) {
            final (s, _) = surahOf(raw[k].last.ayahId);
            surah = s + 1 <= 114 ? s + 1 : null;
            break;
          }
        }
      }
      if (surah != null) {
        final withBasmala = surah != 1 && surah != 9;
        final run = j - i;
        if (withBasmala && run >= 2) {
          out[j - 2] = QpcLine(QpcLineKind.surahBanner, surahId: surah);
          out[j - 1] = QpcLine(QpcLineKind.basmala, surahId: surah);
        } else {
          out[j - 1] = QpcLine(QpcLineKind.surahBanner, surahId: surah);
        }
      }
      i = j;
    }
    return out;
  }
}

/// كلمات آية برسم المجمع؛ علامة ربع الحزب «۞» تلحق الكلمة التي تليها
/// (هكذا هي في سطور مصحف المدينة).
List<String> splitQpcWords(String text) {
  final out = <String>[];
  var pending = '';
  for (final w in text.split(' ')) {
    if (w.isEmpty) continue;
    if (w == '۞') {
      pending = '$w ';
      continue;
    }
    out.add('$pending$w');
    pending = '';
  }
  return out;
}
