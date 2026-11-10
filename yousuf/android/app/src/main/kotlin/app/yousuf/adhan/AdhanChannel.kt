package app.yousuf.adhan

import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.runBlocking

/**
 * الجسر `yousuf/adhan` — مطابق لعقد CONTRACTS §1 (SPEC §6).
 */
class AdhanChannel private constructor(private val context: Context) :
    MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "yousuf/adhan"

        fun register(context: Context, messenger: BinaryMessenger) {
            val channel = MethodChannel(messenger, CHANNEL_NAME)
            channel.setMethodCallHandler(AdhanChannel(context.applicationContext))
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "applyConfig" -> inBackground(result) {
                val config = AdhanConfig.fromMap(call.arguments as? Map<*, *> ?: emptyMap<Any, Any>())
                if (config == null) {
                    mapOf("scheduled" to 0, "next" to 0L)
                } else {
                    runBlocking { AdhanPrefs.save(context, config) }
                    val scheduled = AdhanScheduler.scheduleNext(context, config)
                    mapOf("scheduled" to scheduled.scheduled, "next" to scheduled.nextEpochMs)
                }
            }

            "getStatus" -> inBackground(result) { statusMap() }

            "requestExactAlarm" -> result.success(openExactAlarmSettings())

            "openBatterySettings" -> result.success(openBatterySettings())

            "previewSound" -> result.success(
                previewSound(call.argument<String>("soundId") ?: "makkah"),
            )

            "stopSound" -> {
                context.startService(
                    Intent(context, AdhanService::class.java)
                        .setAction(AdhanService.ACTION_STOP),
                )
                result.success(true)
            }

            "testAdhanIn" -> inBackground(result) {
                val seconds = call.argument<Int>("seconds") ?: 30
                val scheduled = AdhanScheduler.scheduleTest(context, seconds)
                mapOf("scheduled" to scheduled.scheduled, "next" to scheduled.nextEpochMs)
            }

            else -> result.notImplemented()
        }
    }

    /** ينفّذ العملية في خيط خلفي (DataStore suspending) ويرد على الخيط الرئيسي. */
    private fun inBackground(result: MethodChannel.Result, block: () -> Any?) {
        Thread {
            val value = try {
                block()
            } catch (_: Exception) {
                null
            }
            mainHandler.post { result.success(value) }
        }.start()
    }

    private fun statusMap(): Map<String, Any> {
        val notifications = NotificationManagerCompat.from(context)
        val alarmManager = context.getSystemService(AlarmManager::class.java)
        val powerManager = context.getSystemService(PowerManager::class.java)
        val config = runBlocking { AdhanPrefs.load(context) }

        val nextAlarms = if (config == null) {
            emptyList<Map<String, Any>>()
        } else {
            PrayerCalc.upcomingAdhans(config, 3).map { item ->
                mapOf(
                    "prayer" to item.prayer.name.lowercase(),
                    "epochMs" to item.instant.toEpochMilliseconds(),
                    "kind" to "adhan",
                )
            }
        }

        return mapOf(
            "exactAlarmAllowed" to (
                Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                    alarmManager?.canScheduleExactAlarms() == true
                ),
            "notificationsAllowed" to notifications.areNotificationsEnabled(),
            "batteryOptimized" to !(
                powerManager?.isIgnoringBatteryOptimizations(context.packageName) ?: false
                ),
            "nextAlarms" to nextAlarms,
        )
    }

    private fun openExactAlarmSettings(): Boolean = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.startActivity(
                Intent(
                    Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                    Uri.parse("package:${context.packageName}"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
        true
    } catch (_: Exception) {
        false
    }

    private fun openBatterySettings(): Boolean = try {
        context.startActivity(
            Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        true
    } catch (_: Exception) {
        false
    }

    private fun previewSound(soundId: String): Boolean = try {
        // TODO(SPEC §4): الأصوات غير مضافة بعد — نتحقق من وجود الملف أولاً.
        context.assets.openFd("adhan/$soundId.mp3").close()
        context.startForegroundService(
            Intent(context, AdhanService::class.java).apply {
                action = AdhanService.ACTION_PLAY
                putExtra("prayer", "fajr")
                putExtra("kind", "test")
            },
        )
        true
    } catch (_: Exception) {
        false
    }
}
