package com.huntergear.hunter_gear.assistant

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import com.huntergear.hunter_gear.MainActivity
import org.json.JSONObject
import java.util.Calendar

/**
 * ตั้งเวลาให้ผู้ช่วยพูดเตือน (เตรียมนอน / นอน / ตื่น) ทุกวัน — ใช้ setAlarmClock ให้ทำงานตรงเวลาแม้เครื่องอยู่ใน Doze
 * เก็บรายการไว้ใน SharedPreferences ของฝั่ง native เพื่อตั้งใหม่หลังรีสตาร์ทเครื่อง
 */
object AssistantAlarms {
    private const val TAG = "HunterAssistant"
    private const val PREFS = "hunter_assistant"
    const val ACTION = "com.huntergear.hunter_gear.ASSISTANT_ALARM"
    const val EXTRA_ID = "id"

    /** id ทั้งหมดที่ใช้ — แต่ละตัวมี request code ของตัวเอง */
    private val codes = mapOf("wind" to 7101, "bed" to 7102, "wake" to 7103)
    private const val TEST_CODE = 7104

    fun save(ctx: Context, id: String, json: JSONObject) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(id, json.toString()).apply()
    }

    fun load(ctx: Context, id: String): JSONObject? =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(id, null)?.let { runCatching { JSONObject(it) }.getOrNull() }

    fun remove(ctx: Context, id: String) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(id).apply()
        cancel(ctx, id)
    }

    private fun pending(ctx: Context, id: String): PendingIntent {
        val intent = Intent(ctx, AssistantReceiver::class.java).setAction(ACTION).putExtra(EXTRA_ID, id)
        return PendingIntent.getBroadcast(
            ctx, codes[id] ?: if (id == "test") TEST_CODE else id.hashCode(), intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun nextTrigger(hour: Int, minute: Int, now: Calendar = Calendar.getInstance()): Long {
        val c = (now.clone() as Calendar).apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        if (!c.after(now)) c.add(Calendar.DAY_OF_YEAR, 1)
        return c.timeInMillis
    }

    /** ตั้งปลุกครั้งถัดไปของ id นี้ ตามเวลาในรายการที่บันทึกไว้ */
    fun arm(ctx: Context, id: String): Long? {
        val cfg = load(ctx, id) ?: return null
        if (!cfg.optBoolean("enabled", true)) {
            cancel(ctx, id)
            return null
        }
        val at = nextTrigger(cfg.getInt("hour"), cfg.getInt("minute"))
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val show = PendingIntent.getActivity(
            ctx, 7199, Intent(ctx, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        try {
            am.setAlarmClock(AlarmManager.AlarmClockInfo(at, show), pending(ctx, id))
        } catch (e: SecurityException) {
            // Android 12+ ที่ยังไม่ได้อนุญาต exact alarm → ใช้แบบไม่ตรงเวลาแทน (คลาดได้ไม่กี่นาที)
            Log.w(TAG, "exact alarm not permitted, fallback", e)
            if (Build.VERSION.SDK_INT >= 23) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending(ctx, id))
            } else {
                am.set(AlarmManager.RTC_WAKEUP, at, pending(ctx, id))
            }
        }
        Log.i(TAG, "armed $id at $at")
        stamp(ctx, "armed_$id", at)
        return at
    }

    /** บันทึกเวลา (ตั้งปลุก/ปลุกทำงาน) ไว้ใน prefs — log ของระบบถูกลบเร็ว ใช้ตัวนี้ตรวจย้อนหลัง */
    fun stamp(ctx: Context, key: String, value: Long = System.currentTimeMillis()) {
        ctx.getSharedPreferences(STATE, Context.MODE_PRIVATE).edit().putLong(key, value).apply()
    }

    private const val STATE = "hunter_assistant_state"

    /** สถานะสำหรับหน้าตรวจสอบ: ปลุกที่ตั้งไว้ล่าสุด, ทำงานล่าสุด, และปลุกถัดไปที่ระบบถืออยู่จริง */
    fun status(ctx: Context): Map<String, Any?> {
        val st = ctx.getSharedPreferences(STATE, Context.MODE_PRIVATE)
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val next = am.nextAlarmClock
        return mapOf(
            "stamps" to st.all.mapValues { it.value as? Long },
            "systemNextAt" to next?.triggerTime,
            "systemNextIsOurs" to (next?.showIntent?.creatorPackage == ctx.packageName),
            "scheduled" to codes.keys.filter { load(ctx, it)?.optBoolean("enabled", true) == true },
        )
    }

    /** ทดสอบปลุกจริงผ่าน AlarmManager ในอีก [seconds] วินาที (ปิดจอได้) */
    fun armTest(ctx: Context, seconds: Int, cfg: JSONObject) {
        save(ctx, "test", cfg.put("hour", 0).put("minute", 0).put("enabled", false))
        val at = System.currentTimeMillis() + seconds * 1000L
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val show = PendingIntent.getActivity(
            ctx, 7199, Intent(ctx, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        am.setAlarmClock(AlarmManager.AlarmClockInfo(at, show), pending(ctx, "test"))
        Log.i(TAG, "armed test at $at")
        stamp(ctx, "armed_test", at)
    }

    fun cancel(ctx: Context, id: String) {
        (ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(pending(ctx, id))
    }

    fun armAll(ctx: Context) {
        for (id in codes.keys) arm(ctx, id)
    }
}

/** ถึงเวลา → ให้ SpeakService พูด แล้วตั้งปลุกของวันถัดไป · หลังเปิดเครื่องใหม่ → ตั้งปลุกทั้งหมดใหม่ */
class AssistantReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        Log.i("HunterAssistant", "receive ${intent.action} id=${intent.getStringExtra(AssistantAlarms.EXTRA_ID)}")
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> AssistantAlarms.armAll(ctx)
            AssistantAlarms.ACTION -> {
                val id = intent.getStringExtra(AssistantAlarms.EXTRA_ID) ?: return
                AssistantAlarms.stamp(ctx, "fired_$id")
                val cfg = AssistantAlarms.load(ctx, id) ?: return
                SpeakService.start(ctx, id, cfg)
                if (id != "test") AssistantAlarms.arm(ctx, id) // พรุ่งนี้เวลาเดิม
            }
        }
    }
}
