import 'dart:io';

import 'package:yousuf/features/recitations/domain/recitation_catalog.dart';

/// يحمّل فهرس التلاوات الحقيقي مع توقيتات صورية لقرّاء المصحف (يكفي أن
/// يكونوا «مؤقَّتين»؛ التوقيت نفسه يُختبر في recitations_test).
void loadTestRecitationLibrary({
  List<String> timed = const [
    'minshawi_murattal',
    'husary_murattal',
    'husary_mujawwad',
    'afasy_murattal',
    'sudais_murattal',
  ],
}) {
  final catalog = File('assets/audio/recitations.json').readAsStringSync();
  final timings = '{"timings":{${timed.map((id) => '"$id":[]').join(',')}}}';
  RecitationLibrary.instance = RecitationLibrary.parse(catalog, timings);
}
