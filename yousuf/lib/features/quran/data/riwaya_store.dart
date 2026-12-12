import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/net/resumable_download.dart';
import 'mushaf_qpc_store.dart' show QpcFile;

/// رواية لها نص رقمي وخط من مجمع الملك فهد. ورش تُبنى بـ
/// tools/content_builder/warsh_mushaf.py وسائرها بـ riwayat_mushaf.py، وتُرفع
/// إلى Hugging Face مع حزمة حفص.
class Riwaya {
  const Riwaya({
    required this.id,
    required this.name,
    required this.nameEn,
    required this.title,
    required this.titleEn,
    required this.version,
    required this.pack,
    required this.font,
  });

  final String id;

  /// «ورش عن نافع».
  final String name;
  final String nameEn;

  /// «مصحف ورش».
  final String title;
  final String titleEn;

  /// إصدار نص المجمع.
  final int version;
  final QpcFile pack;
  final QpcFile font;

  /// كما يسمّيه المجمع: «٢١»، «٣٫٠».
  String get versionLabel =>
      version >= 30 ? '${version ~/ 10}.${version % 10}' : '$version';

  List<QpcFile> get files => [pack, font];
  int get bytes => pack.bytes + font.bytes;
  String get fontFamily => 'Qpc${id[0].toUpperCase()}${id.substring(1)}';
  String get lastSurahKey => '$id.last_surah';
  String get lastPageKey => '$id.last_page';

  static Riwaya? byId(String? id) {
    for (final r in all) {
      if (r.id == id) return r;
    }
    return null;
  }

  static const all = <Riwaya>[
    Riwaya(
      id: 'warsh',
      name: 'ورش عن نافع',
      nameEn: 'Warsh ‘an Nafi‘',
      title: 'مصحف ورش',
      titleEn: 'Warsh mushaf',
      version: 21,
      pack: QpcFile(
        name: 'warsh_v21.json.gz',
        bytes: 275530,
        sha256:
            '9c51b393f9311e22c79854808b74dd6aa4a662c003f20f71d09655b0bf8a7697',
      ),
      font: QpcFile(
        name: 'uthmanic_warsh_v21.ttf',
        bytes: 256132,
        sha256:
            '57e48b5ac7bd7c17fb1f727853376dc9fd01e49d7cfad4dc851981991159cca1',
      ),
    ),
    Riwaya(
      id: 'shuba',
      name: 'شعبة عن عاصم',
      nameEn: 'Shu‘bah ‘an ‘Asim',
      title: 'مصحف شعبة',
      titleEn: 'Shu‘bah mushaf',
      version: 20,
      pack: QpcFile(
        name: 'shuba_v20.json.gz',
        bytes: 268318,
        sha256:
            'd51c9fda1c6f2edf3bffc10e1512048ca96f1ebc31702f6466599c3b6cffad4b',
      ),
      font: QpcFile(
        name: 'uthmanic_shuba_v20.ttf',
        bytes: 246548,
        sha256:
            '7ea74ec592cc7bfcdfc7a11e65a700bb77cecf80dd7b447c4d81ed2513d57cc8',
      ),
    ),
    Riwaya(
      id: 'qaloun',
      name: 'قالون عن نافع',
      nameEn: 'Qalun ‘an Nafi‘',
      title: 'مصحف قالون',
      titleEn: 'Qalun mushaf',
      version: 21,
      pack: QpcFile(
        name: 'qaloun_v21.json.gz',
        bytes: 272432,
        sha256:
            '7866df8db5f35655c4706ba7b6b66fa175528ca123543c54492311893f54d5e4',
      ),
      font: QpcFile(
        name: 'uthmanic_qaloun_v21.ttf',
        bytes: 260660,
        sha256:
            '38a50a628d531a0705efac1594ad8545459ab8ddbcb07744fb13ae0cbabd0578',
      ),
    ),
    Riwaya(
      id: 'douri',
      name: 'الدوري عن أبي عمرو',
      nameEn: 'Al-Duri ‘an Abi ‘Amr',
      title: 'مصحف الدوري',
      titleEn: 'Al-Duri mushaf',
      version: 20,
      pack: QpcFile(
        name: 'douri_v20.json.gz',
        bytes: 275466,
        sha256:
            'da3a776bd7d622d232392d6c1419a078a13c5e48108afcf4adb8628f22316c00',
      ),
      font: QpcFile(
        name: 'uthmanic_douri_v20.ttf',
        bytes: 262344,
        sha256:
            '3a862f8e4ba9b7fd024e2b74981026eb5a901cb292e2b43766795112a35a6b45',
      ),
    ),
    Riwaya(
      id: 'sousi',
      name: 'السوسي عن أبي عمرو',
      nameEn: 'Al-Susi ‘an Abi ‘Amr',
      title: 'مصحف السوسي',
      titleEn: 'Al-Susi mushaf',
      version: 20,
      pack: QpcFile(
        name: 'sousi_v20.json.gz',
        bytes: 274470,
        sha256:
            'c4a1f32335bd85bc413479ac0c868323b83d623926bdc3f79563ce0ddae84427',
      ),
      font: QpcFile(
        name: 'uthmanic_sousi_v20.ttf',
        bytes: 262352,
        sha256:
            '48b5932d1a278481694e4b03755ca7189c60280327d0dbb87f90af4f1387e4ea',
      ),
    ),
    Riwaya(
      id: 'bazzi',
      name: 'البزي عن ابن كثير',
      nameEn: 'Al-Bazzi ‘an Ibn Kathir',
      title: 'مصحف البزي',
      titleEn: 'Al-Bazzi mushaf',
      version: 30,
      pack: QpcFile(
        name: 'bazzi_v30.json.gz',
        bytes: 268702,
        sha256:
            'ee4da234c9dc86bbffcf1cd12341b1957f29eea72803805ff0da4bdd57b6db4b',
      ),
      font: QpcFile(
        name: 'uthmanic_bazzi_v30.ttf',
        bytes: 251392,
        sha256:
            'af5c64eb81cef698f308312ade9a4d3de98a6e3d810aab33b54c7ac51289edf1',
      ),
    ),
  ];
}

