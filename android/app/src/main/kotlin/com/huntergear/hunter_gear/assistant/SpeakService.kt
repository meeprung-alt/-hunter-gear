package com.huntergear.hunter_gear.assistant

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.IBinder
import android.os.PowerManager
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import com.huntergear.hunter_gear.MainActivity
import org.json.JSONObject
import java.util.Locale

/**
 * Foreground service ที่พูดข้อความเตือนด้วยเสียงไทย แล้วปิดตัวเอง
 * ทำงานได้แม้แอปไม่ได้เปิดอยู่ — แสดงการแจ้งเตือนพร้อมข้อความเดียวกันด้วย
 */
class SpeakService : Service(), TextToSpeech.OnInitListener {
    companion object {
        private const val TAG = "HunterAssistant"
        private const val CHANNEL = "hunter_assistant"
        private const val NOTIF_ID = 7201

        fun start(ctx: Context, id: String, cfg: JSONObject) {
            val i = Intent(ctx, SpeakService::class.java)
                .putExtra("id", id)
                .putExtra("cfg", cfg.toString())
            if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
        }

        fun ensureChannel(ctx: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (nm.getNotificationChannel(CHANNEL) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(CHANNEL, "ผู้ช่วยนอน-ตื่น", NotificationManager.IMPORTANCE_HIGH).apply {
                        description = "เสียงเตือนเข้านอนและตื่นนอนจาก Hunter Coach"
                        setSound(null, null) // เสียงมาจากการพูด ไม่ต้องมีเสียงแจ้งเตือนซ้อน
                    },
                )
            }
        }
    }

    private var tts: TextToSpeech? = null
    private var cfg: JSONObject = JSONObject()
    private var wake: PowerManager.WakeLock? = null
    private var focus: AudioFocusRequest? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        cfg = runCatching { JSONObject(intent?.getStringExtra("cfg") ?: "{}") }.getOrDefault(JSONObject())
        val title = cfg.optString("title", "Hunter Coach")
        val text = cfg.optString("text", "")
        ensureChannel(this)
        val open = PendingIntent.getActivity(
            this, 7299, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        val n = builder
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(NOTIF_ID, n)
        }
        wake = (getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "hunter:assistant").apply { acquire(2 * 60_000L) }
        tts = TextToSpeech(this, this, "com.google.android.tts")
        return START_NOT_STICKY
    }

    override fun onInit(status: Int) {
        val t = tts
        if (status != TextToSpeech.SUCCESS || t == null) {
            Log.w(TAG, "TTS init failed: $status")
            finish()
            return
        }
        AssistantVoice.configure(t, cfg.optString("voice", ""), cfg.optDouble("rate", 0.9), cfg.optDouble("pitch", 1.05))
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
        t.setAudioAttributes(attrs)
        if (Build.VERSION.SDK_INT >= 26) {
            focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK).setAudioAttributes(attrs).build()
            am.requestAudioFocus(focus!!)
        }
        t.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String?) {}
            override fun onDone(id: String?) { if (id == "last") finish() }
            @Deprecated("Deprecated in Java")
            override fun onError(id: String?) = finish()
        })
        val text = cfg.optString("text", "")
        val repeat = cfg.optInt("repeat", 1).coerceIn(1, 3)
        val params = Bundle().apply { putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME, 1f) }
        for (i in 1..repeat) {
            val id = if (i == repeat) "last" else "r$i"
            t.speak(text, if (i == 1) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD, params, id)
            if (i < repeat) t.playSilentUtterance(1500, TextToSpeech.QUEUE_ADD, "gap$i")
        }
    }

    private fun finish() {
        if (Build.VERSION.SDK_INT >= 26) focus?.let { (getSystemService(Context.AUDIO_SERVICE) as AudioManager).abandonAudioFocusRequest(it) }
        if (Build.VERSION.SDK_INT >= 24) stopForeground(STOP_FOREGROUND_DETACH) else @Suppress("DEPRECATION") stopForeground(false)
        stopSelf()
    }

    override fun onDestroy() {
        tts?.stop()
        tts?.shutdown()
        tts = null
        runCatching { wake?.release() }
        super.onDestroy()
    }
}

/** เลือกเสียงไทย — ถ้าระบุชื่อเสียงไว้และยังมีอยู่ ใช้ชื่อนั้น ไม่งั้นใช้เสียงไทยคุณภาพสูงสุดที่ติดตั้งในเครื่อง */
object AssistantVoice {
    val thai: Locale = Locale("th", "TH")

    fun configure(t: TextToSpeech, voiceName: String, rate: Double, pitch: Double) {
        t.language = thai
        val voices = runCatching { t.voices }.getOrNull().orEmpty()
        val chosen = voices.firstOrNull { it.name == voiceName }
            ?: voices.filter { it.locale.language == "th" && !it.isNetworkConnectionRequired &&
                it.features?.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED) != true }
                .maxByOrNull { it.quality }
            ?: voices.filter { it.locale.language == "th" }.maxByOrNull { it.quality }
        if (chosen != null) t.voice = chosen
        t.setSpeechRate(rate.toFloat())
        t.setPitch(pitch.toFloat())
    }
}
