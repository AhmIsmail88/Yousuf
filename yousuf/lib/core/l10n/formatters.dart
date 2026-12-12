import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../utils/arabic_dates.dart';
import '../utils/arabic_digits.dart';
import 'tr.dart';

/// أيام الأسبوع (الإثنين أولاً) والشهور للغات الواجهة الأخرى.
const _otherWeekdays = <String, List<String>>{
  'tr': [
    'Pazartesi',
    'Salı',
    'Çarşamba',
    'Perşembe',
    'Cuma',
    'Cumartesi',
    'Pazar',
  ],
  'ur': ['پیر', 'منگل', 'بدھ', 'جمعرات', 'جمعہ', 'ہفتہ', 'اتوار'],
  'de': [
    'Montag',
    'Dienstag',
    'Mittwoch',
    'Donnerstag',
    'Freitag',
    'Samstag',
    'Sonntag',
  ],
  'fr': [
    'lundi',
    'mardi',
    'mercredi',
    'jeudi',
    'vendredi',
    'samedi',
    'dimanche',
  ],
};
const _otherMonths = <String, List<String>>{
  'tr': [
    'Ocak',
    'Şubat',
    'Mart',
    'Nisan',
    'Mayıs',
    'Haziran',
    'Temmuz',
    'Ağustos',
    'Eylül',
    'Ekim',
    'Kasım',
    'Aralık',
  ],
  'ur': [
    'جنوری',
    'فروری',
    'مارچ',
    'اپریل',
    'مئی',
    'جون',
    'جولائی',
    'اگست',
    'ستمبر',
    'اکتوبر',
    'نومبر',
    'دسمبر',
  ],
  'de': [
    'Januar',
    'Februar',
    'März',
    'April',
    'Mai',
    'Juni',
    'Juli',
    'August',
    'September',
    'Oktober',
    'November',
    'Dezember',
  ],
  'fr': [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ],
};

/// وحدتا المدة (ساعة، دقيقة) المختصرتان لكل لغة.
const _durationUnits = <String, (String, String)>{
  'en': ('h', 'min'),
  'fr': ('h', 'min'),
  'de': ('Std.', 'Min.'),
  'tr': ('sa', 'dk'),
  'ur': ('گھنٹے', 'منٹ'),
};

/// لغات تكتب الوقت بنظام ٢٤ ساعة.
const _clock24 = {'fr', 'de', 'tr'};

/// لاحقة السنة الهجرية.
const _hijriSuffix = <String, String>{
  'en': 'AH',
  'fr': 'H',
  'de': 'n. H.',
  'tr': 'H',
  'ur': 'ھ',
};

const _enWeekdays = <int, String>{
  DateTime.monday: 'Monday',
  DateTime.tuesday: 'Tuesday',
  DateTime.wednesday: 'Wednesday',
  DateTime.thursday: 'Thursday',
  DateTime.friday: 'Friday',
  DateTime.saturday: 'Saturday',
  DateTime.sunday: 'Sunday',
};

const _enMonths = <int, String>{
  1: 'January',
  2: 'February',
  3: 'March',
  4: 'April',
  5: 'May',
  6: 'June',
  7: 'July',
  8: 'August',
  9: 'September',
  10: 'October',
  11: 'November',
  12: 'December',
};

const _enHijriMonths = <int, String>{
  1: 'Muharram',
  2: 'Safar',
  3: 'Rabi al-Awwal',
  4: 'Rabi al-Akhir',
  5: 'Jumada al-Ula',
  6: 'Jumada al-Akhirah',
  7: 'Rajab',
  8: 'Shaban',
  9: 'Ramadan',
  10: 'Shawwal',
  11: 'Dhu al-Qadah',
  12: 'Dhu al-Hijjah',
};

