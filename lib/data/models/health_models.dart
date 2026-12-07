import 'dart:convert';

import 'package:material_ui/material_ui.dart';

/// ชนิดค่าสุขภาพที่แอปรองรับ
enum MetricType {
  heartRate('hr', 'อัตราการเต้นหัวใจ', 'bpm', Icons.favorite_rounded),
  spo2('spo2', 'ออกซิเจนในเลือด', '%', Icons.water_drop_rounded),
  bloodPressure('bp', 'ความดันโลหิต', 'mmHg', Icons.speed_rounded),
  steps('steps', 'ก้าวเดิน', 'ก้าว', Icons.directions_walk_rounded),
  sleep('sleep', 'การนอน', 'ชม.', Icons.bedtime_rounded),
  temperature('temp', 'อุณหภูมิ', '°C', Icons.thermostat_rounded),
  hrv('hrv', 'HRV', 'ms', Icons.monitor_heart_rounded),
  stress('stress', 'ความเครียด', '', Icons.self_improvement_rounded),
  glucose('glucose', 'น้ำตาลในเลือด', 'mmol/L', Icons.bloodtype_rounded),
  met('met', 'MET', 'MET', Icons.bolt_rounded),
  respiration('resp', 'อัตราการหายใจ', 'ครั้ง/นาที', Icons.air_rounded);

  const MetricType(this.key, this.label, this.unit, this.icon);
  final String key;
  final String label;
  final String unit;
  final IconData icon;

  static MetricType fromKey(String key) => MetricType.values.firstWhere((m) => m.key == key);

  /// ค่าที่วัดสดได้จากนาฬิกา
  bool get measurable => switch (this) {
    heartRate || spo2 || bloodPressure || temperature || hrv || stress => true,
    steps || sleep || glucose || met || respiration => false,
  };
}

/// จุดข้อมูลหนึ่งจุด เช่น HR 72 ตอน 10:05 (ความดันใช้ value=ตัวบน, value2=ตัวล่าง)
class HealthSample {
  const HealthSample({required this.type, required this.time, required this.value, this.value2});

  final MetricType type;
  final DateTime time;
  final double value;
  final double? value2;

  Map<String, Object?> toRow() => {'type': type.key, 'ts': time.millisecondsSinceEpoch, 'v': value, 'v2': value2};

  factory HealthSample.fromRow(Map<String, Object?> r) => HealthSample(
    type: MetricType.fromKey(r['type'] as String),
    time: DateTime.fromMillisecondsSinceEpoch(r['ts'] as int),
    value: (r['v'] as num).toDouble(),
    value2: (r['v2'] as num?)?.toDouble(),
  );
}

/// การนอนหนึ่งคืน (นับตามวันที่ตื่น)
/// ช่วงการนอนแต่ละแบบ (เรียงจากตื่นลงไปลึกที่สุด — ใช้เป็นแถวในกราฟ hypnogram)
enum SleepStage { awake, rem, light, deep }

class SleepSession {
  const SleepSession({
    required this.date,
    required this.totalMinutes,
    required this.deepMinutes,
    required this.lightMinutes,
    this.start,
    this.end,
    this.wakeCount = 0,
    this.quality = 0,
    this.line,
    this.precise = false,
    this.unitMinutes = 5,
    this.scores = const {},
    this.firstDeepMinutes,
    this.wakeDurationMinutes,
    this.insomniaMinutes,
  });

  final DateTime date;
  final DateTime? start;
  final DateTime? end;
  final int totalMinutes;
  final int deepMinutes;
  final int lightMinutes;
  final int wakeCount;

  /// คะแนนคุณภาพจากนาฬิกา (0–5 สำหรับ Veepoo)
  final int quality;

  /// กราฟการนอนจากสายรัด (ดู [stageAt]) — null ถ้าสายรัดไม่ส่งมา
  final String? line;

  /// true = การนอนแบบละเอียด (มี REM, 1 จุด = 1 นาที)
  final bool precise;

  /// 1 จุดในกราฟ = กี่นาที (ปกติ 5, ละเอียด 1)
  final int unitMinutes;

  /// คะแนนย่อยจากสายรัด (เฉพาะแบบละเอียด): deep, getUp, efficiency, fallAsleep, duration, insomnia
  final Map<String, int> scores;

  /// นาทีตั้งแต่เริ่มนอนจนเข้าสู่หลับลึกครั้งแรก
  final int? firstDeepMinutes;

  /// เวลาตื่นกลางดึกรวม (นาที)
  final int? wakeDurationMinutes;
  final int? insomniaMinutes;

  double get hours => totalMinutes / 60.0;
  int get awakeMinutes => (totalMinutes - deepMinutes - lightMinutes).clamp(0, totalMinutes);

  /// แปลงตัวอักษรในกราฟเป็นช่วงการนอน
  /// ปกติ: 0 ตื้น, 1 ลึก, 2 ตื่น · ละเอียด: 0 ลึก, 1 ตื้น, 2 REM, 3 นอนไม่หลับ(นับเป็นตื่น), 4 ตื่น
  SleepStage? stageAt(int index) {
    final l = line;
    if (l == null || index < 0 || index >= l.length) return null;
    final c = l.codeUnitAt(index) - 48;
    if (precise) {
      return switch (c) {
        0 => SleepStage.deep,
        1 => SleepStage.light,
        2 => SleepStage.rem,
        3 || 4 => SleepStage.awake,
        _ => null,
      };
    }
    return switch (c) {
      0 => SleepStage.light,
      1 => SleepStage.deep,
      2 => SleepStage.awake,
      _ => null,
    };
  }

