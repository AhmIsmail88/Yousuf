package app.yousuf.adhan

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import kotlinx.coroutines.runBlocking

/**
 * يعيد جدولة المنبّهات بعد: إعادة التشغيل، تغيير الوقت، تغيير المنطقة
 * الزمنية، وتحديث الحزمة (SPEC §6: BootReceiver).
 */
class BootReceiver : BroadcastReceiver() {

    private val handledActions = setOf(
        Intent.ACTION_BOOT_COMPLETED,
        Intent.ACTION_TIME_CHANGED,
        Intent.ACTION_TIMEZONE_CHANGED,
        Intent.ACTION_MY_PACKAGE_REPLACED,
    )

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action !in handledActions) return

        val pending = goAsync()
        Thread {
            try {
                val config = runBlocking { AdhanPrefs.load(context) }
                if (config != null) AdhanScheduler.scheduleNext(context, config)
            } catch (_: Exception) {
                // SafetyNetWorker سيصلحها في أول دورة.
            } finally {
                pending.finish()
            }
        }.start()
    }
}
