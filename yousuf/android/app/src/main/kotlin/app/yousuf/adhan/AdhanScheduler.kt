package app.yousuf.adhan

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import app.yousuf.MainActivity
import kotlinx.datetime.Clock

/**
 * جدولة الأذان بـ AlarmManager.setAlarmClock لأقرب 5 صلوات + تنبيهات
 * ما قبل الصلاة (SPEC §6). تُلغى القديمة وتُضبط من جديد في كل مرة.
 */
object AdhanScheduler {
    private const val REQUEST_ADHAN_BASE = 1000
    private const val REQUEST_PRE_BASE = 2000
    private const val REQUEST_TEST = 9000
    private const val MAX_ADHAN_ALARMS = 5

    data class ScheduleResult(val scheduled: Int, val nextEpochMs: Long)

    fun scheduleNext(context: Context, config: AdhanConfig): ScheduleResult {
        val alarmManager = context.getSystemService(AlarmManager::class.java)
            ?: return ScheduleResult(0, 0L)
        cancelAll(context)
        val now = Clock.System.now().toEpochMilliseconds()
        val adhans = PrayerCalc.upcomingAdhans(config, MAX_ADHAN_ALARMS)
        var scheduled = 0
        var next = 0L
        adhans.forEachIndexed { index, item ->
            val at = item.instant.toEpochMilliseconds()
            if (at <= now) return@forEachIndexed
            setAlarm(
                context, alarmManager, REQUEST_ADHAN_BASE + index, at,
                kind = "adhan", prayer = item.prayer.name.lowercase(),
            )
            scheduled++
            if (next == 0L || at < next) next = at
            val lead = config.prePrayerAlertMinutes
            if (lead in 5..30) {
                val preAt = at - lead * 60_000L
                if (preAt > now) {
                    setAlarm(
                        context, alarmManager, REQUEST_PRE_BASE + index, preAt,
                        kind = "pre_prayer", prayer = item.prayer.name.lowercase(),
                    )
                    scheduled++
                }
            }
        }
        return ScheduleResult(scheduled, next)
    }

    /** منبّه تجريبي بعد [seconds] ثانية (زر «جرّب الأذان»). */
    fun scheduleTest(context: Context, seconds: Int): ScheduleResult {
        val am = context.getSystemService(AlarmManager::class.java)
            ?: return ScheduleResult(0, 0L)
        val at = Clock.System.now().toEpochMilliseconds() +
            seconds.coerceIn(5, 3600) * 1000L
        setAlarm(context, am, REQUEST_TEST, at, kind = "test", prayer = "fajr")
        return ScheduleResult(1, at)
    }

    /** هل توجد منبّهات مجدولة فعلاً؟ (لفحص SafetyNetWorker). */
    fun hasScheduledAlarms(context: Context): Boolean =
        findPendingIntent(context, REQUEST_ADHAN_BASE) != null

    fun cancelAll(context: Context) {
        val am = context.getSystemService(AlarmManager::class.java) ?: return
        for (i in 0 until MAX_ADHAN_ALARMS) {
            cancelRequest(context, am, REQUEST_ADHAN_BASE + i)
            cancelRequest(context, am, REQUEST_PRE_BASE + i)
        }
        // لا نلغي منبّه التجربة (REQUEST_TEST): قد يكون المستخدم ينتظره الآن
        // بعد ضغط «جرّب الأذان»، وإلغاؤه هنا يجعل التجربة تنتهي صامتة.
    }

    private fun cancelRequest(context: Context, am: AlarmManager, requestCode: Int) {
        val pi = findPendingIntent(context, requestCode) ?: return
        am.cancel(pi)
        pi.cancel()
    }

    private fun setAlarm(
        context: Context,
        am: AlarmManager,
        requestCode: Int,
        atEpochMs: Long,
        kind: String,
        prayer: String,
    ) {
        val pi = broadcastIntent(
            context, requestCode, atEpochMs, kind, prayer,
            PendingIntent.FLAG_UPDATE_CURRENT,
        ) ?: return
        val showIntent = PendingIntent.getActivity(
            context,
            requestCode,
            Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        try {
            am.setAlarmClock(AlarmManager.AlarmClockInfo(atEpochMs, showIntent), pi)
        } catch (_: SecurityException) {
            // Android 14+: بدون إذن SCHEDULE_EXACT_ALARM يُمنع setAlarmClock.
            // نجدول منبّهاً تقريبياً بدل الفشل الصامت، ويجب تنبيه المستخدم
            // لمنح الإذن من خطوة الجاهزية (CONTRACTS §1: requestExactAlarm).
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atEpochMs, pi)
        }
    }

    private fun findPendingIntent(context: Context, requestCode: Int): PendingIntent? =
        broadcastIntent(context, requestCode, 0L, "adhan", "", PendingIntent.FLAG_NO_CREATE)

    private fun broadcastIntent(
        context: Context,
        requestCode: Int,
        atEpochMs: Long,
        kind: String,
        prayer: String,
        flags: Int,
    ): PendingIntent? {
        val intent = Intent(context, AdhanReceiver::class.java).apply {
            putExtra("prayer", prayer)
            putExtra("kind", kind)
            putExtra("epochMs", atEpochMs)
        }
        return PendingIntent.getBroadcast(
            context, requestCode, intent, flags or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
