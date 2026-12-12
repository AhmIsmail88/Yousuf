/// قسم «المسلمون الجدد»: كتب بلغات عدة (من فهرس المكتبة) ومرئيات عملية
/// للطهارة والصلاة. المرئيات على Hugging Face بجانب كتب المكتبة، تُشاهد بالبث
/// أو تُنزَّل للمشاهدة دون إنترنت. المصادر: `tools/content_builder/
/// new_muslims_books.py` و`D:/كتب/قسم المسلمين الجدد/مرئيات/index.json`.
library;

import '../../history/domain/library_catalog.dart';

class NewMuslimVideo {
  const NewMuslimVideo({
    required this.slug,
    required this.title,
    required this.channel,
    required this.language,
    required this.topic,
    required this.seconds,
    required this.bytes,
  });

  final String slug;
  final String title;

  /// صاحب المحتوى كما في المصدر (يُعرض نسبةً للفضل).
  final String channel;

  /// لغة الشرح: ar أو en.
  final String language;

  /// «طهارة» أو «صلاة».
  final String topic;
  final int seconds;
  final int bytes;

  String get fileName => '$slug.mp4';
  String get url => '${libraryBooksBaseUrl}new_muslims/videos/$fileName';
}

const String videoTopicTahara = 'طهارة';
const String videoTopicSalah = 'صلاة';

/// منشورة بإذن أصحابها لمالك التطبيق، ومحوّلة إلى H.264 ليشغّلها كل جهاز.
const List<NewMuslimVideo> newMuslimVideos = [
  NewMuslimVideo(
    slug: 'ar_istinja_conditions',
    title: 'شروط صحة الاستنجاء',
    channel: 'د. عثمان الخميس',
    language: 'ar',
    topic: videoTopicTahara,
    seconds: 129,
    bytes: 9753463,
  ),
  NewMuslimVideo(
    slug: 'ar_istinja_how',
    title: 'كيفية الاستنجاء',
    channel: 'دار الإفتاء المصرية',
    language: 'ar',
    topic: videoTopicTahara,
    seconds: 94,
    bytes: 7212992,
  ),
  NewMuslimVideo(
    slug: 'ar_wudu',
    title: 'كيفية الوضوء للرجال والنساء بأبسط طريقة',
    channel: 'غسان يوسف بكر',
    language: 'ar',
    topic: videoTopicTahara,
    seconds: 331,
    bytes: 66141930,
  ),
  NewMuslimVideo(
    slug: 'ar_ghusl_janaba',
    title: 'الغسل من الجنابة عملياً — شرح تفصيلي',
    channel: 'غسان يوسف بكر',
    language: 'ar',
    topic: videoTopicTahara,
    seconds: 297,
    bytes: 24109851,
  ),
  NewMuslimVideo(
    slug: 'ar_ghusl_friday',
    title: 'كيف أغتسل غسل الجمعة',
    channel: 'الشيخ سيف العبيدي',
    language: 'ar',
    topic: videoTopicTahara,
    seconds: 219,
    bytes: 23713416,
  ),
  NewMuslimVideo(
    slug: 'ar_salah',
    title: 'تعلم كيفية الصلاة الصحيحة عملياً',
    channel: '',
    language: 'ar',
    topic: videoTopicSalah,
    seconds: 915,
    bytes: 51211680,
  ),
  NewMuslimVideo(
    slug: 'ar_salah_women',
    title: 'صلاة الظهر للنساء — كيفية الصلاة بطريقة سهلة',
    channel: '',
    language: 'ar',
    topic: videoTopicSalah,
    seconds: 430,
    bytes: 26503731,
  ),
  NewMuslimVideo(
    slug: 'en_wudu',
    title: 'How to Make Wudu — Step by Step',
    channel: 'Majed Mahmoud',
    language: 'en',
    topic: videoTopicTahara,
    seconds: 782,
    bytes: 53057286,
  ),
  NewMuslimVideo(
    slug: 'en_ghusl',
    title: 'How Do Muslims Shower (Ghusl)',
    channel: 'Green Lane Masjid',
    language: 'en',
    topic: videoTopicTahara,
    seconds: 197,
    bytes: 19683606,
  ),
  NewMuslimVideo(
    slug: 'en_ghusl_women',
    title: 'How to do Ghusl for Women — Step by Step',
    channel: 'Adam - Islamic Animation',
    language: 'en',
    topic: videoTopicTahara,
    seconds: 260,
    bytes: 83128340,
  ),
  NewMuslimVideo(
    slug: 'en_salah',
    title: 'How to Pray Salah — Step by Step',
    channel: 'Majed Mahmoud',
    language: 'en',
    topic: videoTopicSalah,
    seconds: 1291,
    bytes: 114562356,
  ),
];

/// كتب القسم من فهرس المكتبة.
List<LibraryBook> get newMuslimBooks =>
    libraryCatalog.where((b) => b.section == newMuslimsSection).toList();

/// أسماء اللغات بلغتها (للتصفية).
const Map<String, String> contentLanguageNames = {
  'ar': 'العربية',
  'en': 'English',
  'fr': 'Français',
  'es': 'Español',
  'pt': 'Português',
  'ru': 'Русский',
  'zh': '中文',
  'sw': 'Kiswahili',
  'tr': 'Türkçe',
  'ur': 'اردو',
  'de': 'Deutsch',
  'hi': 'हिन्दी',
  'id': 'Bahasa Indonesia',
};

/// موضوعات الكتب بترتيب مسار التعلّم المقترح: (المفتاح، عربي، إنجليزي).
const List<(String, String, String)> newMuslimTopics = [
  ('أساسيات الإيمان', 'أساسيات الإيمان', 'Understanding Islam'),
  ('دليل عملي', 'دليل عملي', 'Practical guides'),
  ('عقيدة', 'العقيدة', 'Creed'),
  ('وضوء وصلاة', 'الوضوء والصلاة', 'Wudu & prayer'),
  ('طهارة', 'الطهارة', 'Purification'),
  ('فقه المسلم الجديد', 'أحكام المسلم الجديد', 'Rulings for new Muslims'),
  ('أحكام', 'الأحكام', 'Rulings'),
  ('القرآن', 'معاني القرآن الكريم', 'Meanings of the Quran'),
  ('السيرة', 'السيرة النبوية', 'The Prophet’s life'),
  ('التاريخ', 'التاريخ', 'History'),
];
