package app.yousuf.adhan

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.content.ContextCompat
import kotlinx.coroutines.runBlocking

/**
 * يستقبل المنبّه → يشغّل خدمة الأذان → يعيد جدولة الدفعة التالية (SPEC §6).
 */
class AdhanReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val kind = intent.getStringExtra("kind") ?: "adhan"
        val prayer = intent.getStringExtra("prayer") ?: "fajr"

        val service = Intent(context, AdhanService::class.java).apply {
            action = AdhanService.ACTION_PLAY
            putExtra("prayer", prayer)
            putExtra("kind", kind)
        }
        ContextCompat.startForegroundService(context, service)

        // إعادة الجدولة بعد كل أذان — في خيط منفصل حتى لا نحجب onReceive.
        val pending = goAsync()
        Thread {
            try {
                val config = runBlocking { AdhanPrefs.load(context) }
                if (config != null) AdhanScheduler.scheduleNext(context, config)
            } catch (_: Exception) {
                // SafetyNetWorker الدوري سيصلح أي منبّه ضائع.
            } finally {
                pending.finish()
            }
        }.start()
    }
}
