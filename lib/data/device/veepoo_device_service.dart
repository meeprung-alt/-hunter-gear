import 'dart:async';

import 'package:flutter/services.dart';

import '../models/health_models.dart';
import 'device_service.dart';

/// เชื่อมนาฬิกา HBand/Veepoo จริงผ่าน platform channel (ดู VeepooBridge.kt)
class VeepooDeviceService implements DeviceService {
  VeepooDeviceService() {
    _sub = _events.receiveBroadcastStream().listen(_onEvent, onError: (Object _) {});
  }

  static const _method = MethodChannel('hunter/veepoo');
  static const _events = EventChannel('hunter/veepoo/events');

  late final StreamSubscription<dynamic> _sub;
  final _conn = StreamController<DeviceConnection>.broadcast();
  final _scan = StreamController<ScannedDevice>.broadcast();
  final _measure = StreamController<LiveReading>.broadcast();
  final _progress = StreamController<double>.broadcast();
  final _logs = StreamController<String>.broadcast();
  DeviceConnection _current = const DeviceConnection();

  @override
  Stream<DeviceConnection> get connection => _conn.stream;

  @override
  DeviceConnection get current => _current;

  void _onEvent(dynamic raw) {
    if (raw is! Map) return;
    switch (raw['event']) {
      case 'scan':
        _scan.add(ScannedDevice.fromMap(raw));
      case 'connection':
        final phase = switch (raw['phase']) {
          'connecting' => ConnectionPhase.connecting,
          'verifying' => ConnectionPhase.verifying,
          'connected' => ConnectionPhase.connected,
          'failed' => ConnectionPhase.failed,
          _ => ConnectionPhase.disconnected,
        };
        _current = DeviceConnection(
          phase: phase,
          mac: raw['mac'] as String?,
          name: raw['name'] as String?,
          message: raw['message'] as String?,
          firmware: raw['firmware'] as String? ?? _current.firmware,
        );
        _conn.add(_current);
      case 'measure':
        _measure.add(LiveReading.fromMap(raw));
      case 'log':
        _logs.add(raw['msg'] as String? ?? '');
      case 'progress':
        _progress.add((raw['value'] as num).toDouble());
    }
  }

  @override
  Stream<String> get logs => _logs.stream;

  @override
  Future<Map<String, Object?>> diagnostics() async =>
      await _method.invokeMapMethod<String, Object?>('diagnostics') ?? const {};

  @override
  Future<Map<String, Object?>> capabilities() async =>
      await _method.invokeMapMethod<String, Object?>('capabilities') ?? const {};

  @override
  Future<bool> setBandToggle(String name, bool on) async {
    try {
      return await _method.invokeMethod<bool>('setBandToggle', {'name': name, 'on': on}) ?? false;
    } on PlatformException catch (e) {
      throw DeviceException(e.message ?? e.code);
    }
  }

  @override
  Future<bool> vibrate({int seconds = 5}) async {
    try {
      return await _method.invokeMethod<bool>('vibrate', {'seconds': seconds}).timeout(const Duration(seconds: 8)) ??
          false;
    } on PlatformException catch (e) {
      throw DeviceException(e.message ?? e.code);
    }
  }

  @override
  Future<bool> setWakeAlarm(int hour, int minute, {required bool enabled}) async {
    try {
      return await _method
              .invokeMethod<bool>('setWakeAlarm', {'hour': hour, 'minute': minute, 'enabled': enabled})
              .timeout(const Duration(seconds: 20)) ??
          false;
    } on PlatformException catch (e) {
      throw DeviceException(e.message ?? e.code);
    }
  }

  @override
  Future<bool> requestEnableBluetooth() async => await _method.invokeMethod<bool>('requestEnableBluetooth') ?? false;

  @override
  Stream<List<ScannedDevice>> scan({Duration timeout = const Duration(seconds: 12)}) {
    final found = <String, ScannedDevice>{};
    late StreamController<List<ScannedDevice>> out;
    StreamSubscription<ScannedDevice>? sub;
    Timer? timer;
    Future<void> finish() async {
      timer?.cancel();
      await sub?.cancel();
      await stopScan();
      if (!out.isClosed) await out.close();
    }

    out = StreamController<List<ScannedDevice>>(
      onListen: () async {
        sub = _scan.stream.listen((d) {
          found[d.mac] = d;
          final list = found.values.toList()..sort((a, b) => b.rssi.compareTo(a.rssi));
          out.add(list);
        });
        timer = Timer(timeout, finish);
        try {
          await _method.invokeMethod<void>('startScan');
        } on PlatformException catch (e) {
          out.addError(e.message ?? 'scan failed');
          await finish();
        }
      },
      onCancel: finish,
    );
    return out.stream;
  }

  @override
  Future<void> stopScan() => _method.invokeMethod<void>('stopScan');