/// نص رواية بعدّ آيها الخاص.
class RiwayaMushaf {
  RiwayaMushaf({
    required this.basmala,
    required this.surahNames,
    required this.counts,
    required this.withBasmala,
    required this.ayat,
    this.basmalaOf = const {},
  }) : _starts = [
         for (var i = 0, acc = 0; i < counts.length; acc += counts[i], i++) acc,
       ];

  factory RiwayaMushaf.fromJson(Map<String, dynamic> json) => RiwayaMushaf(
    basmala: json['basmala'] as String,
    surahNames: (json['surahNames'] as List).cast<String>(),
    counts: (json['counts'] as List).cast<int>(),
    withBasmala: (json['withBasmala'] as List).cast<bool>(),
    ayat: (json['ayat'] as List).cast<String>(),
    basmalaOf: {
      for (final e in ((json['basmalaOf'] as Map?) ?? const {}).entries)
        int.parse(e.key as String): e.value as String,
    },
  );

  final String basmala;

  /// سور يختلف ضبط بسملتها عن [basmala] (وصلاً بما قبلها أو بعلامة وقف).
  final Map<int, String> basmalaOf;

  /// «سُورَةُ اُ۬لْبَقَرَةِ» كما في المصحف.
  final List<String> surahNames;
  final List<int> counts;
  final List<bool> withBasmala;
  final List<String> ayat;
  final List<int> _starts;

  /// آيات السورة [surah] (١–١١٤).
  List<String> ayatOf(int surah) =>
      ayat.sublist(_starts[surah - 1], _starts[surah - 1] + counts[surah - 1]);

  /// فهرس الآية في [ayat] (السورة ١–١١٤، الآية من ١).
  int indexOf(int surah, int ayah) => _starts[surah - 1] + ayah - 1;

  /// (السورة، الآية) للفهرس [index] في [ayat].
  (int, int) surahAyahOf(int index) {
    var s = 0;
    while (s + 1 < _starts.length && _starts[s + 1] <= index) {
      s++;
    }
    return (s + 1, index - _starts[s] + 1);
  }

  /// بسملة السورة، أو null إن لم تُكتب قبلها.
  String? basmalaFor(int surah) =>
      withBasmala[surah - 1] ? basmalaOf[surah] ?? basmala : null;

  /// الاسم بلا كلمة «سورة».
  String shortName(int surah) =>
      surahNames[surah - 1].replaceFirst(RegExp(r'^سُورَةُ\s+'), '');
}

class RiwayaStore {
  RiwayaStore._();

  static const String baseUrl =
      'https://huggingface.co/datasets/Ahm20/yousuf-mushaf/resolve/main/';

