import CoreBluetooth
import Flutter
import UIKit
import VeepooBleSDK

/// สะพาน Flutter <-> HBand/Veepoo iOS SDK (VPBleCentralManage)
///
/// ใช้ contract เดียวกับ Android (VeepooBridge.kt):
///   MethodChannel "hunter/veepoo"        — startScan, stopScan, connect, disconnect, isConnected, readBattery,
///                                          syncPersonInfo, prepareSync, readSteps, readSleep, readOrigin,
///                                          startMeasure, stopMeasure
///   EventChannel  "hunter/veepoo/events" — scan, scanStopped, connection, measure, progress
///
/// หมายเหตุ: SDK iOS อ่านข้อมูลย้อนหลังเข้าฐานข้อมูลภายในของ SDK ก่อน (veepooSdkStartReadDeviceAllData)
/// แล้วค่อย query ด้วย VPDataBaseOperation — จึงมีเมธอด prepareSync เพิ่มจากฝั่ง Android
/// enum ของ SDK เทียบด้วย rawValue (ตามค่าใน VPPublicDefine.h) เพื่อไม่ผูกกับชื่อ case ที่ Swift แปลงให้
public class HunterBandPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var sink: FlutterEventSink?
  private var scanned: [String: VPPeripheralModel] = [:]
  private var pendingConnect: FlutterResult?
  private var connectingMac = ""
  private var connectingName = ""

  private var ble: VPBleCentralManage { VPBleCentralManage.sharedBleManager() }
  private var manage: VPPeripheralBaseManage { ble.peripheralManage }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = HunterBandPlugin()
    let method = FlutterMethodChannel(name: "hunter/veepoo", binaryMessenger: registrar.messenger())
    let events = FlutterEventChannel(name: "hunter/veepoo/events", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: method)
    events.setStreamHandler(instance)
    instance.listenConnectionChanges()
  }

  // MARK: - plumbing

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  private func emit(_ event: String, _ data: [String: Any?] = [:]) {
    var payload: [String: Any] = ["event": event]
    for (k, v) in data { payload[k] = v ?? NSNull() }
    DispatchQueue.main.async { self.sink?(payload) }
  }

  private func reply(_ result: @escaping FlutterResult, _ value: Any?) {
    DispatchQueue.main.async { result(value) }
  }

  private func fail(_ result: @escaping FlutterResult, _ code: String, _ message: String) {
    DispatchQueue.main.async { result(FlutterError(code: code, message: message, details: nil)) }
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "startScan": startScan(result)
    case "stopScan":
      ble.veepooSDKStopScanDevice()
      emit("scanStopped")
      result(nil)
    case "connect":
      connect(mac: args["mac"] as? String ?? "", name: args["name"] as? String ?? "", result: result)
    case "disconnect":
      ble.veepooSDKDisconnectDevice()
      result(true)
    case "isConnected": result(ble.isConnected)
    case "readBattery": readBattery(result)
    case "syncPersonInfo": syncPersonInfo(args, result)
    case "prepareSync": prepareSync(result)
    case "readSteps": readSteps(result)
    case "readSleep": readSleep(days: args["days"] as? Int ?? 3, result)
    case "readOrigin": readOrigin(days: args["days"] as? Int ?? 3, result)
    case "startMeasure": startMeasure(args["type"] as? String ?? "", result)
    case "stopMeasure":
      stopMeasure(args["type"] as? String ?? "")
      result(nil)
    default: result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - scan / connect

  private func startScan(_ result: @escaping FlutterResult) {
    scanned.removeAll()
    emit("scanStarted")
    ble.veepooSDKStartScanDeviceAndReceiveScanningDevice { [weak self] model in
      guard let self, let model, let mac = model.deviceAddress else { return }
      self.scanned[mac] = model
      let rssi = (model.value(forKey: "RSSI") as? NSNumber)?.intValue ?? -100
      self.emit("scan", ["name": model.deviceName ?? "", "mac": mac, "rssi": rssi])
    }
    result(nil)
  }

  private func connectionEvent(_ phase: String, message: String? = nil, firmware: String? = nil) {
    emit("connection", [
      "phase": phase, "mac": connectingMac, "name": connectingName,
      "message": message, "firmware": firmware,
    ])
  }

  /// เฝ้าดูการหลุดการเชื่อมต่อ (VPDeviceConnectState: 0 = DisConnect)
  private func listenConnectionChanges() {
    ble.vpBleConnectStateChangeBlock = { [weak self] state in
      if state.rawValue == 0 { self?.connectionEvent("disconnected") }
    }
  }

  private func connect(mac: String, name: String, result: @escaping FlutterResult) {
    guard let model = scanned[mac] else {
      fail(result, "NOT_FOUND", "ไม่พบสายรัดในรายการที่ค้นเจอ ลองค้นหาใหม่")
      return
    }
    ble.veepooSDKStopScanDevice()
    connectingMac = mac
    connectingName = name
    pendingConnect = result
    ble.is24HourFormat = true
    connectionEvent("connecting")
    // SDK ส่งรหัสเริ่มต้น 0000 และซิงก์เวลาให้อัตโนมัติหลังเชื่อมต่อ
    ble.veepooSDKConnectDevice(model) { [weak self] state in
      guard let self else { return }
      // DeviceConnectState ใน VPPublicDefine.h
      switch state.rawValue {
      case 1: self.connectionEvent("connecting")
      case 2: self.connectionEvent("verifying")
      case 4:
        self.connectionEvent("connected", firmware: self.ble.peripheralModel?.deviceVersion)
        self.finishConnect(true)
      case 0: self.connectFailed("POWERED_OFF", "บลูทูธของโทรศัพท์ปิดอยู่")
      case 3: self.connectFailed("CONNECT_FAILED", "เชื่อมต่อไม่สำเร็จ")
      case 5: self.connectFailed("PWD_FAILED", "รหัสผ่านอุปกรณ์ไม่ถูกต้อง")
      case 6: self.connectFailed("TIMEOUT", "เชื่อมต่อหมดเวลา")
      case 7: self.connectFailed("CONFIRM_TIMEOUT", "ไม่ได้กดยืนยันบนสายรัดภายในเวลาที่กำหนด")
      default: break
      }
    }
  }

  private func connectFailed(_ code: String, _ message: String) {
    connectionEvent("failed", message: message)
    if let r = pendingConnect {
      pendingConnect = nil
      fail(r, code, message)
    }
  }

  private func finishConnect(_ ok: Bool) {
    if let r = pendingConnect {
      pendingConnect = nil
      reply(r, ok)
    }
  }

  // MARK: - device info

  private func readBattery(_ result: @escaping FlutterResult) {
    manage.veepooSDKReadDeviceBatteryInfo { [weak self] isPercent, _, battery in
      // บางรุ่นรายงานเป็นระดับ 0–4 แทนเปอร์เซ็นต์
      self?.reply(result, isPercent ? Int(battery) : Int(battery) * 25)
    }
  }

  private func syncPersonInfo(_ args: [String: Any], _ result: @escaping FlutterResult) {
    let age = args["age"] as? Int ?? 30
    let birthYear = Self.gregorian.component(.year, from: Date()) - age
    let male = args["male"] as? Bool ?? true
    manage.veepooSDKSynchronousPersonalInformation(
      withStature: UInt(args["height"] as? Int ?? 170),
      weight: UInt(args["weight"] as? Int ?? 65),
      birth: UInt(birthYear),
      sex: male ? 1 : 0,  // 0 = หญิง, 1 = ชาย
      targetStep: UInt(min(max(args["stepGoal"] as? Int ?? 10000, 0), 60000))
    ) { [weak self] ok in
      self?.reply(result, ok == 1 ? "OPRATE_SUCCESS" : "OPRATE_FAIL")
    }
  }

  // MARK: - history

  /// ดึงข้อมูลจากสายรัดเข้าฐานข้อมูลของ SDK (และ SpO2 ถ้ารุ่นนั้นรองรับ)
  private func prepareSync(_ result: @escaping FlutterResult) {
    guard ble.isConnected else {
      fail(result, "NOT_CONNECTED", "ยังไม่ได้เชื่อมสายรัด")
      return
    }
    var finished = false
    manage.veepooSdkStartReadDeviceAllData { [weak self] state, totalDay, currentDay, dayProgress in
      guard let self, !finished else { return }
      // VPReadDeviceBaseDataState: 0 start, 1 reading, 2 complete
      switch state.rawValue {
      case 1:
        let total = max(Double(totalDay), 1)
        let pct = (Double(currentDay) - 1 + Double(dayProgress) / 100) / total * 90
        self.emit("progress", ["task": "origin", "value": max(0, min(90, pct))])
      case 2:
        finished = true
        self.readOxygenIfSupported { self.reply(result, nil) }
      default: break
      }
    }
  }

  private func readOxygenIfSupported(_ done: @escaping () -> Void) {
    guard (ble.peripheralModel?.oxygenType ?? 0) > 0 else {
      done()
      return
    }
    var finished = false
    manage.veepooSdkStartReadDeviceOxygenData { [weak self] state, _, _, _ in
      guard !finished, state.rawValue == 2 else { return }
      finished = true
      self?.emit("progress", ["task": "oxygen", "value": 100.0])
      done()
    }
  }

  private var tableID: String { ble.peripheralModel?.deviceAddress ?? "" }

  private static let gregorian: Calendar = {
    var c = Calendar(identifier: .gregorian)  // เครื่องที่ตั้งปฏิทินพุทธจะได้ปี 25xx ถ้าไม่บังคับ
    c.timeZone = .current
    return c
  }()

  private static func formatter(_ pattern: String) -> DateFormatter {
    let f = DateFormatter()
    f.calendar = gregorian
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = .current
    f.dateFormat = pattern
    return f
  }

  private static let dayFormat = HunterBandPlugin.formatter("yyyy-MM-dd")
  private static let dateTimeFormats = ["yyyy/MM/dd HH:mm", "yyyy-MM-dd HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy/MM/dd HH:mm:ss"]
    .map { HunterBandPlugin.formatter($0) }

  private func dayString(daysAgo: Int) -> String {
    let d = Self.gregorian.date(byAdding: .day, value: -daysAgo, to: Date()) ?? Date()
    return Self.dayFormat.string(from: d)
  }

  private static func millis(_ text: String?) -> Int64? {
    guard let text, !text.isEmpty else { return nil }
    for f in dateTimeFormats {
      if let d = f.date(from: text) { return Int64(d.timeIntervalSince1970 * 1000) }
    }
    return nil
  }

  /// ค่าจาก SDK อาจเป็น NSNumber หรือ String
  private static func num(_ v: Any?) -> Double? {
    if let n = v as? NSNumber { return n.doubleValue }
    if let s = v as? String { return Double(s.trimmingCharacters(in: .whitespaces)) }
    return nil
  }

  private static func average(_ v: Any?) -> Double? {
    guard let arr = v as? [Any] else { return nil }
    let xs = arr.compactMap(num).filter { $0 > 0 }
    return xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count)
  }

  private func readSteps(_ result: @escaping FlutterResult) {
    let stature = ble.peripheralModel?.deviceStature ?? 175
    VPDataBaseOperation.veepooSDKGetStepData(
      withDate: dayString(daysAgo: 0), andTableID: tableID, changeUserStature: stature
    ) { [weak self] dict in
      let d = dict ?? [:]
      self?.reply(result, [
        "steps": Int(Self.num(d["Step"]) ?? 0),
        "dist": Self.num(d["Dis"]) ?? 0,
        "kcal": Self.num(d["Cal"]) ?? 0,
      ])
    }
  }

  private func readSleep(days: Int, _ result: @escaping FlutterResult) {
    var out: [[String: Any?]] = []
    let accurate = (ble.peripheralModel?.sleepType ?? 0) == 1
    for i in 0..<max(days, 1) {
      let date = dayString(daysAgo: i)
      if accurate {
        // รุ่นที่รองรับการนอนแบบแม่นยำ (sleepType == 1) ใช้ VPAccurateSleepModel
        for m in VPDataBaseOperation.veepooSDKGetAccurateSleepData(withDate: date, andTableID: tableID) ?? [] {
          out.append([
            "date": date,
            "start": Self.millis(m.sleepTime),
            "end": Self.millis(m.wakeTime),
            "total": Int(Self.num(m.sleepDuration) ?? 0),
            "deep": Int(Self.num(m.deepDuration) ?? 0),
            "light": Int(Self.num(m.lightDuration) ?? 0),
            "wake": Int(Self.num(m.getUpTimes) ?? 0),
            "quality": Int(Self.num(m.sleepQuality) ?? 0),
          ])
        }
      } else {
        // โครงสร้างตามคอมเมนต์ใน VPDataBaseOperation.h — DEEP_HOUR/LIGHT_HOUR หน่วยเป็นชั่วโมง
        for case let s as [String: Any] in VPDataBaseOperation.veepooSDKGetSleepData(withDate: date, andTableID: tableID) ?? [] {
          let deep = Int(((Self.num(s["DEEP_HOUR"]) ?? 0) * 60).rounded())
          let light = Int(((Self.num(s["LIGHT_HOUR"]) ?? 0) * 60).rounded())
          let start = Self.millis(s["SLEEP_TIME"] as? String)
          let end = Self.millis(s["WAKE_TIME"] as? String)
          var total = deep + light
          if let start, let end, end > start { total = max(total, Int((end - start) / 60000)) }
          out.append([
            "date": date,
            "start": start,
            "end": end,
            "total": total,
            "deep": deep,
            "light": light,
            "wake": Int(Self.num(s["WakeUpTime"]) ?? 0),
            "quality": Int(Self.num(s["SLEEP_LEVEL"]) ?? 0),
          ])
        }
      }
    }
    result(out.map { $0.mapValues { $0 ?? NSNull() } })
  }

  private func readOrigin(days: Int, _ result: @escaping FlutterResult) {
    var out: [[String: Any]] = []
    for i in 0..<max(days, 1) {
      let date = dayString(daysAgo: i)
      // { "10:40": { heartValue, systolic, diastolic, stepValue, stress, ppgs, ecgs, ... } }
      let original = VPDataBaseOperation.veepooSDKGetOriginalData(withDate: date, andTableID: tableID) ?? [:]
      for (key, value) in original {
        guard let time = key as? String, let v = value as? [String: Any],
              let ts = Self.millis("\(date) \(time)") else { continue }
        var hr = Self.num(v["heartValue"]) ?? 0
        if hr <= 0 { hr = Self.average(v["ppgs"]) ?? Self.average(v["ecgs"]) ?? 0 }
        out.append([
          "ts": ts,
          "hr": hr,
          "sys": Self.num(v["systolic"]) ?? 0,
          "dia": Self.num(v["diastolic"]) ?? 0,
          "stress": Self.num(v["stress"]) ?? 0,
          "steps": Self.num(v["stepValue"]) ?? 0,
        ])
      }
      // SpO2 (เฉพาะรุ่นที่รองรับ) — ค่าทุกนาที key "Time" / "OxygenValue"
      for case let o as [String: Any] in VPDataBaseOperation.veepooSDKGetDeviceOxygenData(withDate: date, andTableID: tableID) ?? [] {
        guard let time = o["Time"] as? String, let spo2 = Self.num(o["OxygenValue"]), spo2 > 0 else { continue }
        let stamp = time.contains("-") || time.contains("/") ? time : "\(date) \(time)"
        guard let ts = Self.millis(stamp) else { continue }
        out.append(["ts": ts, "spo2": spo2])
      }
    }
    result(out)
  }

  // MARK: - live measurement

  private func measureEvent(_ type: String, value: Double? = nil, value2: Double? = nil,
                            progress: Int? = nil, done: Bool = false, error: String? = nil) {
    emit("measure", ["type": type, "value": value, "value2": value2, "progress": progress, "done": done, "error": error])
  }

  private func startMeasure(_ type: String, _ result: @escaping FlutterResult) {
    switch type {
    case "hr":
      // VPTestHeartState: 0 start, 1 testing, 2 not wear, 3 busy, 4 over
      manage.veepooSDKTestHeartStart(true) { [weak self] state, value in
        switch state.rawValue {
        case 1 where value > 0: self?.measureEvent(type, value: Double(value))
        case 2: self?.measureEvent(type, done: true, error: "STATE_HEART_WEAR_ERROR")
        case 3: self?.measureEvent(type, done: true, error: "STATE_HEART_BUSY")
        default: break
        }
      }
    case "spo2":
      // VPTestOxygenState: 1 testing, 2 not wear, 3 busy, 5 no function, 8 invalid
      manage.veepooSDKTestOxygenStart(true) { [weak self] state, value in
        switch state.rawValue {
        case 1 where value > 0: self?.measureEvent(type, value: Double(value))
        case 2: self?.measureEvent(type, done: true, error: "WEAR")
        case 3: self?.measureEvent(type, done: true, error: "BUSY")
        case 5, 8: self?.measureEvent(type, done: true, error: "NO_FUNCTION")
        default: break
        }
      }
    case "bp":
      // VPTestBloodState: 0 testing, 1 busy, 2 fail, 3 interrupt, 4 complete, 5 no function
      manage.veepooSDKTestBloodStart(true, testMode: 0) { [weak self] state, progress, high, low in
        switch state.rawValue {
        case 0: self?.measureEvent(type, progress: Int(progress))
        case 4: self?.measureEvent(type, value: Double(high), value2: Double(low), progress: 100, done: true)
        case 1: self?.measureEvent(type, done: true, error: "BUSY")
        case 2: self?.measureEvent(type, done: true, error: "TEST_FAIL")
        case 5: self?.measureEvent(type, done: true, error: "NO_FUNCTION")
        default: break
        }
      }
    case "temp":
      // VPTemperatureTestState: 0 unsupported, 1 open, 2 close, 9 not wear — tempValue เป็น 10 เท่าของ °C
      manage.veepooSDK_temperatureTestStart(true) { [weak self] state, _, progress, tempValue, _ in
        switch state.rawValue {
        case 0: self?.measureEvent(type, done: true, error: "NO_FUNCTION")
        case 9: self?.measureEvent(type, done: true, error: "WEAR")
        default:
          let done = progress >= 100 && tempValue > 0
          self?.measureEvent(type, value: done ? Double(tempValue) / 10 : nil, progress: progress, done: done)
        }
      }
    case "hrv":
      // VPTestHRVState: 0 testing, 1 already started, 2 low power, 3 busy, 4 not wear
      manage.veepooSDK_HRVTest(true) { [weak self] con, ack, hrvValue in
        switch ack.rawValue {
        case 0 where con == 1 && hrvValue > 0: self?.measureEvent(type, value: Double(hrvValue), done: true)
        case 2: self?.measureEvent(type, done: true, error: "LOW_BATTERY")
        case 1, 3: self?.measureEvent(type, done: true, error: "BUSY")
        case 4: self?.measureEvent(type, done: true, error: "WEAR")
        default: break
        }
      }
    case "stress":
      // VPDeviceStressTestState: 0 no function, 1 busy, 2 over, 3 low power, 4 not wear, 5 complete
      manage.veepooSDK_stressTestStart(true) { [weak self] state, progress, stress in
        switch state.rawValue {
        case 5: self?.measureEvent(type, value: Double(stress), progress: 100, done: true)
        case 0: self?.measureEvent(type, done: true, error: "NO_FUNCTION")
        case 1: self?.measureEvent(type, done: true, error: "BUSY")
        case 3: self?.measureEvent(type, done: true, error: "LOW_BATTERY")
        case 4: self?.measureEvent(type, done: true, error: "WEAR")
        default: self?.measureEvent(type, progress: progress)
        }
      }
    default:
      result(FlutterError(code: "UNSUPPORTED", message: "measure \(type)", details: nil))
      return
    }
    result(nil)
  }

  private func stopMeasure(_ type: String) {
    switch type {
    case "hr": manage.veepooSDKTestHeartStart(false, testResult: nil)
    case "spo2": manage.veepooSDKTestOxygenStart(false, testResult: nil)
    case "bp": manage.veepooSDKTestBloodStart(false, testMode: 0, testResult: nil)
    case "temp": manage.veepooSDK_temperatureTestStart(false, result: nil)
    case "hrv": manage.veepooSDK_HRVTest(false, callBack: nil)
    case "stress": manage.veepooSDK_stressTestStart(false, result: nil)
    default: break
    }
  }
}
