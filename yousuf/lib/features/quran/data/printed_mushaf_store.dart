import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../../core/net/resumable_download.dart';

/// طبعة مصوّرة من المصحف (مصحف المدينة، الشمرلي، قطر…): صفحاتها صور على
/// Hugging Face تُنزَّل عند الطلب. تُبنى الحزمة والفهرس بـ
/// tools/content_builder/mushaf_editions.py و mushaf_editions_catalog.py.
class PrintedMushaf {
  const PrintedMushaf({
    required this.id,
    required this.name,
    required this.nameEn,
    required this.riwaya,
    required this.riwayaEn,
    required this.pages,
    required this.bytes,
    required this.indexSha256,
    required this.printedOffset,
    required this.surahs,
    this.paper = 0xFFFFFFFF,
  });

  factory PrintedMushaf.fromJson(Map<String, dynamic> j) => PrintedMushaf(
    id: j['id'] as String,
    name: j['name'] as String,
    nameEn: j['nameEn'] as String,
    riwaya: j['riwaya'] as String,
    riwayaEn: j['riwayaEn'] as String,
    pages: j['pages'] as int,
    bytes: j['bytes'] as int,
    indexSha256: j['indexSha256'] as String,
    printedOffset: j['printedOffset'] as int,
    surahs: (j['surahs'] as List).cast<int>(),
    paper: 0xFF000000 | (j['paper'] as int),
  );

  final String id;
  final String name;
  final String nameEn;
  final String riwaya;
  final String riwayaEn;
  final int pages;

  /// حجم الطبعة كاملة.
  final int bytes;
  final String indexSha256;

  /// رقم الصفحة المطبوع = رقم الملف + هذا.
  final int printedOffset;

  /// صفحة بداية كل سورة (١١٤).
  final List<int> surahs;

  /// لون ورق الطبعة (لما حول الصفحة).
  final int paper;

  String get thumbnail => 'assets/mushaf_editions/$id.webp';

  /// السورة التي تُعرض عنواناً للصفحة: أول سورة تبدأ فيها، وإلا فالمستمرّة.
  int surahAt(int page) {
    final starting = surahs.indexOf(page);
    if (starting >= 0) return starting + 1;
    return surahs.lastIndexWhere((p) => p <= page) + 1;
  }
}

/// تنزيل صفحات الطبعات وحفظها. كل صفحة تُطابَق بصمتها قبل عرضها، وفهرس
/// البصمات نفسه بصمته مضمّنة في التطبيق.
class PrintedMushafStore {
  PrintedMushafStore({required this.root, this.baseUrl = defaultBaseUrl});

  static const String defaultBaseUrl =
      'https://huggingface.co/datasets/Ahm20/yousuf-mushaf/resolve/main/editions/';

  final Future<Directory> Function() root;
  final String baseUrl;

  final _indexes = <String, Future<List<(int, String)>>>{};
  final _inFlight = <String, Future<File>>{};
  final _client = http.Client();

  static String _fileName(int page) => '${'$page'.padLeft(3, '0')}.webp';

  Future<Directory> _dir(PrintedMushaf m) async =>
      Directory('${(await root()).path}/${m.id}').create(recursive: true);

  /// (الحجم، البصمة) لكل صفحة.
  Future<List<(int, String)>> _index(PrintedMushaf m) =>
      _indexes[m.id] ??= _loadIndex(m).onError((Object e, StackTrace s) {
        _indexes.remove(m.id);
        Error.throwWithStackTrace(e, s);
      });

  Future<List<(int, String)>> _loadIndex(PrintedMushaf m) async {
    final file = File('${(await _dir(m)).path}/index.json');
    List<int>? data;
    if (file.existsSync()) {
      final saved = await file.readAsBytes();
      if (sha256.convert(saved).toString() == m.indexSha256) data = saved;
    }
    if (data == null) {
      data = await _fetchIndex(Uri.parse('$baseUrl${m.id}/index.json'));
      if (sha256.convert(data).toString() != m.indexSha256) {
        throw StateError('بصمة فهرس ${m.id} غير مطابقة');
      }
      await file.writeAsBytes(data, flush: true);
    }
    final json = jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
    return [
      for (final p in json['pages'] as List)
        ((p as List)[0] as int, p[1] as String),
    ];
  }

  Future<List<int>> _fetchIndex(Uri url) async {
    for (var attempt = 1; ; attempt++) {
      try {
        final response = await _client
            .get(url)
            .timeout(const Duration(seconds: 8));
        if (response.statusCode == 200) return response.bodyBytes;
        throw HttpException('HTTP ${response.statusCode}');
      } catch (_) {
        if (attempt >= 4) rethrow;
        await Future<void>.delayed(Duration(seconds: attempt));
      }
    }
  }

