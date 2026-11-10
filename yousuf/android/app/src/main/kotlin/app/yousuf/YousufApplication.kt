package app.yousuf

import android.app.Application
import app.yousuf.adhan.AdhanService
import app.yousuf.adhan.SafetyNetWorker

/**
 * نقطة تهيئة التطبيق: قنوات الإشعار + شبكة أمان المنبّهات (SPEC §6، §9).
 */
class YousufApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        AdhanService.createChannels(this)
        SafetyNetWorker.enqueue(this)
    }
}
