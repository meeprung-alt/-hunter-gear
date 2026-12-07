import '../models/health_models.dart';

class ScannedDevice {
  const ScannedDevice({required this.name, required this.mac, required this.rssi});

  final String name;
  final String mac;
  final int rssi;

  factory ScannedDevice.fromMap(Map<Object?, Object?> m) => ScannedDevice(
    name: (m['name'] as String?)?.trim().isNotEmpty == true ? m['name'] as String : 'Unknown',
    mac: m['mac'] as String,
    rssi: (m['rssi'] as num?)?.toInt() ?? -100,
  );
}

enum ConnectionPhase { disconnected, connecting, verifying, connected, failed }

class DeviceConnection {
  const DeviceConnection({this.phase = ConnectionPhase.disconnected, this.mac, this.name, this.message, this.firmware});

  final ConnectionPhase phase;
  final String? mac;
  final String? name;
  final String? message;
  final String? firmware;

  bool get isConnected => phase == ConnectionPhase.connected;
}

/// ค่าที่วัดสด ณ ขณะหนึ่ง
class LiveReading {
  const LiveReading({
    required this.type,
    this.value,
    this.value2,
    this.progress,
    this.done = false,
    this.error,
    this.status,
  });

  final MetricType type;
  final double? value;
  final double? value2;

  /// 0–100 ถ้านาฬิการายงานความคืบหน้า
  final int? progress;
  final bool done;
  final String? error;

  /// สถานะชั่วคราวระหว่างวัด: WEAR (ยังไม่แนบผิว), BUSY (สายรัดวัดอัตโนมัติอยู่), DETECTING, OK — ไม่ใช่ความล้มเหลว
  final String? status;

  factory LiveReading.fromMap(Map<Object?, Object?> m) => LiveReading(
    type: MetricType.fromKey(m['type'] as String),
    value: (m['value'] as num?)?.toDouble(),
    value2: (m['value2'] as num?)?.toDouble(),
    progress: (m['progress'] as num?)?.toInt(),
    done: m['done'] as bool? ?? false,
    error: m['error'] as String?,
    status: m['status'] as String?,
  );
}

/// สัญญาระหว่างแอปกับอุปกรณ์ — มีทั้งของจริง (Veepoo) และ mock
abstract class DeviceService {
  Stream<DeviceConnection> get connection;
  DeviceConnection get current;

  Stream<List<ScannedDevice>> scan({Duration timeout = const Duration(seconds: 12)});
  Future<void> stopScan();

  Future<void> connect(ScannedDevice device, {String password = '0000'});
  Future<void> disconnect();

  Future<int?> readBattery();
  Future<void> syncProfile(UserProfile profile);

  /// ดึงข้อมูลย้อนหลัง (ก้าว, การนอน, HR/BP/SpO2 ราย 5 นาที)
  Future<SyncBundle> syncHistory({int days = 3, void Function(double progress)? onProgress});

  /// สั่งวัดสด — stream จะส่ง LiveReading จนกว่า done หรือเรียก stopMeasure
  Stream<LiveReading> measure(MetricType type);
  Future<void> stopMeasure(MetricType type);

  /// ข้อความ log จาก SDK (ทุก callback) — แสดงในหน้า "ตรวจสอบสายรัด"
  Stream<String> get logs;

  /// สถานะเครื่อง: android, sdkInt, model, bluetoothOn, locationOn, locationRequired, connected, watchDay
  Future<Map<String, Object?>> diagnostics();

  /// เปิดหน้าขอเปิดบลูทูธของระบบ
  Future<bool> requestEnableBluetooth();

  /// ความสามารถ/การตั้งค่าที่สายรัดรายงาน เช่น {'support.ecg': 'SUPPORT', 'setting.ppg': 'SUPPORT_CLOSE'}
  Future<Map<String, Object?>> capabilities();

  /// เปิด/ปิดฟังก์ชันในสายรัด เช่น 'PPG' (การนอนแบบละเอียด), 'AutoHRV', 'AutoTemperatureDetect'
  Future<bool> setBandToggle(String name, bool on);

  /// ปลุกสำรองในตัวสายรัด (สั่นที่ข้อมือทุกวัน) — แอปจัดการแค่ปลุกตัวเดียวที่ตัวเองสร้าง
  Future<bool> setWakeAlarm(int hour, int minute, {required bool enabled});

  /// สั่นสายรัดสั้น ๆ (แจ้งเปลี่ยน HR zone ระหว่างออกกำลัง)
  Future<bool> vibrate({int seconds = 5});

  void dispose();
}
