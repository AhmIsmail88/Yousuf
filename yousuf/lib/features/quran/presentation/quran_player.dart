import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../../../core/prefs/shared_preferences_provider.dart';
import '../../recitations/data/recitation_store.dart';
import '../../recitations/domain/recitation_catalog.dart';
import '../data/quran_audio_repository.dart';
import '../data/quran_repository.dart';
import '../domain/quran_models.dart';
import 'quran_providers.dart';

/// السورة الجارية في التلاوة الكاملة (ملف لكل سورة).
class RecitationTrack {
  const RecitationTrack({required this.reciter, required this.surah});

  final SurahRecitation reciter;
  final int surah;
}

/// الملف الجاري من مجموعة تسجيلات (تلاوة نادرة أو حلقة).
class CollectionTrack {
  const CollectionTrack({required this.collection, required this.index});

  final AudioCollection collection;

  /// موضع الملف في [AudioCollection.items].
  final int index;

  CollectionItem get item => collection.items[index];
}

/// حالة التلاوة المعروضة.
class QuranPlaybackState {
  const QuranPlaybackState({
    this.ayah,
    this.surahName = '',
    this.playing = false,
    this.loading = false,
    this.error,
    this.clip,
    this.recitation,
    this.collection,
  });

  /// ملف المجموعة الجاري (شاشة التلاوات: نادرة/متواترة).
  final CollectionTrack? collection;

  /// التلاوة الكاملة الجارية (المصحف أو شاشة «التلاوات»).
  final RecitationTrack? recitation;

  /// مقطع صوتي غير التلاوة يُشغَّل بالمشغّل نفسه (متن تحفة الأطفال…) —
  /// just_audio_background لا يسمح إلا بمشغّل واحد في التطبيق.
  final String? clip;

  /// الآية الجارية (null = لا تلاوة في المصحف).
  final Ayah? ayah;
  final String surahName;
  final bool playing;
  final bool loading;
  final String? error;

  bool get active => ayah != null;

  QuranPlaybackState copyWith({
    Ayah? ayah,
    String? surahName,
    bool? playing,
    bool? loading,
    String? error,
    bool clearError = false,
    RecitationTrack? recitation,
    CollectionTrack? collection,
  }) => QuranPlaybackState(
    clip: clip,
    recitation: recitation ?? this.recitation,
    collection: collection ?? this.collection,
    ayah: ayah ?? this.ayah,
    surahName: surahName ?? this.surahName,
    playing: playing ?? this.playing,
    loading: loading ?? this.loading,
    error: clearError ? null : (error ?? this.error),
  );
}

/// مشغّل التلاوة العام — يعيش خارج شاشة المصحف (SPEC §7.3).
///
/// - **المصحف**: ملف السورة كاملاً لقارئ له توقيت كل آية؛ الآية الجارية تُحسب
///   من موضع التشغيل فتُظلَّل وتُقلَّب الصفحة معها، والتلاوة تستمر بالسور التالية
///   حتى آخر المصحف.
/// - **شاشة «التلاوات»**: الملفات نفسها لقرّاء بلا توقيت (استماع فقط).
/// - **قسم الأطفال**: آية واحدة من مصحف معلّم ([playSingle]).
/// - الخروج من الشاشة أو قفل الهاتف لا يوقف التلاوة (خدمة في المقدمة عبر
///   just_audio_background)، وخطأ الشبكة يُستأنف من الموضع نفسه.
class QuranPlayerNotifier extends Notifier<QuranPlaybackState> {
  AudioPlayer? _player;
  final List<StreamSubscription<dynamic>> _subs = [];

