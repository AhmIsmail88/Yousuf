# بناء نسخة release — يوسف

## الأمر

```powershell
cd yousuf
flutter build apk --release
# الملف: build/app/outputs/flutter-apk/app-release.apk
```

التوقيع الحالي بمفتاح **debug** (قابل للتثبيت المباشر، غير جاهز للمتجر).
قبل النشر: أنشئ keystore وضع `signingConfig` في `android/app/build.gradle.kts`.

## اعتبارات R8 (مهمة)

نسخة release تُقلّص الكود بـ R8. أي مكتبة تعتمد على الانعكاس قد تنهار عند
الإقلاع إن حُذفت أصنافها. حدث هذا فعلاً:

```
FATAL EXCEPTION: main
java.lang.RuntimeException: Unable to get provider androidx.startup.InitializationProvider:
  Failed to create an instance of class androidx.work.impl.WorkDatabase
```

**السبب:** WorkManager يبني اسم `WorkDatabase_Impl` (Room) في وقت التشغيل
عبر الانعكاس، فحذفه/أعاد تسميته R8.

**المعالجة (ثلاث طبقات):**

1. `android/app/proguard-rules.pro` — إبقاء Room وWorkManager وandroidx.startup
   وDataStore ومحرك الأذان.
2. `build.gradle.kts` — تمرير ملف القواعد صراحةً مع `isMinifyEnabled = true`.
3. `YousufApplication` + المانيفست — تعطيل بادئ WorkManager التلقائي،
   وتهيئته يدوياً داخل `runCatching` مع `AdhanService.createChannels`،
   فأي فشل لاحق لا يُسقط التطبيق.

## تحديث قاعدة المحتوى بعد ترقية التطبيق

`ContentDb.openFromAsset` كان ينسخ `assets/db/content.sqlite` مرة واحدة فقط،
فالأجهزة التي ثُبّت عليها نسخة قديمة تبقى على قاعدة قديمة (ظهر ذلك كأذكار
فارغة). الآن اسم النسخة المحلية يحمل حجم الأصل:

```
content_<byteLength>.sqlite
```

فتغيّر المحتوى ⇒ اسم جديد ⇒ نسخ جديد، وتُحذف النسخ القديمة (عدا الملف
المفتوح). لا يمسّ الحذف أي ملف آخر.

## التحقق على جهاز حقيقي

```powershell
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -n app.yousuf/.MainActivity
adb shell pidof app.yousuf
adb logcat -d | Select-String 'FATAL|E/flutter'
```

تم التحقق على MTN-NX1 (Android 16): الإقلاع، الترحيب، الرئيسية، الأذكار
ببطاقاتها، ومركز التحميلات مع تنزيل صفحة كاملة والاحتفاظ بها بعد الترقية.

## الحجم

APK شامل لكل المعماريات ≈ 65.9 م.ب. نسخة أصغر لجهاز واحد:

```powershell
flutter build apk --release --target-platform android-arm64
```

## ملاحظات إصدار 1.0.0+1 (2026-11-11)

| البند | التفصيل |
| --- | --- |
| الأرقام | `DigitsTheme` (ThemeExtension) + `AppTheme.of(brightness, digitStyle)`؛ التبديل ١٢٣↔123 يُحدّث الواجهة فوراً بلا إعادة تشغيل (تحقق بصري: `0`→`٠` و`1`→`١` داخل الإعدادات) |
| اللغة | `_resolveLocale` كان يفرض `ar`؛ صار يُرجع اللغة المختارة إن كانت مدعومة → التبديل فوري (تبويبات Home/Quran/Adhkar/My Prayer) |
| إيقاف الأذان | شريط عام في `MaterialApp.builder` + `AdhanService.isPlaying` (انظر `ADHAN-AUDIO.md` §٦) |
| وضع الأطفال | بلاطة «الأطفال» في شبكة الرئيسية (بدل «الزكاة» غير المنفّذة) |
| الإصدار | `1.0.0+1` — **لم يُرفع** في هذا الإصدار |
| الحجم | 67.94 MB |
| SHA-256 | `E3ECB0B9A314A4046B7480B162A44A87FC048BB0C20BB315D07B8A28E31263BE` |
| الاختبارات | `flutter analyze` نظيف · `flutter test` 141 اختباراً |
