import 'dart:async';
import 'dart:math';

import '../models/health_models.dart';
import 'device_service.dart';

/// อุปกรณ์จำลอง — ใช้ดู UI และทดสอบ AI ได้โดยไม่ต้องมีนาฬิกา
class MockDeviceService implements DeviceService {
  MockDeviceService({int seed = 42}) : _rnd = Random(seed);

  final Random _rnd;
  final _conn = StreamController<DeviceConnection>.broadcast();
  final _logs = StreamController<String>.broadcast();
  void _log(String m) => _logs.add('[จำลอง] $m');
  DeviceConnection _current = const DeviceConnection();
  final Map<MetricType, StreamController<LiveReading>> _measures = {};

  @override
  Stream<DeviceConnection> get connection => _conn.stream;

  @override
  DeviceConnection get current => _current;

  void _emit(DeviceConnection c) {
    _current = c;
    _conn.add(c);
  }

  @override
  Stream<String> get logs => _logs.stream;

  @override
  Future<Map<String, Object?>> diagnostics() async => {
    'android': 'จำลอง',
    'model': 'Mock device',
    'hasBluetooth': true,
    'bluetoothOn': true,
    'locationOn': true,
    'locationRequired': false,
    'connected': _current.isConnected,
    'watchDay': 30,
  };

  @override
  Future<bool> requestEnableBluetooth() async => true;

  final _toggles = <String, bool>{'ppg': true, 'autoHrv': false, 'autoTemperatureDetect': false, 'stressDetect': false};

  @override
  Future<Map<String, Object?>> capabilities() async => {
    'support.precisionSleep': 'SUPPORT',
    for (final e in _toggles.entries) 'setting.${e.key}': e.value ? 'SUPPORT_OPEN' : 'SUPPORT_CLOSE',
  };

  @override
  Future<bool> setBandToggle(String name, bool on) async {
    _toggles[name[0].toLowerCase() + name.substring(1)] = on;
    _log('ตั้งค่าสายรัด: $name → ${on ? 'เปิด' : 'ปิด'}');
    return true;
  }

  @override
  Future<bool> vibrate({int seconds = 5}) async {
    _log('สั่นสายรัด $seconds วินาที');
    return true;
  }

  @override
  Future<bool> setWakeAlarm(int hour, int minute, {required bool enabled}) async {
    _log('ปลุกในสายรัด: ${enabled ? '$hour:${minute.toString().padLeft(2, '0')} ทุกวัน' : 'ปิด'}');
    return true;
  }

  @override
  Stream<List<ScannedDevice>> scan({Duration timeout = const Duration(seconds: 12)}) async* {
    const all = [
      ScannedDevice(name: 'Hunter Band Pro', mac: 'D4:3A:2C:11:7E:01', rssi: -48),
      ScannedDevice(name: 'Veepoo ET492', mac: 'C1:55:9A:0B:42:9F', rssi: -67),
      ScannedDevice(name: 'HBand V19', mac: 'E8:12:44:AB:C0:33', rssi: -81),
    ];
    final found = <ScannedDevice>[];
    _log('เริ่มค้นหาสายรัด…');
    for (final d in all) {
      _log('พบ ${d.name} (${d.mac}) rssi=${d.rssi}');
      await Future<void>.delayed(const Duration(milliseconds: 700));
      found.add(d);
      yield List.of(found);
    }
  }

  @override
  Future<void> stopScan() async {}

  @override
  Future<void> connect(ScannedDevice device, {String password = '0000'}) async {
    _log('กำลังเชื่อมต่อ ${device.name}…');
    _emit(DeviceConnection(phase: ConnectionPhase.connecting, mac: device.mac, name: device.name));
    await Future<void>.delayed(const Duration(milliseconds: 900));
    _emit(DeviceConnection(phase: ConnectionPhase.verifying, mac: device.mac, name: device.name));
    await Future<void>.delayed(const Duration(milliseconds: 700));
    _log('ผลยืนยันรหัส: CHECK_SUCCESS');
    _emit(DeviceConnection(phase: ConnectionPhase.connected, mac: device.mac, name: device.name, firmware: 'mock-1.0'));
  }