  /// محاولات الاستئناف بعد خطأ تشغيل — تُصفَّر حين تتقدّم التلاوة.
  int _recoveries = 0;
  bool _recovering = false;
  static const List<Duration> _recoveryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 20),
  ];

  // ---- التلاوة الكاملة (المصحف وشاشة التلاوات) ----
  SurahRecitation? _recitation;

  /// السور المتبقية بالترتيب — أو مواضع ملفات [_collection] في وضع المجموعة.
  final List<int> _surahQueue = [];

  /// مجموعة التسجيلات الجارية (بدل [_recitation]).
  AudioCollection? _collection;

  /// تتبّع الآيات بالتوقيت (المصحف) — false في شاشة «التلاوات».
  bool _trackAyat = false;
  int? _trackedSurah;
  AyahTimings? _timings;
  List<Ayah> _surahAyat = const [];

  // ---- آية واحدة (قسم الأطفال) ----
  QuranAudioRepository? _single;
  Ayah? _singleAyah;

  @override
  QuranPlaybackState build() {
    // تغيير قارئ المصحف يوقف تلاوة المصحف (الملفات من قارئ آخر).
    ref.listen(quranReciterProvider, (previous, next) {
      if (previous?.id != next.id && _trackAyat) stop();
    });
    ref.onDispose(() {
      for (final sub in _subs) {
        sub.cancel();
      }
      _player?.dispose();
    });
    return const QuranPlaybackState();
  }

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final player = AudioPlayer();
    _subs
      ..add(player.currentIndexStream.listen(_onIndex))
      ..add(player.positionStream.listen(_onPosition))
      ..add(
        player.playerStateStream.listen((s) {
          final done = s.processingState == ProcessingState.completed;
          state = state.copyWith(
            playing: s.playing && !done,
            loading:
                s.processingState == ProcessingState.loading ||
                s.processingState == ProcessingState.buffering,
          );
          if (done) _finish();
        }),
      )
      // خطأ في مصدر (انقطاع لحظي، الواي فاي نائم والشاشة مطفأة…) كان يوقف
      // التلاوة نهائياً في الخلفية — نستأنف من الموضع نفسه بدلاً من ذلك.
      ..add(
        player.playbackEventStream.listen(
          (_) {},
          onError: (Object error, StackTrace _) => _recover(error),
        ),
      );
    return _player = player;
  }

  Future<QuranRepository> get _repository =>
      ref.read(quranRepositoryProvider.future);

  void _reset() {
    _recoveries = 0;
    _recitation = null;
    _collection = null;
    _surahQueue.clear();
    _trackAyat = false;
    _trackedSurah = null;
    _timings = null;
    _surahAyat = const [];
    _single = null;
    _singleAyah = null;
  }

  // ---------------- المصحف ----------------

  /// يتلو من آية [start] بقارئ المصحف، ويستمر حتى آخر المصحف.
  Future<void> playFrom(Ayah start) async {
    final reciter = ref.read(quranReciterProvider);
    _reset();
    _recitation = reciter;
    _trackAyat = true;
    _surahQueue.addAll([for (var s = start.surahId; s <= 114; s++) s]);
    final repository = await _repository;
    _enterSurah(repository, start.surahId);
    final at = _timings?.startOf(start.number) ?? 0;
    state = QuranPlaybackState(
      recitation: RecitationTrack(reciter: reciter, surah: start.surahId),
      ayah: start,
      surahName: repository.surah(start.surahId)?.nameAr ?? '',
      loading: true,
    );
    await _start(Duration(milliseconds: at));
  }

  /// الآية التالية/السابقة داخل التلاوة (أزرار الإشعار والشريط).
  Future<void> next() async {
    final player = _player;
    if (player == null) return;
    final timings = _timings;
    final ayah = state.ayah;
    if (_trackAyat && timings != null && ayah != null) {
      if (ayah.number < timings.ayahCount) {
        await player.seek(
          Duration(milliseconds: timings.startOf(ayah.number + 1)),
        );
        return;
      }
    }
    await player.seekToNext();
  }

  Future<void> previous() async {
    final player = _player;
    if (player == null) return;
    final timings = _timings;
    final ayah = state.ayah;
    if (_trackAyat && timings != null && ayah != null) {
      final start = timings.startOf(ayah.number);
      final into = player.position.inMilliseconds - start;
      // في أول ثانيتين من الآية: الآية السابقة؛ وإلا بداية الآية نفسها.
      final target = into > 2000 || ayah.number == 1
          ? start
          : timings.startOf(ayah.number - 1);
      if (into > 2000 || ayah.number > 1) {
        await player.seek(Duration(milliseconds: target));
        return;
      }
    }
    await player.seekToPrevious();
  }

  /// يجهّز توقيتات سورة وآياتها للتتبّع.
  void _enterSurah(QuranRepository repository, int surah) {
    final reciter = _recitation;
    if (reciter == null) return;
    _trackedSurah = surah;
    _timings = RecitationLibrary.instance.timings(reciter.id, surah);
    _surahAyat = repository.ayatOfSurah(surah);
  }

  void _onPosition(Duration position) {
    if (!_trackAyat || _recovering) return;
    final timings = _timings;
    if (timings == null || _surahAyat.isEmpty) return;
    var number = timings.ayahAt(position.inMilliseconds);
    if (number < 1) number = 1; // الاستعاذة/البسملة: نُظلّل الآية الأولى.
    if (number > _surahAyat.length) number = _surahAyat.length;
    final ayah = _surahAyat[number - 1];
    if (ayah.id == state.ayah?.id) return;
    _recoveries = 0;
    state = state.copyWith(ayah: ayah);
    _remember(ayah);
  }

  /// آخر آية متلوّة وصفحتها — لمتابعة القراءة بعد إغلاق التطبيق.
  void _remember(Ayah ayah) {
    final prefs = ref.read(sharedPreferencesProvider);
    unawaited(prefs.setInt(lastPlayedAyahKey, ayah.id));
    unawaited(saveLastReadPageWith(prefs, ayah.page));
    ref.invalidate(lastReadPageProvider);
  }

  // ---------------- شاشة «التلاوات» ----------------

  /// يشغّل تلاوة [reciter] الكاملة من سورة [surah] حتى سورة الناس.
  Future<void> playRecitation(SurahRecitation reciter, int surah) async {
    _reset();
    _recitation = reciter;
    _surahQueue.addAll([for (var s = surah; s <= 114; s++) s]);
    state = QuranPlaybackState(
      recitation: RecitationTrack(reciter: reciter, surah: surah),
      surahName: await _surahName(surah),
      loading: true,
    );
    await _start(Duration.zero);
  }

  /// يشغّل مجموعة تسجيلات من الملف [index] ويستمر لما بعده.
  Future<void> playCollection(AudioCollection collection, int index) async {
    _reset();
    _collection = collection;
    _surahQueue.addAll([
      for (var i = index; i < collection.items.length; i++) i,
    ]);
    state = QuranPlaybackState(
      collection: CollectionTrack(collection: collection, index: index),
      surahName: collection.items[index].title,
      loading: true,
    );
    await _start(Duration.zero);
  }

  Future<List<AudioSource>> _collectionSources() async {
    final collection = _collection!;
    final downloaded = await RecitationStore.downloadedItems(collection);
    final sources = <AudioSource>[];
    for (final index in _surahQueue) {
      final item = collection.items[index];
      final tag = MediaItem(
        id: 'collection/${collection.id}/${item.file}',
        title: item.title,
        artist: collection.nameAr,
        album: collection.group,
        duration: Duration(seconds: item.seconds),
      );
      if (downloaded.contains(item.file)) {
        final file = await RecitationStore.itemFile(collection, item);
        sources.add(AudioSource.file(file.path, tag: tag));
      } else {
        sources.add(AudioSource.uri(collection.urlFor(item), tag: tag));
      }
    }
    return sources;
  }

  Future<String> _surahName(int surah) async =>
      (await _repository).surah(surah)?.nameAr ?? '';

  /// يبني قائمة السور (المنزَّل من الملف والباقي بالبث) ويبدأ من [at].
  Future<void> _start(Duration at) async {
    final player = _ensurePlayer();
    try {
      await player.setAudioSources(
        await _surahSources(),
        initialIndex: 0,
        initialPosition: at,
      );
      unawaited(player.play());
      _cacheCurrent();
    } catch (error) {
      debugPrint('[YousufAudio] تعذر بدء التلاوة: $error');
      state = state.copyWith(
        loading: false,
        playing: false,
        error: 'تعذر تشغيل التلاوة — تحقق من الإنترنت',
      );
    }
  }

  Future<List<AudioSource>> _surahSources() async {
    if (_collection != null) return _collectionSources();
    final reciter = _recitation!;
    final downloaded = await RecitationStore.downloaded(reciter);
    final repository = await _repository;
    final sources = <AudioSource>[];
    for (final surah in _surahQueue) {
      final tag = MediaItem(
        id: 'recitation/${reciter.id}/$surah',
        title: 'سورة ${repository.surah(surah)?.nameAr ?? surah}',
        artist: '${reciter.nameAr} · ${reciter.style}',
        album: 'القرآن الكريم',
        duration: Duration(seconds: reciter.secondsOf(surah)),
      );
      if (downloaded.contains(surah)) {
        final file = await RecitationStore.fileFor(reciter, surah);
        sources.add(AudioSource.file(file.path, tag: tag));
      } else {
        sources.add(AudioSource.uri(reciter.urlFor(surah), tag: tag));
      }
    }
    return sources;
  }

  Future<void> _onIndex(int? index) async {
    final collection = _collection;
    if (collection != null) {
      if (index == null || index < 0 || index >= _surahQueue.length) return;
      if (!_recovering) _recoveries = 0;
      final position = _surahQueue[index];
      state = state.copyWith(
        collection: CollectionTrack(collection: collection, index: position),
        surahName: collection.items[position].title,
      );
      return;
    }
    final reciter = _recitation;
    if (reciter == null || index == null) return;
    if (index < 0 || index >= _surahQueue.length) return;
    if (!_recovering) _recoveries = 0;
    final surah = _surahQueue[index];
    final repository = await _repository;
    if (_recitation != reciter) return;
    Ayah? first;
    if (_trackAyat && _trackedSurah != surah) {
      _enterSurah(repository, surah);
      // بداية سورة جديدة: الآية الأولى (وتبقى هي إن لم يكن للسورة توقيت).
      if (_surahAyat.isNotEmpty) first = _surahAyat.first;
    }
    state = state.copyWith(
      recitation: RecitationTrack(reciter: reciter, surah: surah),
      surahName: repository.surah(surah)?.nameAr ?? '',
      ayah: first,
    );
    _cacheCurrent();
  }

  /// «الحفظ أثناء التلاوة»: السورة الجارية المبثوثة تُنزَّل في الخلفية.
  void _cacheCurrent() {
    final reciter = _recitation;
    final player = _player;
    if (!_trackAyat || reciter == null || player == null) return;
    if (!ref.read(cacheWhilePlayingProvider)) return;
    final index = player.currentIndex ?? 0;
    if (index < 0 || index >= _surahQueue.length) return;
    final surah = _surahQueue[index];
    unawaited(
      ref
          .read(recitationDownloadsProvider.notifier)
          .download(reciter, surah)
          .catchError((Object _) {}),
    );
  }

  /// يستأنف بعد خطأ تشغيل من السورة والموضع نفسيهما: ينتظر قليلاً ثم يعيد
  /// بناء القائمة (المنزَّل يُشغَّل من الملف). بعد [_recoveryDelays] محاولات
  /// متتالية يتوقف ويعرض رسالة.
  Future<void> _recover(Object error) async {
    final player = _player;
    if (player == null || _recovering) return;
    final single = _single != null;
    if (!single && _surahQueue.isEmpty) return;
    if (_recoveries >= _recoveryDelays.length) {
      debugPrint(
        '[YousufAudio] توقفت التلاوة بعد $_recoveries محاولات: $error',
      );
      state = state.copyWith(
        loading: false,
        playing: false,
        error: 'انقطع الاتصال فتوقفت التلاوة — اضغط تشغيل للمتابعة',
      );
      return;
    }
    final index = (player.currentIndex ?? 0).clamp(
      0,
      single ? 0 : _surahQueue.length - 1,
    );
    final position = player.position;
    _recovering = true;
    var failed = false;
    final wait = _recoveryDelays[_recoveries++];
    debugPrint(
      '[YousufAudio] خطأ تشغيل ($error) — استئناف بعد ${wait.inSeconds} ث',
    );
    try {
      await Future<void>.delayed(wait);
      if (_player != player) return;
      if (single) {
        final audio = _single;
        final ayah = _singleAyah;
        if (audio == null || ayah == null) return;
        await player.setAudioSources([await _ayahSource(audio, ayah)]);
      } else {
        if (_recitation == null && _collection == null) return;
        final rest = _surahQueue.sublist(index);
        _surahQueue
          ..clear()
          ..addAll(rest);
        await player.setAudioSources(
          await _surahSources(),
          initialIndex: 0,
          initialPosition: position,
        );
      }
      unawaited(player.play());
    } catch (retryError) {
      debugPrint('[YousufAudio] تعذر الاستئناف: $retryError');
      failed = true;
    } finally {
      _recovering = false;
    }
    // تعذّر التحضير نفسه (الشبكة لم تعد بعد): محاولة تالية بمهلة أطول.
    if (failed) unawaited(_recover(error));
  }

  // ---------------- آية واحدة (قسم الأطفال) ----------------

  /// يشغّل آية واحدة بمستودع صوت محدد (المصحف المعلّم للأطفال).
  ///
  /// just_audio_background يسمح بمشغّل **واحد** في التطبيق، فكل صوت القرآن
  /// يمر من هنا — مشغّل ثانٍ يُرفض ولا يخرج صوت.
  Future<bool> playSingle(Ayah ayah, QuranAudioRepository audio) async {
    _reset();
    _single = audio;
    _singleAyah = ayah;
    final player = _ensurePlayer();
    final repository = await _repository;
    state = QuranPlaybackState(
      ayah: ayah,
      surahName: repository.surah(ayah.surahId)?.nameAr ?? '',
      loading: true,
    );
    try {
      await player.setAudioSources([await _ayahSource(audio, ayah)]);
      unawaited(player.play());
      if (!await audio.isDownloaded(ayah.id)) {
        unawaited(audio.downloadAyah(ayah.id).then((_) {}, onError: (_) {}));
      }
      return true;
    } catch (error) {
      debugPrint('[YousufAudio] تعذر تشغيل الآية: $error');
      state = state.copyWith(
        loading: false,
        playing: false,
        error: 'تعذر تشغيل التلاوة — تحقق من الإنترنت',
      );
      return false;
    }
  }

  Future<AudioSource> _ayahSource(QuranAudioRepository audio, Ayah ayah) async {
    final repository = await _repository;
    final tag = MediaItem(
      id: '${audio.reciter.id}/${ayah.id}',
      title:
          'سورة ${repository.surah(ayah.surahId)?.nameAr ?? ''} · آية ${ayah.number}',
      artist: audio.reciter.nameAr,
      album: 'القرآن الكريم',
    );
    if (await audio.isDownloaded(ayah.id)) {
      return AudioSource.file((await audio.fileFor(ayah.id)).path, tag: tag);
    }
    return AudioSource.uri(audio.urlFor(ayah.id), tag: tag);
  }

  // ---------------- عام ----------------

  void _finish() {
    // انتهى المصحف (أو القائمة) — نحرّر الحالة.
    _reset();
    state = const QuranPlaybackState();
  }

  Future<void> togglePause() async {
    final player = _player;
    if (player == null) return;
    if (player.playing) {
      await player.pause();
    } else {
      await player.play();
    }
  }

  /// يوقف التلاوة إن كانت من هذه السورة (عند مغادرة شاشة الطفل).
  Future<void> stopIfSurah(int surahId) async {
    if (state.ayah?.surahId == surahId) await stop();
  }

  /// يشغّل ملفاً صوتياً واحداً (غير التلاوة) بالمشغّل نفسه، ويوقف ما قبله.
  /// [id] يميّز المقطع في الحالة (`state.clip`) لتعرض الشاشة زر الإيقاف.
  Future<void> playClip({
    required String id,
    required String path,
    required String title,
    required String artist,
  }) async {
    await stop();
    final player = _ensurePlayer();
    state = QuranPlaybackState(clip: id, loading: true);
    try {
      await player.setAudioSource(
        AudioSource.file(
          path,
          tag: MediaItem(id: 'clip/$id', title: title, artist: artist),
        ),
      );
      await player.play();
    } catch (error) {
      debugPrint('[Yousuf] تعذّر تشغيل المقطع: $error');
      state = const QuranPlaybackState();
    }
  }

  Future<void> stop() async {
    _reset();
    await _player?.stop();
    state = const QuranPlaybackState();
  }

  /// تقديم أو تأخير داخل السورة (التلاوة الكاملة).
  Future<void> seek(Duration position) async => _player?.seek(position);

  /// موضع التشغيل — لشريط التقدّم في شاشة التلاوات.
  Stream<Duration> get positionStream =>
      _player?.positionStream ?? const Stream.empty();
}

final quranPlayerProvider =
    NotifierProvider<QuranPlayerNotifier, QuranPlaybackState>(
      QuranPlayerNotifier.new,
    );