  @override
  Future<void> connect(ScannedDevice device, {String password = '0000'}) async {
    try {
      await _method.invokeMethod<bool>('connect', {
        'mac': device.mac,
        'name': device.name,
        'password': password,
        'is24h': true,
      });
    } on PlatformException catch (e) {
      throw DeviceException(e.message ?? e.code);
    }
  }

  @override
  Future<void> disconnect() async {
    await _method.invokeMethod<bool>('disconnect');
    _current = const DeviceConnection();
    _conn.add(_current);
  }

  @override
  Future<int?> readBattery() => _method.invokeMethod<int>('readBattery');

  @override
  Future<void> syncProfile(UserProfile p) => _method.invokeMethod<String>('syncPersonInfo', {
    'male': p.sex == Sex.male,
    'height': p.heightCm,
    'weight': p.weightKg,
    'age': p.age,
    'stepGoal': p.stepGoal,
  });

  @override
  Future<SyncBundle> syncHistory({int days = 3, void Function(double progress)? onProgress}) async {
    final progressSub = _progress.stream.listen((v) => onProgress?.call((v / 100).clamp(0, 1)));
    try {
      // iOS: ให้ SDK ดึงข้อมูลจากสายรัดเข้าฐานข้อมูลภายในก่อน (Android ไม่ต้องทำ — ตอบกลับทันที)
      await _method
          .invokeMethod<void>('prepareSync', {'days': days})
          .timeout(Duration(seconds: 60 + days * 40), onTimeout: () {});
      // กันค้าง: ถ้านาฬิกาไม่ส่ง callback "complete" กลับมา ให้ตัดตามเวลา
      final steps = await _method
          .invokeMapMethod<String, Object?>('readSteps')
          .timeout(const Duration(seconds: 15), onTimeout: () => null);
      final sleepRaw = await _method
          .invokeListMethod<Map<Object?, Object?>>('readSleep', {'days': days})
          .timeout(const Duration(seconds: 60), onTimeout: () => null);
      final originRaw = await _method
          .invokeListMethod<Map<Object?, Object?>>('readOrigin', {'days': days})
          .timeout(Duration(seconds: 60 + days * 40), onTimeout: () => null);
      return VeepooMapper.toBundle(
        today: DateTime.now(),
        steps: steps,
        sleep: sleepRaw ?? const [],
        origin: originRaw ?? const [],
      );
    } finally {
      await progressSub.cancel();
    }
  }

  @override
  Stream<LiveReading> measure(MetricType type) async* {
    await _method.invokeMethod<void>('startMeasure', {'type': type.key});
    yield* _measure.stream.where((r) => r.type == type);
  }

  @override
  Future<void> stopMeasure(MetricType type) => _method.invokeMethod<void>('stopMeasure', {'type': type.key});

  @override
  void dispose() {
    _sub.cancel();
    _conn.close();
    _scan.close();
    _measure.close();
    _progress.close();
    _logs.close();
  }
}