/// تنسيق الأرقام والتواريخ والأوقات حسب لغة الواجهة وصيغة الأرقام.
///
/// صيغة الأرقام تُقرأ من الثيم ([DigitsTheme]) لا من متغير عام، فيُعاد بناء
/// كل نص يعتمد عليها فور تغييرها. الواجهة الإنجليزية تستخدم 123 دائماً.
extension FormatContext on BuildContext {
  /// هل تُعرض الأرقام هندية (١٢٣)؟
  bool get hindiDigits {
    if (!isArabic) return false;
    final style = Theme.of(this).extension<DigitsTheme>()?.style;
    return (style ?? DigitStyle.hindi) == DigitStyle.hindi;
  }

  /// يحوّل أرقام النص حسب الإعداد.
  String digits(Object text) {
    final value = '$text';
    if (!hindiDigits) return toArabicDigits(value);
    return toArabicDigits(value).replaceAllMapped(
      RegExp('[0-9]'),
      (m) => String.fromCharCode(0x0660 + int.parse(m.group(0)!)),
    );
  }

  /// «الأربعاء ١١ نوفمبر ٢٠٢٦» أو «Wednesday 11 November 2026».
  String formatDate(DateTime date) => isArabic
      ? digits(formatGregorianDate(date))
      : '${weekdayName(date)} ${date.day} ${monthName(date.month)} ${date.year}';

  /// اسم اليوم فقط.
  String weekdayName(DateTime date) {
    if (isArabic) return arabicWeekdays[date.weekday]!;
    return _otherWeekdays[uiLanguage]?[date.weekday - 1] ??
        _enWeekdays[date.weekday]!;
  }

  /// اسم الشهر الميلادي.
  String monthName(int month) {
    if (isArabic) return arabicMonths[month]!;
    return _otherMonths[uiLanguage]?[month - 1] ?? _enMonths[month]!;
  }

  /// اسم الشهر الهجري.
  String hijriMonthName(int month) =>
      isArabic ? (hijriMonths[month] ?? '') : (_enHijriMonths[month] ?? '');

  /// «٣٠ جمادى الأولى ١٤٤٨هـ» أو «30 Jumada al-Ula 1448 AH».
  String formatHijri(HijriDay day) => isArabic
      ? digits(day.formatted)
      : '${day.day} ${_enHijriMonths[day.month]} ${day.year} '
            '${_hijriSuffix[uiLanguage] ?? 'AH'}';

  /// "16:05" ← «٤:٠٥ م» أو «4:05 PM».
  String formatTime(String hhmm, {bool withPeriod = true}) {
    final parts = hhmm.split(':');
    final hour24 = int.parse(parts[0]);
    final minute = parts[1];
    final isPm = hour24 >= 12;
    var hour12 = hour24 % 12;
    if (hour12 == 0) hour12 = 12;
    // الفرنسية والألمانية والتركية تكتب الوقت بنظام ٢٤ ساعة.
    if (_clock24.contains(uiLanguage)) return '$hour24:$minute';
    final period = isArabic ? (isPm ? 'م' : 'ص') : (isPm ? 'PM' : 'AM');
    final text = withPeriod ? '$hour12:$minute $period' : '$hour12:$minute';
    return digits(text);
  }

  /// مدة بالدقائق بعد «بعد»: «ساعتين و٥ دقائق» / «2 h 5 min».
  String formatDuration(int minutes) {
    if (minutes <= 0) return tr('الآن', 'now');
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    if (!isArabic) {
      final (hu, mu) = _durationUnits[uiLanguage] ?? ('h', 'min');
      if (hours == 0) return '$rest $mu';
      return rest == 0 ? '$hours $hu' : '$hours $hu $rest $mu';
    }
    String h() => hours == 1
        ? 'ساعة'
        : hours == 2
        ? 'ساعتين'
        : '${digits(hours)} ${hours <= 10 ? 'ساعات' : 'ساعة'}';
    String m() => rest == 1
        ? 'دقيقة'
        : rest == 2
        ? 'دقيقتين'
        : '${digits(rest)} ${rest <= 10 ? 'دقائق' : 'دقيقة'}';
    if (hours == 0) return m();
    if (rest == 0) return h();
    return '${h()} و${m()}';
  }
}
