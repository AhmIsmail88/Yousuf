import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../recitations/data/recitation_store.dart';
import '../../recitations/domain/recitation_catalog.dart';
import 'quran_providers.dart';

/// حالة تحميل جارٍ: سور كاملة لقارئ المصحف.
class DownloadJob {
  const DownloadJob({
    required this.label,
    required this.reciter,
    required this.done,
    required this.total,
    this.doneBytes = 0,
    this.totalBytes = 0,
    this.cancelled = false,
  });

  final String label;
  final SurahRecitation reciter;

  /// السور المكتملة من [total].
  final int done;
  final int total;
  final int doneBytes;
  final int totalBytes;
  final bool cancelled;

  double get progress => totalBytes == 0
      ? (total == 0 ? 0 : done / total)
      : (doneBytes / totalBytes).clamp(0.0, 1.0);

  DownloadJob copyWith({int? done, int? doneBytes, bool? cancelled}) =>
      DownloadJob(
        label: label,
        reciter: reciter,
        done: done ?? this.done,
        total: total,
        doneBytes: doneBytes ?? this.doneBytes,
        totalBytes: totalBytes,
        cancelled: cancelled ?? this.cancelled,
      );
}

/// نتيجة آخر تحميل (لرسالة واحدة في الواجهة).
enum DownloadOutcome { completed, cancelled, failed }

typedef DownloadResult = ({
  String label,
  DownloadOutcome outcome,
  String? error,
});

/// مدير التحميلات العام — يعيش خارج الشاشات.
///
/// الخروج من مركز التحميلات أو المصحف أو قفل الهاتف لا يوقف التحميل:
/// على أندرويد تعمل خدمة في المقدمة (`yousuf/downloads`) تُبقي العملية حيّة
/// وتعرض التقدّم في إشعار بزر «إيقاف».
class DownloadManager extends Notifier<DownloadJob?> {
  static const _channel = MethodChannel('yousuf/downloads');
  static bool get _native => !kIsWeb && Platform.isAndroid;

  final _results = StreamController<DownloadResult>.broadcast();

  /// نتائج التحميلات المنتهية (للرسائل).
  Stream<DownloadResult> get results => _results.stream;

  @override
  DownloadJob? build() {
    if (_native) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'cancelled') cancel();
      });
    }
    ref.onDispose(_results.close);
    return null;
  }

  bool get busy => state != null;

  /// يبدأ تحميل [surahs] بصوت قارئ المصحف (تحميل واحد في كل مرة).
  /// المنزَّل مسبقاً يُتخطّى، والتقدّم بالبايت لشريط دقيق.
  Future<void> start({required String label, required List<int> surahs}) async {
    if (state != null || surahs.isEmpty) return;
    // تغيير القارئ معطّل في الواجهة أثناء التحميل.
    final reciter = ref.read(quranReciterProvider);
    final have = await RecitationStore.downloaded(reciter);
    final todo = [
      for (final s in surahs)
        if (!have.contains(s)) s,
    ];
    final totalBytes = todo.fold<int>(0, (a, s) => a + reciter.bytesOf(s));
    state = DownloadJob(
      label: label,
      reciter: reciter,
      done: 0,
      total: todo.length,
      totalBytes: totalBytes,
    );
    await _nativeCall('start', label, 0, 100);

    var lastPercent = 0;
    var finishedBytes = 0;
    DownloadOutcome outcome = DownloadOutcome.completed;
    String? error;
    try {
      for (final surah in todo) {
        if (state?.cancelled ?? true) {
          outcome = DownloadOutcome.cancelled;
          break;
        }
        final size = reciter.bytesOf(surah);
        await RecitationStore.download(
          reciter,
          surah,
          onProgress: (fraction) {
            final job = state;
            if (job == null) return;
            final bytes = finishedBytes + (size * fraction).round();
            state = job.copyWith(doneBytes: bytes);
            final percent = (state!.progress * 100).floor();
            if (percent > lastPercent) {
              lastPercent = percent;
              unawaited(_nativeCall('progress', label, percent, 100));
            }
          },
        );
        finishedBytes += size;
        final job = state;
        if (job != null) {
          state = job.copyWith(done: job.done + 1, doneBytes: finishedBytes);
        }
      }
    } catch (e) {
      outcome = (state?.cancelled ?? false)
          ? DownloadOutcome.cancelled
          : DownloadOutcome.failed;
      error = '$e';
    } finally {
      state = null;
      await _nativeCall('stop', label, 0, 0);
      ref.invalidate(downloadedSurahsProvider(reciter.id));
      _results.add((label: label, outcome: outcome, error: error));
    }
  }

  void cancel() {
    final job = state;
    if (job != null && !job.cancelled) state = job.copyWith(cancelled: true);
  }

  Future<void> _nativeCall(
    String method,
    String title,
    int done,
    int total,
  ) async {
    if (!_native) return;
    try {
      await _channel.invokeMethod<bool>(method, {
        'title': title,
        'done': done,
        'total': total,
      });
    } catch (error) {
      debugPrint('[YousufDownloads] $method: $error');
    }
  }
}

final downloadManagerProvider = NotifierProvider<DownloadManager, DownloadJob?>(
  DownloadManager.new,
);