class DeviceException implements Exception {
  DeviceException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// แปลงข้อมูลดิบจาก channel เป็น model ของแอป (แยกไว้เพื่อให้ unit test ได้)
class VeepooMapper {
  static SyncBundle toBundle({
    required DateTime today,
    Map<String, Object?>? steps,
    List<Map<Object?, Object?>> sleep = const [],
    List<Map<Object?, Object?>> origin = const [],
  }) {
    final samples = <HealthSample>[];
    for (final o in origin) {
      final ts = (o['ts'] as num?)?.toInt();
      if (ts == null) continue;
      final t = DateTime.fromMillisecondsSinceEpoch(ts);
      double? n(String k) => (o[k] as num?)?.toDouble();

      final hr = n('hr');
      if (hr != null && hr >= 30 && hr <= 220) {
        samples.add(HealthSample(type: MetricType.heartRate, time: t, value: hr.roundToDouble()));
      }
      final sys = n('sys'), dia = n('dia');
      if (sys != null && dia != null && sys >= 60 && dia >= 30 && sys > dia) {
        samples.add(HealthSample(type: MetricType.bloodPressure, time: t, value: sys, value2: dia));
      }
      final spo2 = n('spo2');
      if (spo2 != null && spo2 >= 70 && spo2 <= 100) {
        samples.add(HealthSample(type: MetricType.spo2, time: t, value: spo2.roundToDouble()));
      }
      final stress = n('stress');
      if (stress != null && stress > 0 && stress <= 100) {
        samples.add(HealthSample(type: MetricType.stress, time: t, value: stress));
      }
      final glucose = n('glucose');
      if (glucose != null && glucose >= 2 && glucose <= 30) {
        samples.add(HealthSample(type: MetricType.glucose, time: t, value: double.parse(glucose.toStringAsFixed(2))));
      }
      final met = n('met');
      if (met != null && met > 0 && met <= 25) {
        samples.add(HealthSample(type: MetricType.met, time: t, value: double.parse(met.toStringAsFixed(1))));
      }
      final resp = n('resp');
      if (resp != null && resp >= 5 && resp <= 60) {
        samples.add(HealthSample(type: MetricType.respiration, time: t, value: resp.roundToDouble()));
      }
      final hrv = n('hrv');
      if (hrv != null && hrv > 0 && hrv <= 250) {
        samples.add(HealthSample(type: MetricType.hrv, time: t, value: hrv));
      }
      final temp = n('temp');
      if (temp != null && temp >= 34 && temp <= 42) {
        samples.add(HealthSample(type: MetricType.temperature, time: t, value: temp));
      }
    }

    final sessions = <SleepSession>[];
    for (final s in sleep) {
      final date = DateTime.tryParse(s['date'] as String? ?? '');
      final total = (s['total'] as num?)?.toInt() ?? 0;
      if (date == null || total <= 0) continue;
      DateTime? ms(String k) {
        final v = (s[k] as num?)?.toInt();
        return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
      }

      sessions.add(
        SleepSession(
          date: dateOnly(date),
          start: ms('start'),
          end: ms('end'),
          totalMinutes: total,
          deepMinutes: (s['deep'] as num?)?.toInt() ?? 0,
          lightMinutes: (s['light'] as num?)?.toInt() ?? 0,
          wakeCount: (s['wake'] as num?)?.toInt() ?? 0,
          quality: (s['quality'] as num?)?.toInt() ?? 0,
          line: (s['line'] as String?)?.trim().isEmpty == true ? null : s['line'] as String?,
          precise: s['precise'] == true,
          unitMinutes: s['precise'] == true ? (((s['unitSec'] as num?)?.toInt() ?? 60) / 60).round().clamp(1, 10) : 5,
          scores: {
            for (final k in const [
              'deepScore',
              'getUpScore',
              'efficiencyScore',
              'fallAsleepScore',
              'durationScore',
              'insomniaScore',
            ])
              if ((s[k] as num?) != null && (s[k] as num) > 0) k.replaceAll('Score', ''): (s[k] as num).toInt(),
          },
          firstDeepMinutes: (s['firstDeep'] as num?)?.toInt(),
          wakeDurationMinutes: (s['getUpDuration'] as num?)?.toInt(),
          insomniaMinutes: (s['insomniaDuration'] as num?)?.toInt(),
        ),
      );
    }
    // นาฬิกาอาจแบ่งการนอนคืนเดียวเป็นหลายช่วง — รวมตามวัน
    final merged = <String, SleepSession>{};
    for (final s in sessions) {
      final k = dayKey(s.date);
      final prev = merged[k];
      // ช่วงที่ยาวที่สุดคือการนอนหลักของคืนนั้น — ใช้กราฟ/คะแนนของช่วงนั้น แต่รวมเวลานอนทุกช่วง
      final main = prev == null || s.totalMinutes >= prev.totalMinutes ? s : prev;
      merged[k] = prev == null
          ? s
          : SleepSession(
              date: s.date,
              start: _min(prev.start, s.start),
              end: _max(prev.end, s.end),
              totalMinutes: prev.totalMinutes + s.totalMinutes,
              deepMinutes: prev.deepMinutes + s.deepMinutes,
              lightMinutes: prev.lightMinutes + s.lightMinutes,
              wakeCount: prev.wakeCount + s.wakeCount,
              quality: s.quality > prev.quality ? s.quality : prev.quality,
              line: main.line,
              precise: main.precise,
              unitMinutes: main.unitMinutes,
              scores: main.scores,
              firstDeepMinutes: main.firstDeepMinutes,
              wakeDurationMinutes: (prev.wakeDurationMinutes ?? 0) + (s.wakeDurationMinutes ?? 0),
              insomniaMinutes: main.insomniaMinutes,
            );
    }

    // ก้าววันนี้มาจาก readSteps; ก้าววันก่อนรวมจาก origin data
    final activity = <String, DailyActivity>{};
    final stepByDay = <String, int>{};
    for (final o in origin) {
      final ts = (o['ts'] as num?)?.toInt();
      final st = (o['steps'] as num?)?.toInt() ?? 0;
      if (ts == null || st <= 0) continue;
      final k = dayKey(DateTime.fromMillisecondsSinceEpoch(ts));
      stepByDay[k] = (stepByDay[k] ?? 0) + st;
    }
    stepByDay.forEach((k, v) => activity[k] = DailyActivity(date: DateTime.parse(k), steps: v));
    if (steps != null) {
      activity[dayKey(today)] = DailyActivity(
        date: dateOnly(today),
        steps: (steps['steps'] as num?)?.toInt() ?? 0,
        distanceKm: (steps['dist'] as num?)?.toDouble() ?? 0,
        kcal: (steps['kcal'] as num?)?.toDouble() ?? 0,
      );
    }

    return SyncBundle(samples: samples, sleep: merged.values.toList(), activity: activity.values.toList());
  }

  static DateTime? _min(DateTime? a, DateTime? b) => a == null ? b : (b == null ? a : (a.isBefore(b) ? a : b));
  static DateTime? _max(DateTime? a, DateTime? b) => a == null ? b : (b == null ? a : (a.isAfter(b) ? a : b));
}
