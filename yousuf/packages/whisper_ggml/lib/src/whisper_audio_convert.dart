import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:universal_io/io.dart';

/// Class used to convert any audio file to wav
class WhisperAudioConvert {
  ///
  const WhisperAudioConvert({
    required this.audioInput,
    required this.audioOutput,
  });

  /// Input audio file
  final File audioInput;

  /// Output audio file
  /// Overwriten if already exist
  final File audioOutput;

  /// convert [audioInput] to wav file
  Future<File?> convert() async {
    if (Platform.isWindows || Platform.isLinux) {
      return _convertWithFfmpegCli();
    }

    // Yousuf patch: ffmpeg-kit removed (~57 MB of native libraries). The app
    // records 16 kHz mono PCM16 WAV, which whisper.cpp reads directly, so no
    // conversion is ever needed on Android/iOS; other inputs pass through as-is.
    debugPrint('WhisperAudioConvert: no converter on mobile — passing audio through');
    return null;
  }

  /// ffmpeg_kit has no Windows or Linux implementation, so those platforms
  /// use an `ffmpeg` executable from PATH instead. Returns null when ffmpeg
  /// is missing or fails; callers then transcribe the original file, which
  /// works as long as it is already a 16 kHz mono WAV.
  Future<File?> _convertWithFfmpegCli() async {
    try {
      final ProcessResult result = await Process.run('ffmpeg', [
        '-y',
        '-i',
        audioInput.path,
        '-ar',
        '16000',
        '-ac',
        '1',
        '-c:a',
        'pcm_s16le',
        audioOutput.path,
      ]);
      if (result.exitCode == 0) {
        return audioOutput;
      }
      debugPrint(
        'File convertion error with exitCode ${result.exitCode}: '
        '${result.stderr}',
      );
    } on ProcessException {
      debugPrint(
        'ffmpeg not found on PATH; passing audio through unconverted. '
        'Input must be a 16 kHz mono WAV.',
      );
    }
    return null;
  }
}