  Map<String, Object?> toRow() => {
    'date': dayKey(date),
    'start': start?.millisecondsSinceEpoch,
    'end': end?.millisecondsSinceEpoch,
    'total': totalMinutes,
    'deep': deepMinutes,
    'light': lightMinutes,
    'wake': wakeCount,
    'quality': quality,
    'line': line,
    'precise': precise ? 1 : 0,
    'unit': unitMinutes,
    'extra': jsonEncode({
      'scores': scores,
      'firstDeep': firstDeepMinutes,
      'wakeDuration': wakeDurationMinutes,
      'insomnia': insomniaMinutes,
    }),
  };

  factory SleepSession.fromRow(Map<String, Object?> r) {
    final extra = r['extra'] == null
        ? const <String, Object?>{}
        : jsonDecode(r['extra'] as String) as Map<String, Object?>;
    return SleepSession(
      date: DateTime.parse(r['date'] as String),
      start: r['start'] == null ? null : DateTime.fromMillisecondsSinceEpoch(r['start'] as int),
      end: r['end'] == null ? null : DateTime.fromMillisecondsSinceEpoch(r['end'] as int),
      totalMinutes: r['total'] as int,
      deepMinutes: r['deep'] as int,
      lightMinutes: r['light'] as int,
      wakeCount: r['wake'] as int,
      quality: r['quality'] as int,
      line: r['line'] as String?,
      precise: (r['precise'] as int? ?? 0) == 1,
      unitMinutes: r['unit'] as int? ?? 5,
      scores: {
        for (final e in ((extra['scores'] as Map?) ?? const {}).entries) e.key as String: (e.value as num).toInt(),
      },
      firstDeepMinutes: (extra['firstDeep'] as num?)?.toInt(),
      wakeDurationMinutes: (extra['wakeDuration'] as num?)?.toInt(),
      insomniaMinutes: (extra['insomnia'] as num?)?.toInt(),
    );
  }
}

/// ก้าวเดินรวมรายวัน
class DailyActivity {
  const DailyActivity({required this.date, required this.steps, this.distanceKm = 0, this.kcal = 0});

  final DateTime date;
  final int steps;
  final double distanceKm;
  final double kcal;

  Map<String, Object?> toRow() => {'date': dayKey(date), 'steps': steps, 'dist': distanceKm, 'kcal': kcal};

  factory DailyActivity.fromRow(Map<String, Object?> r) => DailyActivity(
    date: DateTime.parse(r['date'] as String),
    steps: r['steps'] as int,
    distanceKm: (r['dist'] as num).toDouble(),
    kcal: (r['kcal'] as num).toDouble(),
  );
}

enum Sex { male, female }

class UserProfile {
  const UserProfile({
    this.name = '',
    this.sex = Sex.male,
    this.age = 30,
    this.heightCm = 170,
    this.weightKg = 65,
    this.stepGoal = 10000,
    this.sleepGoalHours = 8,
  });

  final String name;
  final Sex sex;
  final int age;
  final int heightCm;
  final int weightKg;
  final int stepGoal;
  final double sleepGoalHours;

  double get bmi => weightKg / ((heightCm / 100) * (heightCm / 100));

  UserProfile copyWith({
    String? name,
    Sex? sex,
    int? age,
    int? heightCm,
    int? weightKg,
    int? stepGoal,
    double? sleepGoalHours,
  }) => UserProfile(
    name: name ?? this.name,
    sex: sex ?? this.sex,
    age: age ?? this.age,
    heightCm: heightCm ?? this.heightCm,
    weightKg: weightKg ?? this.weightKg,
    stepGoal: stepGoal ?? this.stepGoal,
    sleepGoalHours: sleepGoalHours ?? this.sleepGoalHours,
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'sex': sex.name,
    'age': age,
    'heightCm': heightCm,
    'weightKg': weightKg,
    'stepGoal': stepGoal,
    'sleepGoalHours': sleepGoalHours,
  };

  factory UserProfile.fromJson(Map<String, Object?> j) => UserProfile(
    name: j['name'] as String? ?? '',
    sex: Sex.values.byName(j['sex'] as String? ?? 'male'),
    age: j['age'] as int? ?? 30,
    heightCm: j['heightCm'] as int? ?? 170,
    weightKg: j['weightKg'] as int? ?? 65,
    stepGoal: j['stepGoal'] as int? ?? 10000,
    sleepGoalHours: (j['sleepGoalHours'] as num?)?.toDouble() ?? 8,
  );
}

/// ข้อมูลที่ sync มาจากนาฬิกาในหนึ่งรอบ
class SyncBundle {
  const SyncBundle({this.samples = const [], this.sleep = const [], this.activity = const []});

  final List<HealthSample> samples;
  final List<SleepSession> sleep;
  final List<DailyActivity> activity;
}

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
