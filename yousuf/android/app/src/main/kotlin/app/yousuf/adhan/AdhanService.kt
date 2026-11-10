package app.yousuf.adhan

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import app.yousuf.MainActivity
import kotlinx.coroutines.runBlocking

/**
 * خدمة الأذان: تشغيل في المقدمة (mediaPlayback) بصوت USAGE_ALARM،
 * إشعار فيه زر إيقاف، واحترام الوضع الصامت (SPEC §6، §9).
 */
class AdhanService : Service() {

    companion object {
        const val ACTION_PLAY = "app.yousuf.adhan.PLAY"
        const val ACTION_STOP = "app.yousuf.adhan.STOP"
        const val CHANNEL_ADHAN = "adhan"
        const val CHANNEL_PRE = "pre_prayer"
        private const val NOTIFICATION_ID = 7001
        private const val MAX_PLAYBACK_MS = 5 * 60 * 1000L
        private const val SILENT_FALLBACK_MS = 8_000L

        /** ينشئ قنوات الإشعار (SPEC §9) — تُستدعى من Application. */
        fun createChannels(context: Context) {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            val adhan = NotificationChannel(
                CHANNEL_ADHAN,
                "الأذان",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "تنبيه الصلاة — الصوت يُشغَّل من خدمة الأذان"
                setSound(null, null)
                enableVibration(true)
            }
            val prePrayer = NotificationChannel(
                CHANNEL_PRE,
                "قبل الصلاة",
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                description = "تنبيه قبل الصلاة بعدة دقائق"
            }
            manager.createNotificationChannels(listOf(adhan, prePrayer))
        }
    }

    private var player: MediaPlayer? = null
    private val stopHandler = Handler(Looper.getMainLooper())

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopPlayback()
            return START_NOT_STICKY
        }

        val prayer = intent?.getStringExtra("prayer") ?: "fajr"
        val kind = intent?.getStringExtra("kind") ?: "adhan"
        val config = runBlocking { AdhanPrefs.load(this@AdhanService) }
        val mode = config?.prayerSounds?.get(prayer)?.get("mode") ?: "full"
        val soundId = config?.prayerSounds?.get(prayer)?.get("sound") ?: "makkah"

        if (kind != "test" && mode == "off") {
            stopSelf()
            return START_NOT_STICKY
        }

        startForeground(
            NOTIFICATION_ID,
            buildNotification(prayer, kind, playing = false, config = config),
        )

        val shouldPlay = kind == "test" || mode == "full" || mode == "takbir"
        val silentMode = isSilentMode()
        val respectSilent = kind != "test" && config?.respectSilentMode == true

        if (shouldPlay && !(respectSilent && silentMode) && tryPlay(soundId)) {
            val manager = getSystemService(NotificationManager::class.java)
            manager?.notify(
                NOTIFICATION_ID,
                buildNotification(prayer, kind, playing = true, config = config),
            )
        } else {
            // بدون صوت (ملف غير متاح/صامت/إشعار فقط): إشعار ثم إغلاق هادئ.
            notifyOnly(prayer, kind, config)
            stopAfter(SILENT_FALLBACK_MS)
        }
        return START_NOT_STICKY
    }

    private fun tryPlay(soundId: String): Boolean {
        // TODO(SPEC §4، §13): ملفات الأذان الثلاثة تُضاف بعد الحصول على الأذونات
        // المكتوبة. حتى ذلك الحين: إشعار عالٍ بدلاً من الصوت.
        val assetPath = "adhan/$soundId.mp3"
        return try {
            assets.openFd(assetPath).use { afd ->
                val mp = MediaPlayer()
                mp.setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build(),
                )
                mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                mp.setOnCompletionListener { stopPlayback() }
                mp.prepare()
                mp.start()
                player = mp
                stopAfter(MAX_PLAYBACK_MS)
                true
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun isSilentMode(): Boolean {
        val audio = getSystemService(AudioManager::class.java) ?: return false
        return audio.ringerMode != AudioManager.RINGER_MODE_NORMAL
    }

    private fun buildNotification(
        prayer: String,
        kind: String,
        playing: Boolean,
        config: AdhanConfig?,
    ): Notification {
        val label = prayerLabel(prayer)
        val channel = if (kind == "pre_prayer") CHANNEL_PRE else CHANNEL_ADHAN
        val title = when (kind) {
            "pre_prayer" -> "بعد ${config?.prePrayerAlertMinutes ?: 15} دقيقة: صلاة $label"
            "test" -> "أذان تجريبي — صلاة $label"
            else -> "حان الآن موعد صلاة $label"
        }
        val openApp = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val stopIntent = PendingIntent.getService(
            this,
            1,
            Intent(this, AdhanService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = NotificationCompat.Builder(this, channel)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText("يوسف — رفيقك في الطاعة")
            .setContentIntent(openApp)
            .setAutoCancel(false)
            .setOngoing(playing)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
        if (playing) {
            builder.addAction(android.R.drawable.ic_media_pause, "إيقاف", stopIntent)
        }
        return builder.build()
    }

    private fun notifyOnly(prayer: String, kind: String, config: AdhanConfig?) {
        val manager = getSystemService(NotificationManager::class.java) ?: return
        manager.notify(
            NOTIFICATION_ID + 1,
            buildNotification(prayer, kind, playing = false, config = config),
        )
    }

    private fun prayerLabel(prayer: String): String = when (prayer) {
        "fajr" -> "الفجر"
        "dhuhr" -> "الظهر"
        "asr" -> "العصر"
        "maghrib" -> "المغرب"
        "isha" -> "العشاء"
        else -> prayer
    }

    private fun stopAfter(delayMs: Long) {
        stopHandler.removeCallbacksAndMessages(null)
        stopHandler.postDelayed({ stopPlayback() }, delayMs)
    }

    private fun stopPlayback() {
        try {
            player?.stop()
        } catch (_: Exception) {
            // لم يبدأ التشغيل بعد — لا شيء.
        }
        player?.release()
        player = null
        stopHandler.removeCallbacksAndMessages(null)
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        try {
            player?.release()
        } catch (_: Exception) {
            // تجاهل
        }
        player = null
        super.onDestroy()
    }
}
