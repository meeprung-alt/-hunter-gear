package com.huntergear.hunter_gear.record

import android.content.Context
import android.location.LocationManager
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * MethodChannel "hunter/record"  — start(title, gps) · stop · gpsEnabled · running
 * EventChannel  "hunter/record/events" — {event: gps|gpsStatus|gpsError, ...}
 */
class RecordBridge(context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val ctx = context.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val method = MethodChannel(messenger, "hunter/record")
    private val events = EventChannel(messenger, "hunter/record/events")
    private var sink: EventChannel.EventSink? = null

    init {
        method.setMethodCallHandler(this)
        events.setStreamHandler(this)
        RecordService.sink = { m -> main.post { sink?.success(m) } }
    }

    fun dispose() {
        method.setMethodCallHandler(null)
        events.setStreamHandler(null)
        RecordService.sink = null
    }

    override fun onListen(arguments: Any?, s: EventChannel.EventSink?) {
        sink = s
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                RecordService.start(ctx, call.argument<String>("title") ?: "กำลังบันทึกกิจกรรม", call.argument<Boolean>("gps") ?: false)
                result.success(true)
            }
            "stop" -> {
                RecordService.stop(ctx)
                result.success(true)
            }
            "running" -> result.success(RecordService.running)
            "gpsEnabled" -> {
                val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as LocationManager
                result.success(runCatching { lm.isProviderEnabled(LocationManager.GPS_PROVIDER) }.getOrDefault(false))
            }
            else -> result.notImplemented()
        }
    }
}
