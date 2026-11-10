import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/platform/adhan_channel.dart';
import '../domain/prayer_times_models.dart';

/// صوت أذان لصلاة واحدة (CONTRACTS §2).
class PrayerSound {
  const PrayerSound({this.mode = 'full', this.sound = 'makkah'});

  /// full | takbir | notification | off
  final String mode;

  /// abdelbaset | menshawi | makkah
  final String sound;

  Map<String, String> toMap() => {'mode': mode, 'sound': sound};

  /// الافتراضي حسب SPEC §8: أذان كامل للجميع، والفجر بصوت مختلف.
  static const defaults = <String, PrayerSound>{
    'fajr': PrayerSound(sound: 'abdelbaset'),
    'dhuhr': PrayerSound(),
    'asr': PrayerSound(),
    'maghrib': PrayerSound(),
    'isha': PrayerSound(),
  };
}

/// إعدادات الحساب والموقع — محلية فقط ولا تُرسل لأي سيرفر (SPEC §10).
class PrayerSettings {
  const PrayerSettings({
    this.location = PrayerLocation.riyadh,
    this.method = CalculationMethod.ummAlQura,
    this.madhab = AsrMadhab.shafi,
    this.highLatRule = HighLatRule.middleOfTheNight,
    this.adjustments = const PrayerAdjustments(),
    this.prayerSounds = PrayerSound.defaults,
    this.prePrayerAlertMinutes = 15,
    this.iqamaReminderMinutes = 0,
    this.respectSilentMode = true,
  });

  final PrayerLocation location;
  final CalculationMethod method;
  final AsrMadhab madhab;
  final HighLatRule highLatRule;
  final PrayerAdjustments adjustments;
  final Map<String, PrayerSound> prayerSounds;
  final int prePrayerAlertMinutes;
  final int iqamaReminderMinutes;
  final bool respectSilentMode;

  /// يبني AdhanConfig المطابق لعقد CONTRACTS §2.
  AdhanConfig toAdhanConfig() => AdhanConfig(
        latitude: location.latitude,
        longitude: location.longitude,
        timezoneId: location.timezoneId,
        method: method.id,
        madhab: madhab.id,
        highLatRule: highLatRule.id,
        adjustments: adjustments.toMap(),
        prayerSounds: prayerSounds.map(
          (key, value) => MapEntry(key, value.toMap()),
        ),
        prePrayerAlertMinutes: prePrayerAlertMinutes,
        iqamaReminderMinutes: iqamaReminderMinutes,
        respectSilentMode: respectSilentMode,
      );
}

/// حفظ واسترجاع إعدادات الصلاة على الجهاز (SPEC §5: shared_preferences).
class PrayerSettingsRepository {
  PrayerSettingsRepository(this._prefs);

  final SharedPreferences _prefs;

  /// يُنشئ المستودع بعد تهيئة التخزين.
  static Future<PrayerSettingsRepository> create() async =>
      PrayerSettingsRepository(await SharedPreferences.getInstance());

  static const _kLat = 'prayer.location.lat';
  static const _kLng = 'prayer.location.lng';
  static const _kTz = 'prayer.location.tz';
  static const _kCity = 'prayer.location.city';
  static const _kMethod = 'prayer.method';
  static const _kMadhab = 'prayer.madhab';
  static const _kHighLat = 'prayer.high_lat';
  static const _kPreAlert = 'prayer.pre_alert_minutes';
  static const _kIqama = 'prayer.iqama_minutes';
  static const _kSilent = 'prayer.respect_silent';

  static String _adjKey(String prayer) => 'prayer.adjustment.$prayer';

  /// يحمّل الإعدادات — افتراضيات الرياض عند أول تشغيل.
  PrayerSettings load() {
    final latitude = _prefs.getDouble(_kLat);
    if (latitude == null) return const PrayerSettings();
    return PrayerSettings(
      location: PrayerLocation(
        latitude: latitude,
        longitude: _prefs.getDouble(_kLng) ?? PrayerLocation.riyadh.longitude,
        timezoneId: _prefs.getString(_kTz) ?? PrayerLocation.riyadh.timezoneId,
        cityName: _prefs.getString(_kCity),
      ),
      method: CalculationMethod.fromId(_prefs.getString(_kMethod)),
      madhab: AsrMadhab.fromId(_prefs.getString(_kMadhab)),
      highLatRule: HighLatRule.fromId(_prefs.getString(_kHighLat)),
      adjustments: PrayerAdjustments(
        fajr: _prefs.getInt(_adjKey('fajr')) ?? 0,
        sunrise: _prefs.getInt(_adjKey('sunrise')) ?? 0,
        dhuhr: _prefs.getInt(_adjKey('dhuhr')) ?? 0,
        asr: _prefs.getInt(_adjKey('asr')) ?? 0,
        maghrib: _prefs.getInt(_adjKey('maghrib')) ?? 0,
        isha: _prefs.getInt(_adjKey('isha')) ?? 0,
      ),
      prePrayerAlertMinutes: _prefs.getInt(_kPreAlert) ?? 15,
      iqamaReminderMinutes: _prefs.getInt(_kIqama) ?? 0,
      respectSilentMode: _prefs.getBool(_kSilent) ?? true,
    );
  }

  /// يحفظ الإعدادات محلياً.
  Future<void> save(PrayerSettings settings) async {
    await _prefs.setDouble(_kLat, settings.location.latitude);
    await _prefs.setDouble(_kLng, settings.location.longitude);
    await _prefs.setString(_kTz, settings.location.timezoneId);
    final cityName = settings.location.cityName;
    if (cityName != null) await _prefs.setString(_kCity, cityName);
    await _prefs.setString(_kMethod, settings.method.id);
    await _prefs.setString(_kMadhab, settings.madhab.id);
    await _prefs.setString(_kHighLat, settings.highLatRule.id);
    await _prefs.setInt(_kPreAlert, settings.prePrayerAlertMinutes);
    await _prefs.setInt(_kIqama, settings.iqamaReminderMinutes);
    await _prefs.setBool(_kSilent, settings.respectSilentMode);
    final adjustments = settings.adjustments;
    await _prefs.setInt(_adjKey('fajr'), adjustments.fajr);
    await _prefs.setInt(_adjKey('sunrise'), adjustments.sunrise);
    await _prefs.setInt(_adjKey('dhuhr'), adjustments.dhuhr);
    await _prefs.setInt(_adjKey('asr'), adjustments.asr);
    await _prefs.setInt(_adjKey('maghrib'), adjustments.maghrib);
    await _prefs.setInt(_adjKey('isha'), adjustments.isha);
  }

  /// يرسل الإعدادات لمحرك الأذان ويعيد حالته (أندرويد فقط).
  Future<AdhanStatus?> applyToEngine(
    PrayerSettings settings, {
    AdhanChannel? channel,
  }) async {
    if (!AdhanChannel.isSupported) return null;
    final bridge = channel ?? AdhanChannel();
    await bridge.applyConfig(settings.toAdhanConfig());
    return bridge.status();
  }
}