  /// ملف الصفحة [page] (١…)، يُنزَّل إن لم يكن محفوظاً.
  Future<File> page(PrintedMushaf m, int page) {
    final key = '${m.id}/$page';
    // بأقواس معقوفة: remove تعيد المستقبل نفسه، فلو أُعيد لانتظر نفسه.
    return _inFlight[key] ??= _page(m, page).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  Future<File> _page(PrintedMushaf m, int page) async {
    final dir = await _dir(m);
    final target = File('${dir.path}/${_fileName(page)}');
    // لا يحمل الاسمَ النهائي إلا ملفٌ طوبقت بصمته.
    if (target.existsSync()) return target;
    final (bytes, digest) = (await _index(m))[page - 1];
    final part = File('${target.path}.part');
    await downloadResumable(
      url: Uri.parse('$baseUrl${m.id}/${_fileName(page)}'),
      part: part,
      expectedBytes: bytes,
      // صفحة صغيرة: إن تعلّق الاتصال نعيد سريعاً بدل انتظار القارئ.
      attempts: 5,
      stall: const Duration(seconds: 5),
      connect: const Duration(seconds: 8),
      shared: _client,
    );
    final got = (await sha256.bind(part.openRead()).first).toString();
    if (got != digest) {
      part.deleteSync();
      throw StateError('بصمة الصفحة $page غير مطابقة');
    }
    return part.rename(target.path);
  }

  /// أرقام الصفحات المحفوظة على الجهاز.
  Future<Set<int>> savedPages(PrintedMushaf m) async {
    final dir = Directory('${(await root()).path}/${m.id}');
    if (!dir.existsSync()) return {};
    return {
      await for (final f in dir.list())
        if (f is File && f.path.endsWith('.webp'))
          ?int.tryParse(f.uri.pathSegments.last.split('.').first),
    };
  }

  /// ينزّل كل الصفحات الناقصة. يتوقّف بهدوء إذا أعاد [cancelled] صواباً.
  /// الصفحة التي تفشل تعود إلى آخر الدور؛ ولا نستسلم إلا بعد [tolerance]
  /// إخفاقات متتالية (شبكة ضعيفة تنقطع ثم تعود).
  Future<void> downloadAll(
    PrintedMushaf m, {
    required void Function(double) onProgress,
    required bool Function() cancelled,
    int tolerance = 8,
  }) async {
    final saved = await savedPages(m);
    final missing = [
      for (var p = 1; p <= m.pages; p++)
        if (!saved.contains(p)) p,
    ];
    var next = 0;
    var done = m.pages - missing.length;
    var failures = 0;
    onProgress(done / m.pages);
    Future<void> worker() async {
      while (failures < tolerance && !cancelled() && next < missing.length) {
        final p = missing[next++];
        try {
          await page(m, p);
        } catch (_) {
          if (++failures >= tolerance) rethrow;
          missing.add(p);
          continue;
        }
        failures = 0;
        onProgress(++done / m.pages);
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) worker()]);
  }

  Future<void> delete(PrintedMushaf m) async {
    final dir = Directory('${(await root()).path}/${m.id}');
    if (dir.existsSync()) await dir.delete(recursive: true);
    _indexes.remove(m.id);
  }
}

final printedMushafStoreProvider = Provider<PrintedMushafStore>(
  (ref) => PrintedMushafStore(
    root: () async => Directory(
      '${(await getApplicationSupportDirectory()).path}/mushaf_editions',
    ),
  ),
);

final printedMushafsProvider = FutureProvider<List<PrintedMushaf>>((ref) async {
  final text = await rootBundle.loadString(
    'assets/mushaf_editions/catalog.json',
  );
  return [
    for (final j in jsonDecode(text) as List)
      PrintedMushaf.fromJson(j as Map<String, dynamic>),
  ];
});

/// عدد الصفحات المحفوظة من الطبعة.
final printedSavedProvider = FutureProvider.autoDispose
    .family<int, PrintedMushaf>(
      (ref, m) async =>
          (await ref.watch(printedMushafStoreProvider).savedPages(m)).length,
    );

/// تقدّم تنزيل الطبعات كاملةً: المعرّف ← ٠…١، وسالب = فشل.
class PrintedDownloads extends Notifier<Map<String, double>> {
  final _cancelled = <String>{};
  final _running = <String>{};

  @override
  Map<String, double> build() => const {};

  Future<void> start(PrintedMushaf m) async {
    if (!_running.add(m.id)) return;
    _cancelled.remove(m.id);
    _set(m.id, 0);
    try {
      await ref
          .read(printedMushafStoreProvider)
          .downloadAll(
            m,
            onProgress: (p) => _set(m.id, p),
            cancelled: () => _cancelled.contains(m.id),
          );
      _set(m.id, null);
    } catch (_) {
      _set(m.id, -1);
    } finally {
      _running.remove(m.id);
      ref.invalidate(printedSavedProvider(m));
    }
  }

  void cancel(PrintedMushaf m) => _cancelled.add(m.id);

  Future<void> delete(PrintedMushaf m) async {
    if (_running.contains(m.id)) return;
    await ref.read(printedMushafStoreProvider).delete(m);
    _set(m.id, null);
    ref.invalidate(printedSavedProvider(m));
  }

  void _set(String id, double? value) {
    final next = {...state}..remove(id);
    if (value != null) next[id] = value;
    state = next;
  }
}

final printedDownloadsProvider =
    NotifierProvider<PrintedDownloads, Map<String, double>>(
      PrintedDownloads.new,
    );
