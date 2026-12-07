package com.huntergear.hunter_gear.veepoo

import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.Intent
import android.location.LocationManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.inuker.bluetooth.library.Code
import com.inuker.bluetooth.library.Constants
import com.inuker.bluetooth.library.search.SearchResult
import com.inuker.bluetooth.library.search.response.SearchResponse
import com.inuker.bluetooth.library.utils.BluetoothUtils
import com.veepoo.protocol.VPOperateManager
import com.veepoo.protocol.listener.base.IABleConnectStatusListener
import com.veepoo.protocol.listener.base.IBleWriteResponse
import com.veepoo.protocol.listener.base.IConnectResponse
import com.veepoo.protocol.listener.base.INotifyResponse
import com.veepoo.protocol.listener.data.IAlarm2DataListListener
import com.veepoo.protocol.listener.data.IBPDetectDataListener
import com.veepoo.protocol.listener.data.IBatteryDataListener
import com.veepoo.protocol.listener.data.ICustomSettingDataListener
import com.veepoo.protocol.listener.data.IDeviceFuctionDataListener
import com.veepoo.protocol.listener.data.IFindDevicelistener
import com.veepoo.protocol.listener.data.IHeartDataListener
import com.veepoo.protocol.listener.data.IHrvDetectListener
import com.veepoo.protocol.listener.data.IOriginData3Listener
import com.veepoo.protocol.listener.data.IOriginDataListener
import com.veepoo.protocol.listener.data.IOriginProgressListener
import com.veepoo.protocol.listener.data.IPersonInfoDataListener
import com.veepoo.protocol.listener.data.IPressureDetectListener
import com.veepoo.protocol.listener.data.IPwdDataListener
import com.veepoo.protocol.listener.data.ISleepDataListener
import com.veepoo.protocol.listener.data.ISocialMsgDataListener
import com.veepoo.protocol.listener.data.ISpo2hDataListener
import com.veepoo.protocol.listener.data.ISportDataListener
import com.veepoo.protocol.listener.data.ITemptureDetectDataListener
import com.veepoo.protocol.listener.data.ITextAlarmDataListener
import com.veepoo.protocol.model.datas.DeviceFunctionPackage1
import com.veepoo.protocol.model.datas.DeviceFunctionPackage2
import com.veepoo.protocol.model.datas.DeviceFunctionPackage3
import com.veepoo.protocol.model.datas.DeviceFunctionPackage4
import com.veepoo.protocol.model.datas.DeviceFunctionPackage5
import com.veepoo.protocol.model.datas.FunctionDeviceSupportData
import com.veepoo.protocol.model.datas.FunctionSocailMsgData
import com.veepoo.protocol.model.datas.HRVOriginData
import com.veepoo.protocol.model.datas.OriginData
import com.veepoo.protocol.model.datas.OriginData3
import com.veepoo.protocol.model.datas.OriginHalfHourData
import com.veepoo.protocol.model.datas.PersonInfoData
import com.veepoo.protocol.model.datas.PwdData
import com.veepoo.protocol.model.datas.SleepData
import com.veepoo.protocol.model.datas.SleepPrecisionData
import com.veepoo.protocol.model.datas.Spo2hOriginData
import com.veepoo.protocol.model.datas.TextAlarmData
import com.veepoo.protocol.model.datas.TimeData
import com.veepoo.protocol.model.enums.EBPDetectModel
import com.veepoo.protocol.model.enums.EBPDetectStatus
import com.veepoo.protocol.model.enums.EDeviceStatus
import com.veepoo.protocol.model.enums.EFunctionStatus
import com.veepoo.protocol.model.enums.EHeartStatus
import com.veepoo.protocol.model.enums.EMultiAlarmOprate
import com.veepoo.protocol.model.enums.EPwdStatus
import com.veepoo.protocol.model.enums.ESex
import com.veepoo.protocol.model.enums.HrvDetectState
import com.veepoo.protocol.model.enums.PressureDetectState
import com.veepoo.protocol.model.settings.Alarm2Setting
import com.veepoo.protocol.model.settings.CustomSetting
import com.veepoo.protocol.model.settings.CustomSettingData
import com.veepoo.protocol.model.settings.TextAlarm2Setting
import com.veepoo.protocol.shareprence.VpSpGetUtil
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar
import java.util.concurrent.atomic.AtomicBoolean

/**
 * สะพานเชื่อม Flutter <-> Veepoo SDK (VPOperateManager)
 *
 * MethodChannel  "hunter/veepoo"         — คำสั่ง (scan/connect/read/measure)
 * EventChannel   "hunter/veepoo/events"  — event แบบ stream: scan, connection, measure, progress
 *
 * callback ของ SDK อาจมาจาก thread อื่น จึงต้อง post กลับ main thread ก่อนแตะ channel ทุกครั้ง
 */
