package com.huntergear.hunter_gear.record

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import com.huntergear.hunter_gear.MainActivity

/**
 * Foreground service ระหว่างบันทึกกิจกรรม (PRD ACT-05):
 * - ให้ process อยู่ต่อตอนปิดจอ (HR จากสายรัด + ตรรกะใน Dart ทำงานต่อได้)
 * - อ่าน GPS ของเครื่องเมื่อกีฬานั้นใช้ GPS แล้วส่งให้ RecordBridge (ไม่กรองที่นี่ — กรองใน Dart เก็บสถิติจุดที่ทิ้งได้)
 * ไม่รับประกันการทำงานถ้าผู้ใช้/ระบบบังคับปิดแอป (PRD §4.1 ให้แจ้งข้อจำกัดนี้)
 */
class RecordService : Service(), LocationListener {
    companion object {
        private const val TAG = "HunterRecord"
        private const val CHANNEL = "hunter_record"
        private const val NOTIF_ID = 7301

        /** ผู้รับจุด GPS (RecordBridge ลงทะเบียนไว้) */
        @Volatile var sink: ((Map<String, Any?>) -> Unit)? = null

        @Volatile var running = false
            private set

        fun start(ctx: Context, title: String, useGps: Boolean) {
            val i = Intent(ctx, RecordService::class.java).putExtra("title", title).putExtra("gps", useGps)
            if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
        }

        fun stop(ctx: Context) {
            ctx.stopService(Intent(ctx, RecordService::class.java))
        }
    }

    private var wake: PowerManager.WakeLock? = null
    private var lm: LocationManager? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val title = intent?.getStringExtra("title") ?: "กำลังบันทึกกิจกรรม"
        val gps = intent?.getBooleanExtra("gps", false) ?: false
        startForegroundCompat(buildNotification(title), gps)
        running = true
        if (wake == null) {
            wake = (getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "hunter:record")
                .apply { setReferenceCounted(false); acquire(6 * 60 * 60 * 1000L) } // สูงสุด 6 ชม.
        }
        if (gps) startGps() else stopGps()
        return START_NOT_STICKY
    }

    private fun startForegroundCompat(n: Notification, gps: Boolean) {
        if (Build.VERSION.SDK_INT >= 29) {
            val type = if (gps) ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION else ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
            startForeground(NOTIF_ID, n, type)
        } else {
            startForeground(NOTIF_ID, n)
        }
    }

    private fun buildNotification(title: String): Notification {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "บันทึกกิจกรรม", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "แสดงระหว่างบันทึกการออกกำลังกาย"
                },
            )
        }
        val open = PendingIntent.getActivity(
            this, 7302, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else @Suppress("DEPRECATION") Notification.Builder(this)
        return b.setContentTitle(title)
            .setContentText("Hunter Gear กำลังบันทึก — แตะเพื่อเปิด")
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setOngoing(true)
            .setContentIntent(open)
            .build()
    }

    @SuppressLint("MissingPermission")
    private fun startGps() {
        if (lm != null) return
        val m = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        try {
            m.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 0f, this, Looper.getMainLooper())
            lm = m
            Log.i(TAG, "GPS started")
        } catch (e: SecurityException) {
            Log.w(TAG, "no location permission", e)
            sink?.invoke(mapOf("event" to "gpsError", "error" to "NO_PERMISSION"))
        } catch (e: IllegalArgumentException) {
            Log.w(TAG, "no GPS provider", e)
            sink?.invoke(mapOf("event" to "gpsError", "error" to "NO_GPS"))
        }
    }

    private fun stopGps() {
        lm?.removeUpdates(this)
        lm = null
    }

    override fun onLocationChanged(loc: Location) {
        // ใช้เวลาจาก GPS (UTC) + อายุของ fix เพื่อทิ้งจุดเก่าที่ระบบส่งซ้ำ
        val ageMs = if (Build.VERSION.SDK_INT >= 17) (SystemClock.elapsedRealtimeNanos() - loc.elapsedRealtimeNanos) / 1_000_000 else 0
        sink?.invoke(
            mapOf(
                "event" to "gps",
                "lat" to loc.latitude,
                "lon" to loc.longitude,
                "acc" to (if (loc.hasAccuracy()) loc.accuracy.toDouble() else null),
                "alt" to (if (loc.hasAltitude()) loc.altitude else null),
                "speed" to (if (loc.hasSpeed()) loc.speed.toDouble() else null),
                "t" to loc.time,
                "ageMs" to ageMs,
            ),
        )
    }

    @Deprecated("Deprecated in Java")
    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
    override fun onProviderEnabled(provider: String) {
        sink?.invoke(mapOf("event" to "gpsStatus", "enabled" to true))
    }
    override fun onProviderDisabled(provider: String) {
        sink?.invoke(mapOf("event" to "gpsStatus", "enabled" to false))
    }

    override fun onDestroy() {
        stopGps()
        wake?.let { if (it.isHeld) it.release() }
        wake = null
        running = false
        super.onDestroy()
    }
}
