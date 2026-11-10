# عقد الواجهات — M1 (CONTRACTS v1)

ملزم للطرفين Dart وKotlin معاً. أي تعديل هنا يُطبَّق في الطرفين ضمن نفس التغيير.

## 1. القناة

MethodChannel: `yousuf/adhan`

| الدالة | المدخلات | الناتج |
| --- | --- | --- |
| `applyConfig` | Map (AdhanConfig §2) | `{scheduled: int, next: long}` — عدد المنبّهات المجدولة وepochMs للأقرب (0 إن لا شيء) |
| `getStatus` | — | `{exactAlarmAllowed: bool, notificationsAllowed: bool, batteryOptimized: bool, nextAlarms: [{prayer: String, epochMs: long, kind: String}]}` — kind ∈ `adhan`, `pre_prayer`, `test` |
| `requestExactAlarm` | — | bool (فُتحت شاشة النظام) |
| `openBatterySettings` | — | bool |
| `previewSound` | `{soundId: String}` | bool |
| `stopSound` | — | bool |
| `testAdhanIn` | `{seconds: int}` | `{scheduled: int, next: long}` |

## 2. AdhanConfig (JSON — يرسله Dart عبر applyConfig)

```json
{
  "latitude": 24.7136,
  "longitude": 46.6753,
  "timezoneId": "Asia/Riyadh",
  "method": "umm_al_qura",
  "madhab": "shafi",
  "highLatRule": "middle_of_the_night",
  "adjustments": {"fajr": 0, "sunrise": 0, "dhuhr": 0, "asr": 0, "maghrib": 0, "isha": 0},
  "prayerSounds": {
    "fajr":    {"mode": "full", "sound": "abdelbaset"},
    "dhuhr":   {"mode": "full", "sound": "makkah"},
    "asr":     {"mode": "full", "sound": "makkah"},
    "maghrib": {"mode": "full", "sound": "makkah"},
    "isha":    {"mode": "full", "sound": "menshawi"}
  },
  "prePrayerAlertMinutes": 15,
  "iqamaReminderMinutes": 0,
  "respectSilentMode": true
}
```

- `method` ∈ umm_al_qura, egyptian, mwl, isna, karachi, kuwait, qatar, dubai, singapore, turkey, tehran, custom
- `madhab` ∈ shafi, hanafi · `highLatRule` ∈ middle_of_the_night, seventh_of_the_night, twilight_angle
- `adjustments` بالدقائق، −30..+30 لكل صلاة
- `mode` ∈ full, takbir, notification, off · `sound` ∈ abdelbaset, menshawi, makkah (الأصول غير موجودة بعد — §6)
- `prePrayerAlertMinutes`: 0 = مطفأ، وإلا 5..30 · `iqamaReminderMinutes`: 0 = مطفأ
- الجمعة تُجدول كظهر؛ تذكير سورة الكهف مؤجل لم بعده.

## 3. أسماء الصلوات الموحدة (الطرفان)

`fajr, sunrise, dhuhr, asr, maghrib, isha` (+ `last_third_of_night, duha` للعرض فقط، لا تُجدول).
العرض النصي: `HH:mm` بتوقيت `timezoneId` الخاص بالموقع — **ليس** بتوقيت الجهاز.

## 4. ملف مرجع التطابق (`yousuf/tools/parity/reference_times.json`)

```json
{
  "generatedAt": "2026-11-10T00:00:00Z",
  "cities": [
    {"id": "riyadh", "name": "الرياض", "lat": 24.7136, "lng": 46.6753, "tz": "Asia/Riyadh", "method": "umm_al_qura", "madhab": "shafi"}
  ],
  "times": {
    "riyadh|2026-11-10": {"fajr": "04:46", "sunrise": "06:05", "dhuhr": "11:38", "asr": "14:47", "maghrib": "17:09", "isha": "18:39"}
  }
}
```

تولّده Dart (مصدر الحقيقة للعرض) ويقارنه اختبار Kotlin: **تطابق تام بالدقيقة**.

## 5. قيم مرجعية للاختبار (جُمعت من الويب بتاريخ 2026-11-10)

**الرياض (طريقة أم القرى)** — توافق 4 مواقع (tawkit.net، muslimpro، islamicfinder، timesprayer):
الفجر 04:46 · الشروق 06:05 · الظهر 11:38 · العصر 14:47 · المغرب 17:09 · العشاء 18:39
(نطاق بين المصادر: الظهر 11:37–38، العصر 14:46–47)

**القاهرة (الهيئة المصرية العامة للمساحة)** — توافق 4 مواقع (islamicfinder، muslimpro، timesprayer، prayertim.es):
الفجر 04:46 · الشروق 06:15 · الظهر 11:39 · العصر 14:41 · المغرب 17:02 · العشاء 18:21
(نطاق بين المصادر: الشروق 06:15–16، الظهر 11:38–40، العصر 14:40–41، المغرب 17:02–03، العشاء 18:21–22)

**قاعدة القبول في مرحلة التطوير:** فرق ≤ 2 دقيقة (المصادر ثانوية). قبل إصدار المتجر يُشدَّد إلى ≤ 1 دقيقة مقابل تقويم أم القرى وهيئة المساحة المصرية مباشرة (SPEC §11). عند تجاوز الحد: فشل صريح برسالة تشرح الاحتمال (اختلاف طريقة حساب الموقع المصدر).

### قيد معروف — Africa/Casablanca

بيانات `package:timezone` لا تُمثّل قاعدة المغرب (UTC+1 دائم مع استثناء رمضان) بشكل صحيح
في التواريخ المستقبلية: Dart يعطي +00 بينما Java/Kotlin يعطي +01 (وهو الصحيح فلكياً —
الظهر 13:15 لا 12:15). لذلك:

- المدينة مستبعدة من طقم التطابق مؤقتاً (مكانها `Africa/Accra` في `cities.json`).
- **TODO قبل دعم المغرب:** تحديث بيانات timezone أو إضافة قاعدة تعويض موثقة للمغرب.
- أثر محتمل إن أضيفت المدينة دون إصلاح: انحراف ساعة في **عرض** المواقيت على Dart،
  بينما جدولة Kotlin تبقى صحيحة — لا يُنشر بهذه الحالة.

## 6. أصوات الأذان (حالة خاصة)

`soundId`: abdelbaset | menshawi | makkah — التسجيلات بانتظار أذونات مكتوبة وغير موجودة في المستودع.
على Kotlin: إن غاب ملف الصوت **لا تفشل** — استخدم إشعاراً عالياً بدلاً منه وسجّل TODO.