  static Future<Directory> _dir(Riwaya riwaya) async {
    final dir = Directory(
      '${(await getApplicationSupportDirectory()).path}/mushaf_${riwaya.id}',
    );
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static Future<bool> isInstalled(Riwaya riwaya) async {
    final dir = await _dir(riwaya);
    return riwaya.files.every((f) {
      final file = File('${dir.path}/${f.name}');
      return file.existsSync() && file.lengthSync() == f.bytes;
    });
  }

  /// ينزّل الملفات الناقصة ويتحقق من بصماتها. [onProgress] من ٠ إلى ١.
  static Future<void> download(
    Riwaya riwaya, {
    void Function(double)? onProgress,
  }) async {
    final dir = await _dir(riwaya);
    final total = riwaya.bytes;
    var done = 0;
    for (final f in riwaya.files) {
      final target = File('${dir.path}/${f.name}');
      if (target.existsSync() && target.lengthSync() == f.bytes) {
        done += f.bytes;
        continue;
      }
      final part = File('${target.path}.part');
      final before = done;
      await downloadResumable(
        url: Uri.parse('$baseUrl${f.name}'),
        part: part,
        expectedBytes: f.bytes,
        onProgress: (p) => onProgress?.call((before + p * f.bytes) / total),
      );
      final digest = (await sha256.bind(part.openRead()).first).toString();
      if (digest != f.sha256) {
        part.deleteSync();
        throw StateError('بصمة ${f.name} غير مطابقة');
      }
      await part.rename(target.path);
      done += f.bytes;
    }
    onProgress?.call(1);
  }

  /// يحذف ملفات الرواية من الجهاز.
  static Future<void> delete(Riwaya riwaya) async {
    final dir = await _dir(riwaya);
    if (dir.existsSync()) await dir.delete(recursive: true);
  }

  static final _fontsLoaded = <String>{};

  /// يقرأ الحزمة ويسجّل خطها؛ null إن لم تُنزَّل بعد.
  static Future<RiwayaMushaf?> load(Riwaya riwaya) async {
    if (!await isInstalled(riwaya)) return null;
    final dir = await _dir(riwaya);
    final packed = await File('${dir.path}/${riwaya.pack.name}').readAsBytes();
    if (!_fontsLoaded.contains(riwaya.id)) {
      final font = File('${dir.path}/${riwaya.font.name}')
          .readAsBytes()
          .then(ByteData.sublistView);
      await (FontLoader(riwaya.fontFamily)..addFont(font)).load();
      _fontsLoaded.add(riwaya.id);
    }
    final json = utf8.decode(gzip.decode(packed));
    return RiwayaMushaf.fromJson(jsonDecode(json) as Map<String, dynamic>);
  }
}

final riwayaMushafProvider = FutureProvider.family<RiwayaMushaf?, Riwaya>(
  (ref, riwaya) => RiwayaStore.load(riwaya),
);

/// حالة التنزيل: null = لا تنزيل، رقم = التقدّم، سالب = فشل.
class RiwayaDownloadNotifier extends Notifier<double?> {
  RiwayaDownloadNotifier(this.riwaya);
  final Riwaya riwaya;

  @override
  double? build() => null;

  bool _running = false;

  Future<void> start() async {
    if (_running) return;
    _running = true;
    state = 0;
    try {
      await RiwayaStore.download(riwaya, onProgress: (p) => state = p);
      state = null;
      ref.invalidate(riwayaMushafProvider(riwaya));
    } catch (_) {
      state = -1;
    } finally {
      _running = false;
    }
  }
}

final riwayaDownloadProvider =
    NotifierProvider.family<RiwayaDownloadNotifier, double?, Riwaya>(
      RiwayaDownloadNotifier.new,
    );

/// ترقيم صفحات مصاحف الروايات المطبوعة (٦٠٤ صفحة)، من
/// tools/content_builder/riwayat_pages.py.
class RiwayaPages {
  const RiwayaPages(this.starts, this.juz);

  /// فهرس أول آية في كل صفحة.
  final List<int> starts;
  final List<int> juz;

  int get count => starts.length;

  /// الصفحة (من ١) التي تبدأ فيها الآية ذات الفهرس [index].
  int pageOf(int index) {
    var lo = 0, hi = starts.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      if (starts[mid] <= index) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo + 1;
  }

  /// فهارس آيات الصفحة [page] (من ١): [البداية، النهاية).
  (int, int) rangeOf(int page, int total) =>
      (starts[page - 1], page < starts.length ? starts[page] : total);
}

final riwayaPagesProvider = FutureProvider<Map<String, RiwayaPages>>((
  ref,
) async {
  final raw = await rootBundle.loadString('assets/mushaf/riwayat_pages.json');
  final json = jsonDecode(raw) as Map<String, dynamic>;
  return {
    for (final e in json.entries)
      e.key: RiwayaPages(
        ((e.value as Map)['starts'] as List).cast<int>(),
        ((e.value as Map)['juz'] as List).cast<int>(),
      ),
  };
});
