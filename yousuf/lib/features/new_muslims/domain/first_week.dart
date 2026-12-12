/// مسار «أول أسبوع بعد الشهادة» وروابط IslamHouse (مرئيات وكتب لا تُنسخ).
/// يُبنى assets/new_muslims/first_week.json بـ
/// tools/content_builder/islamic_library_first_week.py.
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// رابط إلى صفحة الناشر (مرئي أو كتاب): يُفتح في المتصفح.
class PublisherLink {
  const PublisherLink({
    required this.id,
    required this.title,
    required this.language,
    required this.topic,
    required this.credit,
    required this.url,
  });

  factory PublisherLink.video(Map<String, dynamic> j) => PublisherLink(
    id: j['id'] as String,
    title: j['title'] as String,
    language: j['language'] as String,
    topic: j['topic'] as String,
    credit: j['credit'] as String,
    url: j['url'] as String,
  );

  factory PublisherLink.book(Map<String, dynamic> j) => PublisherLink(
    id: j['id'] as String,
    title: j['title'] as String,
    language: j['language'] as String,
    topic: j['topic'] as String,
    credit: j['author'] as String,
    url: j['url'] as String,
  );

  final String id;
  final String title;
  final String language;

  /// للمرئيات: ablution | prayer | shahada | ablution_and_prayer؛
  /// وللكتب مفتاح من newMuslimTopics.
  final String topic;
  final String credit;
  final String url;
}

/// مصدر في يوم من المسار: كتاب في المكتبة، أو مرئي، أو رابط.
class WeekResource {
  const WeekResource({this.book, this.video, this.link, this.url, this.label});

  factory WeekResource.fromJson(Map<String, dynamic> j) => WeekResource(
    book: j['book'] as String?,
    video: j['video'] as String?,
    link: j['link'] as String?,
    url: j['url'] as String?,
    label: j['label'] as String?,
  );

  /// معرّف كتاب المكتبة.
  final String? book;

  /// معرّف مرئي في [FirstWeek.videos].
  final String? video;

  /// معرّف كتاب «رابط فقط» في [FirstWeek.links].
  final String? link;
  final String? url;
  final String? label;
}

class WeekDay {
  const WeekDay({
    required this.day,
    required this.title,
    required this.summary,
    required this.exercise,
    required this.resources,
  });

  factory WeekDay.fromJson(Map<String, dynamic> j) => WeekDay(
    day: j['day'] as int,
    title: j['title'] as String,
    summary: j['summary'] as String,
    exercise: j['exercise'] as String,
    resources: [
      for (final r in j['resources'] as List)
        WeekResource.fromJson(r as Map<String, dynamic>),
    ],
  );

  final int day;
  final String title;
  final String summary;
  final String exercise;
  final List<WeekResource> resources;
}

class WeekTrack {
  const WeekTrack({
    required this.title,
    required this.introduction,
    required this.underReview,
    required this.days,
  });

  factory WeekTrack.fromJson(Map<String, dynamic> j) => WeekTrack(
    title: j['title'] as String,
    introduction: j['introduction'] as String,
    underReview: j['review'] != 'approved',
    days: [
      for (final d in j['days'] as List)
        WeekDay.fromJson(d as Map<String, dynamic>),
    ],
  );

  final String title;
  final String introduction;

  /// نص تعليمي جديد لم تكتمل مراجعته الشرعية.
  final bool underReview;
  final List<WeekDay> days;
}

class FirstWeek {
  const FirstWeek({
    required this.tracks,
    required this.videos,
    required this.links,
  });

  factory FirstWeek.fromJson(Map<String, dynamic> j) => FirstWeek(
    tracks: {
      for (final e in (j['tracks'] as Map<String, dynamic>).entries)
        e.key: WeekTrack.fromJson(e.value as Map<String, dynamic>),
    },
    videos: [
      for (final v in j['videos'] as List)
        PublisherLink.video(v as Map<String, dynamic>),
    ],
    links: [
      for (final b in j['links'] as List)
        PublisherLink.book(b as Map<String, dynamic>),
    ],
  );

  /// اللغة ← المسار.
  final Map<String, WeekTrack> tracks;
  final List<PublisherLink> videos;
  final List<PublisherLink> links;

  PublisherLink? video(String id) => _find(videos, id);
  PublisherLink? link(String id) => _find(links, id);

  static PublisherLink? _find(List<PublisherLink> list, String id) {
    for (final l in list) {
      if (l.id == id) return l;
    }
    return null;
  }
}

final firstWeekProvider = FutureProvider<FirstWeek>((ref) async {
  final text = await rootBundle.loadString(
    'assets/new_muslims/first_week.json',
  );
  return FirstWeek.fromJson(jsonDecode(text) as Map<String, dynamic>);
});

/// موضوعات مرئيات IslamHouse: (المفتاح، عربي، إنجليزي).
const List<(String, String, String)> publisherVideoTopics = [
  ('shahada', 'الشهادة', 'The shahada'),
  ('ablution', 'الوضوء', 'Ablution'),
  ('prayer', 'الصلاة', 'Prayer'),
  (
    'ablution_and_prayer',
    'الوضوء والصلاة (سلسلة)',
    'Ablution & prayer (series)',
  ),
];
