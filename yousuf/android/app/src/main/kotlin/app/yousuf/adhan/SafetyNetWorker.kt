package app.yousuf.adhan

import android.content.Context
import androidx.work.BackoffPolicy
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import kotlinx.coroutines.runBlocking
import java.util.concurrent.TimeUnit

/**
 * شبكة أمان دورية (كل 12 ساعة): تتأكد أن المنبّهات موجودة وتصلح أي ضائع
 * (SPEC §6: SafetyNetWorker).
 */
class SafetyNetWorker(
    context: Context,
    params: WorkerParameters,
) : Worker(context, params) {

    override fun doWork(): Result {
        val config = runBlocking { AdhanPrefs.load(applicationContext) }
            ?: return Result.success()
        if (!AdhanScheduler.hasScheduledAlarms(applicationContext)) {
            AdhanScheduler.scheduleNext(applicationContext, config)
        }
        return Result.success()
    }

    companion object {
        private const val UNIQUE_NAME = "adhan_safety_net"

        fun enqueue(context: Context) {
            val request = PeriodicWorkRequestBuilder<SafetyNetWorker>(12, TimeUnit.HOURS)
                .setBackoffCriteria(BackoffPolicy.LINEAR, 30, TimeUnit.MINUTES)
                .build()
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                UNIQUE_NAME,
                ExistingPeriodicWorkPolicy.KEEP,
                request,
            )
        }
    }
}
