import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// إعداد محرك الأذان — يطابق CONTRACTS §2 حرفياً.
class AdhanConfig {
  const AdhanConfig({
    required this.latitude,
    required this.longitude,
    required this.timezoneId,
    required this.method,
    required this.madhab,
    required this.highLatRule,
    required this.adjustments,
    required this.prayerSounds,
    required this.prePrayerAlertMinutes,
    required this.iqamaReminderMinutes,
    required this.respectSilentMode,
  });

  final double latitude;
  final double longitude;
  final String timezoneId;
  final String method;
  final String madhab;
  final String highLatRule;
  final Map<String, int> adjustments;

  /// لكل صلاة: {'mode': full|takbir|notification|off, 'sound': abdelbaset|menshawi|makkah}
  final Map<String, Map<String, String>> prayerSounds;

  final int prePrayerAlertMinutes;
  final int iqamaReminderMinutes;
  final bool respectSilentMode;

  Map<String, Object?> toMap() => {
        'latitude': latitude,
        'longitude': longitude,
        'timezoneId': timezoneId,
        'method': method,
        'madhab': madhab,
        'highLatRule': highLatRule,
        'adjustments': adjustments,
        'prayerSounds': prayerSounds,
        'prePrayerAlertMinutes': prePrayerAlertMinutes,
        'iqamaReminderMinutes': iqamaReminderMinutes,
        'respectSilentMode': respectSilentMode,
      };
}

/// منبّه مجدول يعيده المحرك.
class AdhanAlarm {
  const AdhanAlarm({
    required this.prayer,
    required this.epochMs,
    required this.kind,
  });

  final String prayer;
  final int epochMs;
  final String kind; // adhan | pre_prayer | test

  factory AdhanAlarm.fromMap(Map<Object?, Object?> map) => AdhanAlarm(
        prayer: map['prayer'] as String? ?? '',
        epochMs: (map['epochMs'] as num?)?.toInt() ?? 0,
        kind: map['kind'] as String? ?? 'adhan',
      );
}

/// حالة محرك الأذان (CONTRACTS §1: getStatus).
class AdhanStatus {
  const AdhanStatus({
    required this.exactAlarmAllowed,
    required this.notificationsAllowed,
    required this.batteryOptimized,
    required this.nextAlarms,
  });

  final bool exactAlarmAllowed;
  final bool notificationsAllowed;
  final bool batteryOptimized;
  final List<AdhanAlarm> nextAlarms;

  /// حالة محايدة على المنصات غير المدعومة.
  static const unsupported = AdhanStatus(
    exactAlarmAllowed: true,
    notificationsAllowed: true,
    batteryOptimized: false,
    nextAlarms: [],
  );

  factory AdhanStatus.fromMap(Map<Object?, Object?> map) => AdhanStatus(
        exactAlarmAllowed: map['exactAlarmAllowed'] as bool? ?? false,
        notificationsAllowed: map['notificationsAllowed'] as bool? ?? false,
        batteryOptimized: map['batteryOptimized'] as bool? ?? false,
        nextAlarms: ((map['nextAlarms'] as List?) ?? const [])
            .whereType<Map<Object?, Object?>>()
            .map(AdhanAlarm.fromMap)
            .toList(growable: false),
      );
}

/// نتيجة الجدولة (CONTRACTS §1: applyConfig / testAdhanIn).
class AdhanSchedule {
  const AdhanSchedule({required this.scheduled, required this.nextEpochMs});

  final int scheduled;
  final int nextEpochMs;

  static const empty = AdhanSchedule(scheduled: 0, nextEpochMs: 0);

  factory AdhanSchedule.fromMap(Map<Object?, Object?>? map) => AdhanSchedule(
        scheduled: (map?['scheduled'] as num?)?.toInt() ?? 0,
        nextEpochMs: (map?['next'] as num?)?.toInt() ?? 0,
      );
}

/// جسر قناة `yousuf/adhan` مع محرك الأذان الأصلي (SPEC §6، CONTRACTS §1).
class AdhanChannel {
  AdhanChannel({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('yousuf/adhan');

  final MethodChannel _channel;

  /// المحرك متاح على أندرويد فقط (iOS: إشعارات فقط).
  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  Future<AdhanSchedule> applyConfig(AdhanConfig config) async {
    if (!isSupported) return AdhanSchedule.empty;
    final result =
        await _channel.invokeMapMethod<Object?, Object?>('applyConfig', config.toMap());
    return AdhanSchedule.fromMap(result);
  }

  Future<AdhanStatus> status() async {
    if (!isSupported) return AdhanStatus.unsupported;
    final result = await _channel.invokeMapMethod<Object?, Object?>('getStatus');
    return AdhanStatus.fromMap(result ?? const {});
  }

  Future<bool> requestExactAlarm() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('requestExactAlarm') ?? false;
  }

  Future<bool> openBatterySettings() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('openBatterySettings') ?? false;
  }

  Future<bool> previewSound(String soundId) async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('previewSound', {'soundId': soundId}) ??
        false;
  }

  Future<bool> stopSound() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('stopSound') ?? false;
  }

  Future<AdhanSchedule> testAdhanIn(int seconds) async {
    if (!isSupported) return AdhanSchedule.empty;
    final result = await _channel
        .invokeMapMethod<Object?, Object?>('testAdhanIn', {'seconds': seconds});
    return AdhanSchedule.fromMap(result);
  }
}