  @override
  Future<void> disconnect() async => _emit(const DeviceConnection());

  @override
  Future<int?> readBattery() async => 78;

  @override
  Future<void> syncProfile(UserProfile profile) async {}

  @override
  Future<SyncBundle> syncHistory({int days = 3, void Function(double progress)? onProgress}) async {
    final now = DateTime.now();
    final samples = <HealthSample>[];
    final sleep = <SleepSession>[];
    final activity = <DailyActivity>[];
    // สร้างข้อมูลย้อนหลังมากกว่าที่ขอเพื่อให้กราฟรายเดือนมีอะไรแสดง
    final span = max(days, 30);
    for (var d = span - 1; d >= 0; d--) {
      final day = dateOnly(now.subtract(Duration(days: d)));
      // ความเหนื่อยล้าของวัน — ทำให้ค่าแต่ละตัวสัมพันธ์กัน
      final fatigue = sin(d / 3.0) * 0.5 + _rnd.nextDouble() * 0.5;

      final endMinute = d == 0 ? now.hour * 60 + now.minute : 24 * 60;
      for (var m = 0; m < endMinute; m += 30) {
        final t = day.add(Duration(minutes: m));
        final hour = m / 60;
        final asleep = hour < 6.5 || hour > 23;
        final baseHr = asleep ? 56 : 72 + (hour > 17 && hour < 19 ? 25 : 0);
        samples.add(
          HealthSample(type: MetricType.heartRate, time: t, value: (baseHr + fatigue * 6 + _rnd.nextInt(8)).toDouble()),
        );
        if (m % 60 == 0) {
          samples.add(
            HealthSample(type: MetricType.spo2, time: t, value: (96 + _rnd.nextInt(4) - (asleep ? 1 : 0)).toDouble()),
          );
        }
        if (m % 120 == 0 && !asleep) {
          samples.add(
            HealthSample(
              type: MetricType.bloodPressure,
              time: t,
              value: (114 + fatigue * 10 + _rnd.nextInt(8)).roundToDouble(),
              value2: (74 + fatigue * 6 + _rnd.nextInt(6)).roundToDouble(),
            ),
          );
          samples.add(
            HealthSample(
              type: MetricType.stress,
              time: t,
              value: (25 + fatigue * 40 + _rnd.nextInt(15)).roundToDouble(),
            ),
          );
          samples.add(
            HealthSample(
              type: MetricType.temperature,
              time: t,
              value: double.parse((36.3 + _rnd.nextDouble() * 0.5).toStringAsFixed(1)),
            ),
          );
        }
        if (m % 120 == 0 && !asleep) {
          samples.add(
            HealthSample(
              type: MetricType.glucose,
              time: t,
              value: double.parse((4.8 + _rnd.nextDouble() * 1.2).toStringAsFixed(2)),
            ),
          );
          samples.add(
            HealthSample(
              type: MetricType.met,
              time: t,
              value: double.parse((0.9 + _rnd.nextDouble() * (hour > 17 && hour < 19 ? 5 : 0.8)).toStringAsFixed(1)),
            ),
          );
        }
        if (m % 180 == 0) {
          samples.add(
            HealthSample(type: MetricType.hrv, time: t, value: (58 - fatigue * 18 + _rnd.nextInt(10)).roundToDouble()),
          );
        }
      }

      final total = (6.2 * 60 + (1 - fatigue) * 110 + _rnd.nextInt(30)).round();
      final line = _sleepLine(total, fatigue);
      int count(String ch) => line.split('').where((c) => c == ch).length;
      final wakeCount = RegExp('4+').allMatches(line).length;
      final start = day.subtract(Duration(minutes: 60 + _rnd.nextInt(60)));
      sleep.add(
        SleepSession(
          date: day,
          start: start,
          end: start.add(Duration(minutes: line.length)),
          totalMinutes: line.length,
          deepMinutes: count('0'),
          lightMinutes: count('1') + count('2'),
          wakeCount: wakeCount,
          quality: total > 420 ? 4 : 3,
          line: line,
          precise: true,
          unitMinutes: 1,
          firstDeepMinutes: line.indexOf('0'),
          wakeDurationMinutes: count('4'),
          scores: {'deep': (85 - fatigue * 25).round(), 'fallAsleep': 80, 'efficiency': 88},
        ),
      );

      final steps = d == 0
          ? (now.hour * 520 + _rnd.nextInt(400))
          : 5200 + (_rnd.nextInt(6000) * (1 - fatigue * 0.4)).round();
      activity.add(
        DailyActivity(
          date: day,
          steps: steps,
          distanceKm: double.parse((steps * 0.00072).toStringAsFixed(2)),
          kcal: (steps * 0.042).roundToDouble(),
        ),
      );
      onProgress?.call((span - d) / span);
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
    return SyncBundle(samples: samples, sleep: sleep, activity: activity);
  }

  /// กราฟการนอนแบบละเอียดจำลอง (1 ตัว = 1 นาที): 0 ลึก, 1 ตื้น, 2 REM, 4 ตื่น
  /// รอบละ ~90 นาที — ต้นคืนหลับลึกมาก ใกล้เช้า REM มากขึ้น (ตามรูปแบบการนอนปกติ)
  String _sleepLine(int total, double fatigue) {
    final b = StringBuffer('1' * (8 + _rnd.nextInt(10)));
    const deepByCycle = [45, 35, 18, 8, 3, 0];
    const remByCycle = [8, 14, 20, 26, 30, 30];
    var cycle = 0;
    while (b.length < total) {
      final c = cycle.clamp(0, 5);
      final deep = (deepByCycle[c] * (1.1 - fatigue * 0.5)).round() + _rnd.nextInt(6);
      b.write('1' * (12 + _rnd.nextInt(8)));
      b.write('0' * deep);
      b.write('1' * (15 + _rnd.nextInt(10)));
      b.write('2' * (remByCycle[c] + _rnd.nextInt(6)));
      if (_rnd.nextDouble() < 0.25 + fatigue * 0.3) b.write('4' * (2 + _rnd.nextInt(6)));
      cycle++;
    }
    final out = b.toString();
    return out.substring(0, min(out.length, total));
  }

  @override
  Stream<LiveReading> measure(MetricType type) {
    _measures[type]?.close();
    final ctrl = StreamController<LiveReading>();
    _measures[type] = ctrl;
    var tick = 0;
    final timer = Timer.periodic(const Duration(milliseconds: 600), (t) {
      tick++;
      final progress = (tick * 4).clamp(0, 100);
      final done = progress >= 100;
      final reading = switch (type) {
        MetricType.heartRate => LiveReading(type: type, value: 68.0 + _rnd.nextInt(10), progress: progress, done: done),
        MetricType.spo2 => LiveReading(type: type, value: 96.0 + _rnd.nextInt(3), progress: progress, done: done),
        MetricType.bloodPressure => LiveReading(
          type: type,
          value: done ? 118 : null,
          value2: done ? 77 : null,
          progress: progress,
          done: done,
        ),
        MetricType.temperature => LiveReading(type: type, value: done ? 36.6 : null, progress: progress, done: done),
        MetricType.hrv => LiveReading(type: type, value: done ? 52 : null, progress: progress, done: done),
        MetricType.stress => LiveReading(type: type, value: done ? 34 : null, progress: progress, done: done),
        MetricType.glucose => LiveReading(type: type, value: done ? 5.4 : null, progress: progress, done: done),
        _ => LiveReading(type: type, error: 'วัดค่านี้ไม่ได้', done: true),
      };
      if (!ctrl.isClosed) ctrl.add(reading);
      if (done) {
        t.cancel();
        ctrl.close();
      }
    });
    ctrl.onCancel = timer.cancel;
    return ctrl.stream;
  }

  @override
  Future<void> stopMeasure(MetricType type) async {
    await _measures.remove(type)?.close();
  }

  @override
  void dispose() {
    for (final c in _measures.values) {
      c.close();
    }
    _conn.close();
    _logs.close();
  }
}