class VeepooBridge(context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        private const val TAG = "VeepooBridge"
    }

    private val appContext = context.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val methodChannel = MethodChannel(messenger, "hunter/veepoo")
    private val eventChannel = EventChannel(messenger, "hunter/veepoo/events")
    private var sink: EventChannel.EventSink? = null

    private val vp: VPOperateManager by lazy {
        VPOperateManager.getInstance().also { it.init(appContext) }
    }

    private val noop = IBleWriteResponse { code ->
        if (code != Code.REQUEST_SUCCESS) log("⚠ เขียนคำสั่งไม่สำเร็จ code=$code")
    }

    /** ความสามารถทั้งหมดที่สายรัดรายงานมา (key = "หมวด.ชื่อ", value = SUPPORT/UNSUPPORT/ตัวเลข) */
    private val capabilities = LinkedHashMap<String, Any?>()

    /**
     * อ่านค่าทุก getter ของ model ความสามารถจาก SDK แบบ reflection
     * (FunctionDeviceSupportData มี ~130 ค่า, DeviceFunctionPackage1–5 อีก ~110 ค่า) แล้ว log เฉพาะที่รองรับ
     */
    private fun dumpCaps(prefix: String, obj: Any?) {
        if (obj == null) return
        val supported = ArrayList<String>()
        val numbers = ArrayList<String>()
        obj.javaClass.methods
            .filter { m ->
                m.parameterTypes.isEmpty() && m.declaringClass.name.startsWith("com.veepoo") &&
                    (m.name.startsWith("get") || m.name.startsWith("is"))
            }
            .sortedBy { it.name }
            .forEach { m ->
                val raw = runCatching { m.invoke(obj) }.getOrNull() ?: return@forEach
                val value: Any = when (raw) {
                    is Enum<*> -> raw.name
                    is Number, is Boolean, is String -> raw
                    else -> return@forEach
                }
                val key = m.name.removePrefix("get").removePrefix("is").replaceFirstChar { it.lowercase() }
                capabilities["$prefix.$key"] = value
                when (value) {
                    "SUPPORT" -> supported.add(key)
                    "SUPPORT_OPEN" -> supported.add("$key(เปิด)")
                    "SUPPORT_CLOSE" -> supported.add("$key(ปิด)")
                    is Number -> if (value.toDouble() != 0.0) numbers.add("$key=$value")
                    true -> supported.add(key)
                }
            }
        log("[$prefix] รองรับ ${supported.size}: ${supported.joinToString(", ")}")
        if (numbers.isNotEmpty()) log("[$prefix] ค่า: ${numbers.joinToString(", ")}")
    }

    /** การตั้งค่าปัจจุบันของสายรัด (ใช้เป็นฐานตอนเปลี่ยนค่าทีละตัว) */
    @Volatile private var customSetting: CustomSettingData? = null

    /**
     * เปิด/ปิดฟังก์ชันในสายรัดทีละตัว เช่น name = "PPG" → CustomSetting.setIsOpenPPG(...)
     * PPG = สวิตช์การนอนแบบละเอียด (ตามเอกสาร SDK), AutoHRV, AutoTemperatureDetect, StressDetect, Spo2hLowRemind ฯลฯ
     */
    private fun setBandToggle(name: String, on: Boolean, r: Once) {
        val base = customSetting
        if (base == null) {
            r.fail("NO_SETTING", "ยังไม่ได้อ่านการตั้งค่าจากสายรัด — เชื่อมต่อใหม่ก่อน")
            return
        }
        val cs = CustomSetting(base)
        val setter = runCatching { cs.javaClass.getMethod("setIsOpen$name", EFunctionStatus::class.java) }.getOrNull()
        if (setter == null) {
            r.fail("UNKNOWN_SETTING", "ไม่รู้จักการตั้งค่า $name")
            return
        }
        setter.invoke(cs, if (on) EFunctionStatus.SUPPORT_OPEN else EFunctionStatus.SUPPORT_CLOSE)
        log("ตั้งค่าสายรัด: $name → ${if (on) "เปิด" else "ปิด"}")
        vp.changeCustomSetting(noop, object : ICustomSettingDataListener {
            override fun OnSettingDataChange(data: CustomSettingData?) {
                if (data != null) customSetting = data
                dumpCaps("setting", data)
                r.ok(true)
            }
        }, cs)
    }

    /**
     * ปลุกสำรองในตัวสายรัด (สั่นที่ข้อมือ ทำงานได้แม้แท็บเล็ตปิดแอป/ปิดเครื่อง)
     * เก็บ alarmId ที่แอปสร้างไว้ใน prefs เพื่อแก้ไข/ลบตัวเดิม ไม่สร้างซ้ำ
     */
    private fun setWakeAlarm(hour: Int, minute: Int, enabled: Boolean, r: Once) {
        if (!vp.isCurrentDeviceConnected || !pwdOk) {
            r.fail("NOT_CONNECTED", "ยังไม่ได้เชื่อมสายรัด")
            return
        }
        val prefs = appContext.getSharedPreferences("hunter_band", Context.MODE_PRIVATE)
        val savedId = prefs.getInt("wakeAlarmId", -1)
        val timeout = Runnable {
            log("⚠ ปลุกในสายรัด: สายรัดไม่ตอบภายใน 15 วิ")
            r.fail("TIMEOUT", "สายรัดไม่ตอบเรื่องนาฬิกาปลุก")
        }
        val wr = IBleWriteResponse { code -> log("ปลุกในสายรัด: เขียนคำสั่ง code=$code") }
        log("ปลุกในสายรัด: อ่านรายการ… (ตั้ง ${"%02d:%02d".format(hour, minute)} ${if (enabled) "เปิด" else "ปิด"})")
        main.postDelayed(timeout, 15_000)
        fun done(value: Boolean) {
            main.removeCallbacks(timeout)
            r.ok(value)
        }
        fun remember(list: List<Alarm2Setting>?) {
            val mine = list?.firstOrNull { it.alarmHour == hour && it.alarmMinute == minute && it.isOpen }
            if (mine != null) prefs.edit().putInt("wakeAlarmId", mine.alarmId).apply()
        }
        fun onWrite(op: EMultiAlarmOprate?, list: List<Alarm2Setting>?) {
            log("ปลุกในสายรัด: $op · ${list?.joinToString { "${it.alarmId}=${it.alarmHour}:${it.alarmMinute}${if (it.isOpen) "" else "(ปิด)"}" }}")
            when (op) {
                EMultiAlarmOprate.SETTING_SUCCESS -> { remember(list); done(true) }
                EMultiAlarmOprate.CLEAR_SUCCESS -> { prefs.edit().remove("wakeAlarmId").apply(); done(true) }
                EMultiAlarmOprate.SETTING_FAIL, EMultiAlarmOprate.CLEAR_FAIL -> {
                    main.removeCallbacks(timeout); r.fail("BAND_ALARM", "ตั้งปลุกในสายรัดไม่สำเร็จ ($op)")
                }
                EMultiAlarmOprate.ALARM_FULL -> {
                    main.removeCallbacks(timeout); r.fail("BAND_ALARM_FULL", "นาฬิกาปลุกในสายรัดเต็มแล้ว ลบอันเก่าก่อน")
                }
                else -> Unit
            }
        }
        val readOk = setOf(
            EMultiAlarmOprate.READ_SUCCESS, EMultiAlarmOprate.READ_SUCCESS_NULL,
            EMultiAlarmOprate.READ_SUCCESS_SAVE, EMultiAlarmOprate.READ_SUCCESS_SAME_CRC,
        )
        /** ได้รายการปลุกในสายรัดแล้ว → เพิ่ม/แก้/ลบ ตัวที่แอปดูแล */
        fun <T : Alarm2Setting> apply(
            list: List<T>,
            add: (T) -> Unit,
            modify: (T) -> Unit,
            delete: (T) -> Unit,
            create: () -> T,
        ) {
            val existing = list.firstOrNull { it.alarmId == savedId }
                ?: list.firstOrNull { it.alarmHour == hour && it.alarmMinute == minute }
            when {
                !enabled && existing == null -> done(true)
                !enabled -> delete(existing!!)
                existing != null && existing.alarmHour == hour && existing.alarmMinute == minute && existing.isOpen &&
                    existing.repeatStatus == "1111111" -> { prefs.edit().putInt("wakeAlarmId", existing.alarmId).apply(); done(true) }
                existing != null -> {
                    existing.alarmHour = hour
                    existing.alarmMinute = minute
                    existing.repeatStatus = "1111111"
                    existing.unRepeatDate = "0000-00-00"
                    existing.isOpen = true
                    modify(existing)
                }
                else -> add(create())
            }
        }
        if ((capabilities["support.textAlarm"] as? String)?.startsWith("SUPPORT") == true) {
            // สายรัดรุ่นนี้ใช้ "ปลุกแบบมีข้อความ" (ไม่ตอบคำสั่ง alarm2)
            val wl = object : ITextAlarmDataListener {
                override fun onAlarmDataChangeListListener(d: TextAlarmData?) = onWrite(d?.oprate, d?.textAlarm2SettingList)
            }
            vp.readTextAlarm(wr, object : ITextAlarmDataListener {
              override fun onAlarmDataChangeListListener(data: TextAlarmData?) {
                val op = data?.oprate
                log("ปลุกในสายรัด (ข้อความ): อ่านได้ $op · ${data?.textAlarm2SettingList?.size ?: "-"} รายการ")
                if (op !in readOk) {
                    if (op == EMultiAlarmOprate.READ_FAIL) { main.removeCallbacks(timeout); r.fail("BAND_ALARM", "อ่านนาฬิกาปลุกในสายรัดไม่ได้") }
                    return
                }
                apply(
                    data!!.textAlarm2SettingList ?: vp.textAlarmList ?: emptyList(),
                    add = { vp.addTextAlarm(wr, wl, it) },
                    modify = { vp.modifyTextAlarm(wr, wl, it) },
                    delete = { vp.deleteTextAlarm(wr, wl, it) },
                    create = {
                        TextAlarm2Setting().apply {
                            alarmHour = hour
                            alarmMinute = minute
                            repeatStatus = "1111111"
                            unRepeatDate = "0000-00-00"
                            scene = 0
                            isOpen = true
                            content = "Wake up"
                        }
                    },
                )
              }
            })
        } else {
            val wl = IAlarm2DataListListener { d -> onWrite(d?.oprate, d?.alarm2SettingList) }
            vp.readAlarm2(wr) { data ->
                val op = data?.oprate
                log("ปลุกในสายรัด: อ่านได้ $op · ${data?.alarm2SettingList?.size ?: "-"} รายการ")
                if (op !in readOk) {
                    if (op == EMultiAlarmOprate.READ_FAIL) { main.removeCallbacks(timeout); r.fail("BAND_ALARM", "อ่านนาฬิกาปลุกในสายรัดไม่ได้") }
                    return@readAlarm2
                }
                apply(
                    data!!.alarm2SettingList ?: vp.alarm2List ?: emptyList(),
                    add = { vp.addAlarm2(wr, wl, it) },
                    modify = { vp.modifyAlarm2(wr, wl, it) },
                    delete = { vp.deleteAlarm2(wr, wl, it) },
                    // ทุกวัน (1111111), scene 0 = ปลุกปกติ
                    create = { Alarm2Setting(hour, minute, "1111111", 0, "0000-00-00", true) },
                )
            }
        }
    }

    private var stopVibrate: Runnable? = null

    /** สั่นสายรัดสั้น ๆ (ใช้คำสั่ง "หาสายรัดจากโทรศัพท์") แล้วหยุดเองหลัง [seconds] วินาที — ใช้แจ้งเปลี่ยน HR zone */
    private fun vibrate(seconds: Int, r: Once) {
        if (!vp.isCurrentDeviceConnected || !pwdOk) {
            r.fail("NOT_CONNECTED", "ยังไม่ได้เชื่อมสายรัด")
            return
        }
        val l = object : IFindDevicelistener {
            override fun unSupportFindDeviceByPhone() { log("⚠ สายรัดไม่รองรับการสั่นจากโทรศัพท์"); r.fail("UNSUPPORTED", "สายรัดไม่รองรับการสั่น") }
            override fun findedDevice() = Unit
            override fun unFindDevice() = Unit
            override fun findingDevice() { r.ok(true) }
        }
        stopVibrate?.let(main::removeCallbacks)
        vp.startFindDeviceByPhone({ code -> if (code != Code.REQUEST_SUCCESS) r.fail("WRITE", "สั่งสั่นไม่สำเร็จ code=$code") else r.ok(true) }, l)
        val stop = Runnable { runCatching { vp.stopFindDeviceByPhone(noop, l) } }
        stopVibrate = stop
        main.postDelayed(stop, seconds.coerceIn(1, 10) * 1000L)
    }

    /** ยืนยันรหัสสำเร็จแล้วหรือยัง (กันแจ้ง timeout ที่มาทีหลัง) */
    @Volatile private var pwdOk = false

    /** จำนวนวันที่สายรัดเก็บข้อมูลไว้ (ได้จาก FunctionDeviceSupportData หลังยืนยันรหัส) — ห้ามขอเกินนี้ */
    private var watchDay = 3

    /** log ลง logcat และส่งไปหน้า "ตรวจสอบสายรัด" ในแอป */
    private fun log(msg: String) {
        Log.i(TAG, msg)
        emit("log", mapOf("msg" to msg, "ts" to System.currentTimeMillis()))
    }

    // listener ที่ต้องส่งคืนตอนสั่งหยุดวัด
    private var spo2Listener: ISpo2hDataListener? = null
    private var tempListener: ITemptureDetectDataListener? = null
    private var hrvListener: IHrvDetectListener? = null

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    fun dispose() {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
    }

    // ---------------------------------------------------------------- channel plumbing

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    private fun emit(event: String, data: Map<String, Any?> = emptyMap()) {
        val payload = HashMap<String, Any?>(data)
        payload["event"] = event
        main.post { sink?.success(payload) }
    }

    /** ห่อ Result ให้ตอบได้ครั้งเดียวและตอบบน main thread เสมอ */
    private class Once(private val result: MethodChannel.Result, private val main: Handler) {
        private val done = AtomicBoolean(false)
        fun ok(value: Any?) {
            if (done.compareAndSet(false, true)) main.post { result.success(value) }
        }
        fun fail(code: String, msg: String?) {
            if (done.compareAndSet(false, true)) main.post { result.error(code, msg, null) }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val r = Once(result, main)
        try {
            when (call.method) {
                "diagnostics" -> r.ok(diagnostics())
                "capabilities" -> r.ok(HashMap(capabilities))
                "setBandToggle" -> setBandToggle(call.argument<String>("name")!!, call.argument<Boolean>("on") ?: true, r)
                "vibrate" -> vibrate(call.argument<Int>("seconds") ?: 5, r)
                "setWakeAlarm" -> setWakeAlarm(
                    call.argument<Int>("hour")!!, call.argument<Int>("minute")!!, call.argument<Boolean>("enabled") ?: true, r,
                )
                "requestEnableBluetooth" -> requestEnableBluetooth(r)
                "startScan" -> startScan(r)
                "stopScan" -> { vp.stopScanDevice(); r.ok(null) }
                "connect" -> connect(
                    call.argument<String>("mac")!!,
                    call.argument<String>("name") ?: "",
                    call.argument<String>("password") ?: "0000",
                    call.argument<Boolean>("is24h") ?: true,
                    r,
                )
                "disconnect" -> {
                    connectingMac = null
                    connectTimeout?.let(main::removeCallbacks)
                    pwdOk = false
                    vp.disconnectWatch { r.ok(it == Code.REQUEST_SUCCESS) }
                }
                "isConnected" -> r.ok(vp.isCurrentDeviceConnected)
                "readBattery" -> readBattery(r)
                "syncPersonInfo" -> syncPersonInfo(call, r)
                // iOS ต้องดึงเข้าฐานข้อมูลของ SDK ก่อน; Android อ่านตรงได้เลย
                "prepareSync" -> r.ok(null)
                "readSteps" -> readSteps(r)
                "readSleep" -> readSleep(call.argument<Int>("days") ?: 3, r)
                "readOrigin" -> readOrigin(call.argument<Int>("days") ?: 3, r)
                "startMeasure" -> startMeasure(call.argument<String>("type")!!, r)
                "stopMeasure" -> stopMeasure(call.argument<String>("type")!!, r)
                else -> result.notImplemented()
            }
        } catch (t: Throwable) {
            Log.e(TAG, "call ${call.method} failed", t)
            log("✖ ${call.method} ล้มเหลว: ${t.javaClass.simpleName}: ${t.message}")
            r.fail("NATIVE_ERROR", t.message)
        }
    }

    // ---------------------------------------------------------------- diagnostics

    private fun diagnostics(): Map<String, Any?> {
        val bt = (appContext.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        val lm = appContext.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        val locationOn = when {
            lm == null -> null
            Build.VERSION.SDK_INT >= 28 -> lm.isLocationEnabled
            else -> lm.isProviderEnabled(LocationManager.GPS_PROVIDER) || lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
        }
        return mapOf(
            "android" to Build.VERSION.RELEASE,
            "sdkInt" to Build.VERSION.SDK_INT,
            "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "hasBluetooth" to (bt != null),
            "bluetoothOn" to (bt?.isEnabled == true),
            "locationOn" to locationOn,
            // Android 11 ลงไป ต้องเปิด Location ถึงจะค้นหาอุปกรณ์ BLE เจอ
            "locationRequired" to (Build.VERSION.SDK_INT <= 30),
            "connected" to runCatching { vp.isCurrentDeviceConnected }.getOrDefault(false),
            "watchDay" to watchDay,
        )
    }

    private fun requestEnableBluetooth(r: Once) {
        try {
            val intent = Intent(android.bluetooth.BluetoothAdapter.ACTION_REQUEST_ENABLE)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            appContext.startActivity(intent)
            log("ขอให้ผู้ใช้เปิดบลูทูธ")
            r.ok(true)
        } catch (t: Throwable) {
            log("✖ เปิดหน้าขอเปิดบลูทูธไม่ได้: ${t.message}")
            r.ok(false)
        }
    }

    // ---------------------------------------------------------------- scan / connect

    private val seen = HashSet<String>()

    private fun startScan(r: Once) {
        if (!BluetoothUtils.isBluetoothEnabled()) {
            log("✖ บลูทูธปิดอยู่ — เปิดบลูทูธก่อนค้นหา")
            r.fail("BT_OFF", "บลูทูธของโทรศัพท์ปิดอยู่")
            return
        }
        seen.clear()
        if (vp.isCurrentDeviceConnected) log("ℹ สายรัดเชื่อมกับแอปอยู่แล้ว — สายรัดที่เชื่อมอยู่จะไม่ปรากฏในการค้นหา")
        log("เริ่มค้นหาสายรัด…")
        vp.startScanDevice(object : SearchResponse {
            override fun onSearchStarted() = emit("scanStarted")
            override fun onDeviceFounded(device: SearchResult) {
                if (seen.add(device.address)) log("พบ ${device.name} (${device.address}) rssi=${device.rssi}")
                emit("scan", mapOf("name" to device.name, "mac" to device.address, "rssi" to device.rssi))
            }
            override fun onSearchStopped() {
                log("หยุดค้นหา — พบ ${seen.size} เครื่อง")
                emit("scanStopped")
            }
            override fun onSearchCanceled() = emit("scanStopped")
        })
        r.ok(null)
    }

    private fun connectionEvent(phase: String, mac: String, name: String, extra: Map<String, Any?> = emptyMap()) {
        emit("connection", mapOf("phase" to phase, "mac" to mac, "name" to name) + extra)
    }

    /** การเชื่อมต่อที่กำลังทำอยู่ — กันสั่งซ้อนกัน (ซ้อนแล้ว SDK ค้างได้หลายนาที) */
    @Volatile private var connectingMac: String? = null
    private var connectTimeout: Runnable? = null

    private fun connect(mac: String, name: String, password: String, is24h: Boolean, r: Once) {
        if (vp.isCurrentDeviceConnected && pwdOk) {
            log("เชื่อมอยู่แล้ว — ไม่ต้องเชื่อมซ้ำ")
            connectionEvent("connected", mac, name)
            r.ok(true)
            return
        }
        if (connectingMac != null) {
            log("⚠ กำลังเชื่อม $connectingMac อยู่ — ข้ามคำสั่งซ้ำ")
            r.fail("BUSY", "กำลังเชื่อมต่ออยู่ รอสักครู่")
            return
        }
        connectingMac = mac
        // ค้างเกิน 30 วินาที → ยกเลิกและแจ้งล้มเหลว ให้ผู้ใช้ค้นหาใหม่ได้
        connectTimeout?.let(main::removeCallbacks)
        connectTimeout = Runnable {
            if (connectingMac == mac && !pwdOk) {
                log("✖ เชื่อมต่อนานเกิน 30 วินาที — ยกเลิก")
                connectingMac = null
                runCatching { vp.disconnectWatch(noop) }
                connectionEvent("failed", mac, name, mapOf("message" to "เชื่อมต่อนานเกินไป ลองค้นหาใหม่อีกครั้ง"))
                r.fail("TIMEOUT", "connect timeout")
            }
        }.also { main.postDelayed(it, 30_000) }
        connectionEvent("connecting", mac, name)
        log("กำลังเชื่อมต่อ $name ($mac)…")
        // สายรัดบางรุ่น (เช่น VANTA) ให้ผู้ใช้กดยืนยันบนสายรัด — ค่าตั้งต้น 12 วิ สั้นไป ขยายเป็น 30 วิ
        // ไม่ต้องให้ผู้ใช้กดยืนยันบนสายรัด (VANTA ส่ง timeout มาทีหลังแม้ยืนยันรหัสสำเร็จแล้ว)
        vp.setDeviceShowConfirm(false)
        vp.setConnectionConfirmTimeout(30)
        pwdOk = false
        vp.registerConnectStatusListener(mac, object : IABleConnectStatusListener() {
            override fun onConnectStatusChanged(address: String?, status: Int) {
                log("สถานะการเชื่อมต่อเปลี่ยน: $status (16=เชื่อมแล้ว, 32=หลุด)")
                if (status == Constants.STATUS_DISCONNECTED) {
                    pwdOk = false
                    connectionEvent("disconnected", mac, name)
                }
            }
        })
        vp.connectDevice(mac, name,
            IConnectResponse { code, _, isOad ->
                log("connectState code=$code (0=สำเร็จ) OTA=$isOad")
                if (code != Code.REQUEST_SUCCESS) {
                    connectingMac = null
                    connectTimeout?.let(main::removeCallbacks)
                    connectionEvent("failed", mac, name, mapOf("message" to "เชื่อมต่อไม่สำเร็จ ($code)"))
                    r.fail("CONNECT_FAILED", "connect code=$code")
                } else if (isOad) {
                    connectionEvent("failed", mac, name, mapOf("message" to "อุปกรณ์อยู่ในโหมดอัปเดตเฟิร์มแวร์"))
                    r.fail("OAD_MODE", "device in OTA mode")
                }
            },
            INotifyResponse { state ->
                log("notifyState=$state (0=สำเร็จ)${if (state == Code.REQUEST_SUCCESS) " → ส่งรหัส $password" else ""}")
                if (state == Code.REQUEST_SUCCESS) {
                    log("ยืนยันรหัสกับสายรัด…")
                    connectionEvent("verifying", mac, name)
                    confirmPassword(mac, name, password, is24h, r)
                } else {
                    connectionEvent("failed", mac, name, mapOf("message" to "เปิด notify ไม่สำเร็จ"))
                    r.fail("NOTIFY_FAILED", "notify state=$state")
                }
            })
    }

    private fun confirmPassword(mac: String, name: String, password: String, is24h: Boolean, r: Once) {
        vp.confirmDevicePwd(
            noop,
            object : IPwdDataListener {
                override fun onPwdDataChange(data: PwdData) {
                    val status = data.getmStatus()
                    dumpCaps("pwd", data)
                    log("ผลยืนยันรหัส: $status · อุปกรณ์ #${data.deviceNumber} fw ${data.deviceVersion}")
                    connectingMac = null
                    connectTimeout?.let(main::removeCallbacks)
                    if (status == EPwdStatus.CHECK_SUCCESS || status == EPwdStatus.CHECK_AND_TIME_SUCCESS) {
                        pwdOk = true
                        val sp = VpSpGetUtil.getVpSpVariInstance(appContext)
                        log("โปรโตคอลข้อมูล v${runCatching { sp.originProtocolVersion }.getOrNull()} · การนอนแบบละเอียด=${runCatching { sp.isSupportPreciseSleep }.getOrNull()}")
                        connectionEvent("connected", mac, name, mapOf(
                            "firmware" to data.deviceVersion,
                            "deviceNumber" to data.deviceNumber,
                        ))
                        r.ok(true)
                    } else {
                        connectionEvent("failed", mac, name, mapOf("message" to "รหัสผ่านอุปกรณ์ไม่ถูกต้อง"))
                        r.fail("PWD_FAILED", "status=$status")
                    }
                }

                override fun onConnectionConfirmTimeout() {
                    if (pwdOk) {
                        log("(ข้าม) แจ้งหมดเวลายืนยัน แต่ยืนยันรหัสสำเร็จไปแล้ว — ยังเชื่อมต่ออยู่")
                        return
                    }
                    log("✖ ผู้ใช้ไม่ได้กดยืนยันบนสายรัดทันเวลา")
                    connectionEvent("failed", mac, name, mapOf("message" to "ไม่ได้กดยืนยันบนสายรัดภายใน 30 วินาที — กดค้นหาแล้วเชื่อมใหม่ แล้วกดยืนยันบนสายรัด"))
                    r.fail("CONFIRM_TIMEOUT", "user did not confirm on device")
                }
            },
            object : IDeviceFuctionDataListener {
                override fun onFunctionSupportDataChange(data: FunctionDeviceSupportData?) {
                    val day = data?.wathcDay ?: 0
                    if (day > 0) watchDay = day
                    log("สายรัดเก็บข้อมูลย้อนหลังได้ $day วัน")
                    dumpCaps("support", data)
                }
                override fun onDeviceFunctionPackage1Report(p: DeviceFunctionPackage1?) = dumpCaps("pkg1", p)
                override fun onDeviceFunctionPackage2Report(p: DeviceFunctionPackage2?) = dumpCaps("pkg2", p)
                override fun onDeviceFunctionPackage3Report(p: DeviceFunctionPackage3?) = dumpCaps("pkg3", p)
                override fun onDeviceFunctionPackage4Report(p: DeviceFunctionPackage4?) = dumpCaps("pkg4", p)
                override fun onDeviceFunctionPackage5Report(p: DeviceFunctionPackage5?) = dumpCaps("pkg5", p)
            },
            object : ISocialMsgDataListener {
                override fun onSocialMsgSupportDataChange(data: FunctionSocailMsgData?) {}
                override fun onSocialMsgSupportDataChange2(data: FunctionSocailMsgData?) {}
            },
            object : ICustomSettingDataListener {
                override fun OnSettingDataChange(data: CustomSettingData?) {
                    if (data != null) customSetting = data
                    dumpCaps("setting", data)
                }
            },
            password,
            is24h,
        )
    }

    // ---------------------------------------------------------------- reads

    private fun readBattery(r: Once) {
        vp.readBattery(noop, IBatteryDataListener { data ->
            // บางรุ่นรายงานเป็นระดับ 0–4 แทนเปอร์เซ็นต์
            log("แบตเตอรี่: percent=${data.isPercent} ${data.batteryPercent}% level=${data.batteryLevel}")
            r.ok(if (data.isPercent) data.batteryPercent else data.batteryLevel * 25)
        })
    }

    private fun syncPersonInfo(call: MethodCall, r: Once) {
        val sex = if (call.argument<Boolean>("male") != false) ESex.MAN else ESex.WOMEN
        val info = PersonInfoData(
            sex,
            call.argument<Int>("height") ?: 170,
            call.argument<Int>("weight") ?: 65,
            call.argument<Int>("age") ?: 30,
            call.argument<Int>("stepGoal") ?: 8000,
        )
        vp.syncPersonInfo(noop, IPersonInfoDataListener { status ->
            log("ส่งข้อมูลส่วนตัว: $status")
            r.ok(status.name)
        }, info)
    }

    private fun readSteps(r: Once) {
        vp.readSportStep(noop, ISportDataListener { d ->
            log("ก้าววันนี้: ${d.step} ก้าว ${d.dis} km ${d.kcal} kcal")
            r.ok(mapOf("steps" to d.step, "dist" to d.dis, "kcal" to d.kcal))
        })
    }

    private fun TimeData?.epochMillis(): Long? {
        if (this == null || year <= 0) return null
        val c = Calendar.getInstance()
        c.set(year, month - 1, day, hour, minute, second)
        c.set(Calendar.MILLISECOND, 0)
        return c.timeInMillis
    }

    private fun readSleep(days: Int, r: Once) {
        val out = ArrayList<Map<String, Any?>>()
        val d = days.coerceIn(1, watchDay)
        log("อ่านการนอนย้อนหลัง $d วัน…")
        vp.readSleepData(noop, object : ISleepDataListener {
            override fun onSleepDataChange(day: String?, d: SleepData) {
                val row = HashMap<String, Any?>(mapOf(
                    "date" to d.date,
                    "start" to d.sleepDown.epochMillis(),
                    "end" to d.sleepUp.epochMillis(),
                    "total" to d.allSleepTime,
                    "deep" to d.deepSleepTime,
                    "light" to d.lowSleepTime,
                    "wake" to d.wakeCount,
                    "quality" to d.sleepQulity,
                    // กราฟการนอน: ปกติ 1 ตัว = 5 นาที (0 ตื้น,1 ลึก,2 ตื่น) / ละเอียด 1 ตัว = 1 นาที (0 ลึก,1 ตื้น,2 REM,3 นอนไม่หลับ,4 ตื่น)
                    "line" to d.sleepLine,
                    "precise" to false,
                ))
                if (d is SleepPrecisionData) {
                    row["precise"] = true
                    row["unitSec"] = d.onePointDuration.takeIf { it > 0 } ?: 60
                    row["deepScore"] = d.deepScore
                    row["getUpScore"] = d.getUpScore
                    row["efficiencyScore"] = d.sleepEfficiencyScore
                    row["fallAsleepScore"] = d.fallAsleepScore
                    row["durationScore"] = d.sleepTimeScore
                    row["insomniaScore"] = d.insomniaScore
                    row["firstDeep"] = d.firstDeepDuration
                    row["getUpDuration"] = d.getUpDuration
                    row["getUpToDeepAve"] = d.getUpToDeepAve
                    row["insomniaDuration"] = d.insomniaDuration
                    row["insomniaTimes"] = d.insomniaTimes
                }
                log("การนอน ${d.date}: ${d.allSleepTime} นาที ลึก ${d.deepSleepTime} ตื้น ${d.lowSleepTime} · ${if (d is SleepPrecisionData) "ละเอียด" else "ปกติ"} · กราฟ ${d.sleepLine?.length ?: 0} จุด")
                out.add(row)
            }
            override fun onSleepProgress(progress: Float) = emit("progress", mapOf("task" to "sleep", "value" to progress.toDouble()))
            override fun onSleepProgressDetail(day: String?, packageNumber: Int) {}
            override fun onReadSleepComplete() {
                log("อ่านการนอนเสร็จ: ${out.size} ช่วง")
                r.ok(out)
            }
        }, d)
    }

    private fun IntArray?.avgIn(range: IntRange): Double? =
        this?.filter { it in range }?.takeIf { it.isNotEmpty() }?.average()

    private fun originRow(o: OriginData, oxygens: IntArray?, stress: Int): Map<String, Any?>? {
        val ts = o.getmTime().epochMillis() ?: return null
        val oxy = oxygens?.filter { it in 70..100 } ?: emptyList()
        // สายรัดโปรโตคอลใหม่ (v5) ไม่ใส่ rateValue — ใช้ค่าเฉลี่ยจาก ppgs (หรือ ecgs) แทน ตามเอกสาร SDK
        val o3 = o as? OriginData3
        val hr = o.rateValue.takeIf { it > 0 }?.toDouble()
            ?: o3?.ppgs.avgIn(30..220) ?: o3?.ecgs.avgIn(30..220) ?: 0.0
        return mapOf(
            "ts" to ts,
            "hr" to hr,
            "glucose" to (o3?.bloodGlucose?.toDouble() ?: 0.0),
            "met" to (o3?.met?.toDouble() ?: 0.0),
            "resp" to (o3?.resRates.avgIn(5..60) ?: 0.0),
            "sys" to o.highValue,
            "dia" to o.lowValue,
            "spo2" to if (oxy.isEmpty()) 0 else oxy.average(),
            "stress" to stress,
            "temp" to o.temperature,
            "steps" to o.stepValue,
        )
    }

    /**
     * ข้อมูลราย 5 นาที — สายรัดแต่ละรุ่นใช้โปรโตคอลต่างกัน
     * version ≥ 3 → IOriginData3Listener (ส่งเป็นลิสต์ มี SpO2/ความเครียด/น้ำตาล/MET), ต่ำกว่า → IOriginDataListener
     */
    private fun readOrigin(days: Int, r: Once) {
        val out = ArrayList<Map<String, Any?>>()
        val d = days.coerceIn(1, watchDay)
        val version = runCatching { VpSpGetUtil.getVpSpVariInstance(appContext).originProtocolVersion }.getOrDefault(-1)
        log("อ่านข้อมูลราย 5 นาที ย้อนหลัง $d วัน · โปรโตคอล v$version…")

        fun progress(p: Float) = emit("progress", mapOf("task" to "origin", "value" to p.toDouble()))
        fun complete() {
            log("อ่านข้อมูลราย 5 นาทีเสร็จ: ${out.size} จุด")
            r.ok(out)
        }
        fun timeout(day: Int) {
            log("⚠ อ่านข้อมูลวันที่ $day หมดเวลา — ส่งเท่าที่อ่านได้ (${out.size} จุด)")
            r.ok(out)
        }

        // v3 ขึ้นไป (VANTA = v5) ใช้ IOriginData3Listener — ถ้าใช้ listener เก่ากับ v5 จะค้างไม่ส่ง complete
        val listener: IOriginProgressListener = if (version >= 3) {
            object : IOriginData3Listener {
                override fun onOriginFiveMinuteListDataChange(list: MutableList<OriginData3>?) {
                    list?.forEach { o -> originRow(o, o.oxygens, o.pressure)?.let(out::add) }
                }
                override fun onOriginHalfHourDataChange(data: OriginHalfHourData?) {}
                override fun onOriginHRVOriginListDataChange(list: MutableList<HRVOriginData>?) {
                    list?.forEach { h ->
                        val ts = h.getmTime().epochMillis() ?: return@forEach
                        if (h.hrvValue in 1..250) out.add(mapOf("ts" to ts, "hrv" to h.hrvValue))
                    }
                }
                override fun onOriginSpo2OriginListDataChange(list: MutableList<Spo2hOriginData>?) {}
                override fun onReadOriginProgressDetail(day: Int, date: String?, all: Int, num: Int) {}
                override fun onReadOriginProgress(p: Float) = progress(p)
                override fun onReadOriginComplete() = complete()
                override fun onReadTimeout(day: Int) = timeout(day)
            }
        } else {
            object : IOriginDataListener {
                override fun onOringinFiveMinuteDataChange(o: OriginData?) {
                    o?.let { originRow(it, null, 0)?.let(out::add) }
                }
                override fun onOringinHalfHourDataChange(data: OriginHalfHourData?) {}
                override fun onReadOriginProgressDetail(day: Int, date: String?, all: Int, num: Int) {}
                override fun onReadOriginProgress(p: Float) = progress(p)
                override fun onReadOriginComplete() = complete()
                override fun onReadTimeout(day: Int) = timeout(day)
            }
        }
        vp.readOriginData(noop, listener, d)
    }

    // ---------------------------------------------------------------- live measurement

    /**
     * status = สถานะชั่วคราวระหว่างวัด (WEAR / BUSY / INIT) — ไม่ใช่การล้มเหลว
     * สายรัดมักรายงาน "ไม่ได้สวม" สั้น ๆ ตอนเริ่มขณะเซนเซอร์ปรับตัว และ "ไม่ว่าง" ขณะวัดอัตโนมัติราย 5 นาที
     * error = จบการวัดจริง (เช่น แบตต่ำ ไม่รองรับ)
     */
    private val lastStatus = HashMap<String, String>()

    private fun measureEvent(type: String, value: Number? = null, value2: Number? = null,
                             progress: Int? = null, done: Boolean = false, error: String? = null,
                             status: String? = null) {
        if (done || error != null) log("ผลวัด $type: value=$value${if (value2 != null) "/$value2" else ""} error=$error")
        if (status != null && lastStatus[type] != status) {
            lastStatus[type] = status
            log("สถานะระหว่างวัด $type: $status")
        }
        emit("measure", mapOf(
            "type" to type, "value" to value?.toDouble(), "value2" to value2?.toDouble(),
            "progress" to progress, "done" to done, "error" to error, "status" to status,
        ))
    }

    private fun startMeasure(type: String, r: Once) {
        log("เริ่มวัด $type")
        lastStatus.remove(type)
        when (type) {
            "hr" -> vp.startDetectHeart(noop, IHeartDataListener { d ->
                when (d.heartStatus) {
                    EHeartStatus.STATE_HEART_WEAR_ERROR -> measureEvent(type, status = "WEAR")
                    EHeartStatus.STATE_HEART_BUSY -> measureEvent(type, status = "BUSY")
                    EHeartStatus.STATE_INIT, EHeartStatus.STATE_HEART_DETECT -> measureEvent(type, status = "DETECTING")
                    EHeartStatus.STATE_LOW_BATTERY -> measureEvent(type, done = true, error = "LOW_BATTERY")
                    else -> if (d.data > 0) measureEvent(type, d.data, status = "OK") else measureEvent(type, status = "DETECTING")
                }
            })
            "spo2" -> {
                val l = ISpo2hDataListener { d ->
                    when (d.deviceState) {
                        EDeviceStatus.UNPASS_WEAR -> measureEvent(type, status = "WEAR")
                        EDeviceStatus.CHARG_LOW -> measureEvent(type, done = true, error = "LOW_BATTERY")
                        EDeviceStatus.CHARGING -> measureEvent(type, done = true, error = "CHARGING")
                        EDeviceStatus.BUSY, EDeviceStatus.DETECT_HEART, EDeviceStatus.DETECT_FTG, EDeviceStatus.DETECT_BP,
                        EDeviceStatus.DETECT_PPG, EDeviceStatus.DETECT_AUTO_FIVE -> measureEvent(type, status = "BUSY")
                        else -> measureEvent(type, if (d.value > 0) d.value else null,
                            progress = d.checkingProgress, done = d.value > 0 && !d.isChecking,
                            status = if (d.value > 0) "OK" else "DETECTING")
                    }
                }
                spo2Listener = l
                vp.startDetectSPO2H(noop, l)
            }
            "bp" -> vp.startDetectBP(noop, IBPDetectDataListener { d ->
                when (d.status) {
                    EBPDetectStatus.STATE_BP_WEAR_OFF -> measureEvent(type, progress = d.progress, status = "WEAR")
                    EBPDetectStatus.STATE_BP_BUSY -> measureEvent(type, progress = d.progress, status = "BUSY")
                    EBPDetectStatus.STATE_BP_LOW_BATTERY -> measureEvent(type, done = true, error = "LOW_BATTERY")
                    EBPDetectStatus.STATE_BP_CHARGING -> measureEvent(type, done = true, error = "CHARGING")
                    else -> {
                        val done = d.progress >= 100 && d.highPressure > 0
                        measureEvent(type, if (done) d.highPressure else null, if (done) d.lowPressure else null,
                            progress = d.progress, done = done, status = "DETECTING")
                    }
                }
            }, EBPDetectModel.DETECT_MODEL_PUBLIC)
            "temp" -> {
                val l = ITemptureDetectDataListener { d ->
                    val done = d.progress >= 100 && d.tempture > 0
                    measureEvent(type, if (done) d.tempture else null, progress = d.progress, done = done, status = "DETECTING")
                }
                tempListener = l
                vp.startDetectTempture(noop, l)
            }
            "hrv" -> {
                val l = object : IHrvDetectListener {
                    override fun onHrvDetect(value: Int) = measureEvent(type, value, done = true)
                    // HRV/ความเครียด: SDK จบการวัดเองเมื่อ failed — ส่ง error แต่ใช้รหัสเดียวกับสถานะ
                    override fun onDetectFailed(state: HrvDetectState) =
                        measureEvent(type, done = true, error = state.name)
                    override fun onDetectStop() {}
                }
                hrvListener = l
                vp.startDetectHrv(noop, l)
            }
            "stress" -> vp.startDetectPressure(noop, object : IPressureDetectListener {
                override fun onDetecting(progress: Int) = measureEvent(type, progress = progress, status = "DETECTING")
                override fun onDetectSuccess(value: Int) = measureEvent(type, value, progress = 100, done = true)
                override fun onDetectFailed(state: PressureDetectState) =
                    measureEvent(type, done = true, error = state.name)
                override fun onDetectStop() {}
            })
            else -> { r.fail("UNSUPPORTED", "measure $type"); return }
        }
        r.ok(null)
    }

    private fun stopMeasure(type: String, r: Once) {
        when (type) {
            "hr" -> vp.stopDetectHeart(noop)
            "spo2" -> spo2Listener?.let { vp.stopDetectSPO2H(noop, it) }
            "bp" -> vp.stopDetectBP(noop, EBPDetectModel.DETECT_MODEL_PUBLIC)
            "temp" -> tempListener?.let { vp.stopDetectTempture(noop, it) }
            "hrv" -> hrvListener?.let { vp.stopDetectHrv(noop, it) }
            "stress" -> vp.stopDetectPressure(noop)
        }
        r.ok(null)
    }
}
