package com.huntergear.hunter_gear.assistant

import android.app.AlarmManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.speech.tts.TextToSpeech
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * MethodChannel "hunter/assistant" — เสียงพูดภาษาไทยและการตั้งเวลาเตือนนอน/ตื่น
 *   voices · speak · stop · installVoiceData · schedule · cancel · test · exactAlarmAllowed · openExactAlarmSettings
 */
class AssistantBridge(context: Context, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val ctx = context.applicationContext
    private val channel = MethodChannel(messenger, "hunter/assistant")
    private var tts: TextToSpeech? = null
    private var ready = false
    private val pending = ArrayList<() -> Unit>()

    init {
        channel.setMethodCallHandler(this)
        SpeakService.ensureChannel(ctx)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        tts?.shutdown()
        tts = null
    }

    /** สร้าง TTS ครั้งเดียว แล้วรันงานที่รออยู่เมื่อพร้อม */
    private fun withTts(block: (TextToSpeech?) -> Unit) {
        val t = tts
        if (t != null && ready) return block(t)
        pending.add { block(tts) }
        if (t == null) {
            tts = TextToSpeech(ctx, { status ->
                ready = status == TextToSpeech.SUCCESS
                if (!ready) tts = null
                val jobs = ArrayList(pending)
                pending.clear()
                jobs.forEach { it() }
            }, "com.google.android.tts")
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "voices" -> withTts { t ->
                if (t == null) return@withTts result.success(emptyList<Map<String, Any?>>())
                val list = runCatching { t.voices }.getOrNull().orEmpty()
                    .filter { it.locale.language == "th" }
                    .sortedByDescending { it.quality }
                    .map {
                        mapOf(
                            "name" to it.name,
                            "locale" to it.locale.toLanguageTag(),
                            "quality" to it.quality,
                            "network" to it.isNetworkConnectionRequired,
                            "installed" to (it.features?.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED) != true),
                        )
                    }
                val lang = t.isLanguageAvailable(AssistantVoice.thai)
                result.success(mapOf("voices" to list, "thaiAvailable" to (lang >= TextToSpeech.LANG_AVAILABLE)))
            }
            "speak" -> withTts { t ->
                if (t == null) return@withTts result.error("TTS", "เครื่องนี้ไม่มีระบบอ่านออกเสียง", null)
                AssistantVoice.configure(
                    t,
                    call.argument<String>("voice") ?: "",
                    call.argument<Double>("rate") ?: 0.9,
                    call.argument<Double>("pitch") ?: 1.05,
                )
                t.speak(call.argument<String>("text") ?: "", TextToSpeech.QUEUE_FLUSH, null, "preview")
                result.success(true)
            }
            "stop" -> {
                tts?.stop()
                result.success(null)
            }
            "installVoiceData" -> {
                ctx.startActivity(Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                result.success(null)
            }
            "schedule" -> {
                // {id, hour, minute, title, text, voice, rate, pitch, repeat, enabled}
                val id = call.argument<String>("id")!!
                val json = JSONObject()
                for (k in listOf("hour", "minute", "title", "text", "voice", "rate", "pitch", "repeat", "enabled")) {
                    call.argument<Any>(k)?.let { json.put(k, it) }
                }
                AssistantAlarms.save(ctx, id, json)
                result.success(AssistantAlarms.arm(ctx, id))
            }
            "cancel" -> {
                AssistantAlarms.remove(ctx, call.argument<String>("id")!!)
                result.success(null)
            }
            "test" -> {
                // พูดผ่าน service จริง (เหมือนตอนถึงเวลา) เพื่อทดสอบเสียงเตือน
                val id = call.argument<String>("id")!!
                val cfg = AssistantAlarms.load(ctx, id) ?: JSONObject().put("text", call.argument<String>("text") ?: "")
                SpeakService.start(ctx, id, cfg)
                result.success(true)
            }
            "status" -> result.success(AssistantAlarms.status(ctx))
            "testAlarm" -> {
                // ปลุกจริงผ่าน AlarmManager (ทดสอบว่าระบบเครื่องไม่ลบ/ไม่เลื่อนปลุก)
                val id = call.argument<String>("id") ?: "wake"
                val cfg = AssistantAlarms.load(ctx, id) ?: JSONObject().put("text", call.argument<String>("text") ?: "")
                AssistantAlarms.armTest(ctx, call.argument<Int>("seconds") ?: 60, JSONObject(cfg.toString()))
                result.success(true)
            }
            "exactAlarmAllowed" -> result.success(
                Build.VERSION.SDK_INT < 31 || (ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager).canScheduleExactAlarms(),
            )
            "openExactAlarmSettings" -> {
                if (Build.VERSION.SDK_INT >= 31) {
                    ctx.startActivity(
                        Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:${ctx.packageName}"))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }
}
