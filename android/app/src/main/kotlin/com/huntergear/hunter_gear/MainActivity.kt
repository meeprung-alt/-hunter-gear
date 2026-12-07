package com.huntergear.hunter_gear

import com.huntergear.hunter_gear.assistant.AssistantBridge
import com.huntergear.hunter_gear.veepoo.VeepooBridge
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var veepoo: VeepooBridge? = null
    private var assistant: AssistantBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        veepoo = VeepooBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        assistant = AssistantBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        record = com.huntergear.hunter_gear.record.RecordBridge(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    private var record: com.huntergear.hunter_gear.record.RecordBridge? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        debugHooks(intent)
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        debugHooks(intent)
    }

    /** เฉพาะ debug build: `am start ... --ei hunter_test_alarm 90` = ทดสอบปลุกจริงในอีก 90 วินาที */
    private fun debugHooks(i: android.content.Intent?) {
        if (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE == 0) return
        val sec = i?.getIntExtra("hunter_test_alarm", 0) ?: 0
        if (sec > 0) {
            val cfg = com.huntergear.hunter_gear.assistant.AssistantAlarms.load(this, "wake") ?: org.json.JSONObject()
            com.huntergear.hunter_gear.assistant.AssistantAlarms.armTest(this, sec, org.json.JSONObject(cfg.toString()))
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        veepoo?.dispose()
        veepoo = null
        assistant?.dispose()
        assistant = null
        record?.dispose()
        record = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
