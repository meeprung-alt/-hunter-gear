import 'dart:math';

import 'hunter_logic.dart';
import 'models/health_models.dart';

/// สรุปค่าสุขภาพของหนึ่งวัน
class DaySummary {
  const DaySummary({
    required this.date,
    this.restingHr,
    this.avgHr,
    this.maxHr,
    this.spo2,
    this.minSpo2,
    this.systolic,
    this.diastolic,
    this.hrv,
    this.stress,
    this.temperature,
    this.glucose,
    this.met,
    this.respiration,
    this.steps,
    this.kcal,
    this.sleep,
  });

  final DateTime date;
  final double? restingHr;
  final double? avgHr;
  final double? maxHr;
  final double? spo2;
  final double? minSpo2;
  final double? systolic;
  final double? diastolic;
  final double? hrv;
  final double? stress;
  final double? temperature;
  final double? glucose;
  final double? met;
  final double? respiration;
  final int? steps;
  final double? kcal;
  final SleepSession? sleep;

  double? valueOf(MetricType t) => switch (t) {
    MetricType.heartRate => restingHr ?? avgHr,
    MetricType.spo2 => spo2,
    MetricType.bloodPressure => systolic,
    MetricType.steps => steps?.toDouble(),
    MetricType.sleep => sleep?.hours,
    MetricType.temperature => temperature,
    MetricType.hrv => hrv,
    MetricType.stress => stress,
    MetricType.glucose => glucose,
    MetricType.met => met,
    MetricType.respiration => respiration,
  };
}

class HealthSummarizer {
  /// รวม sample/sleep/activity เป็นรายวัน เรียงจากเก่าไปใหม่
  static List<DaySummary> summarize({
    required Map<MetricType, List<HealthSample>> samples,
    required List<SleepSession> sleep,
    required List<DailyActivity> activity,
    required DateTime from,
    required DateTime to,
  }) {
    final byDay = <String, Map<MetricType, List<HealthSample>>>{};
    samples.forEach((type, list) {
      for (final s in list) {
        byDay.putIfAbsent(dayKey(s.time), () => {}).putIfAbsent(type, () => []).add(s);
      }
    });
    final sleepByDay = {for (final s in sleep) dayKey(s.date): s};
    final actByDay = {for (final a in activity) dayKey(a.date): a};

    final out = <DaySummary>[];
    for (var d = dateOnly(from); !d.isAfter(dateOnly(to)); d = DateTime(d.year, d.month, d.day + 1)) {
      final k = dayKey(d);
      final m = byDay[k] ?? const {};
      List<double> v(MetricType t) => (m[t] ?? const []).map((s) => s.value).toList();
      final hr = v(MetricType.heartRate);
      final spo2 = v(MetricType.spo2);
      final bp = m[MetricType.bloodPressure] ?? const <HealthSample>[];
      out.add(
        DaySummary(
          date: d,
          restingHr: hr.isEmpty ? null : percentile(hr, 0.1),
          avgHr: mean(hr),
          maxHr: hr.isEmpty ? null : hr.reduce(max),
          spo2: mean(spo2),
          minSpo2: spo2.isEmpty ? null : spo2.reduce(min),
          systolic: mean(bp.map((s) => s.value).toList()),
          diastolic: mean(bp.map((s) => s.value2 ?? 0).where((x) => x > 0).toList()),
          hrv: mean(v(MetricType.hrv)),
          stress: mean(v(MetricType.stress)),
          temperature: mean(v(MetricType.temperature)),
          glucose: mean(v(MetricType.glucose)),
          met: mean(v(MetricType.met)),
          respiration: mean(v(MetricType.respiration)),
          steps: actByDay[k]?.steps,
          kcal: actByDay[k]?.kcal,
          sleep: sleepByDay[k],
        ),
      );
    }
    return out;
  }

  /// ข้อความสรุปข้อมูลสุขภาพ (แบบตาราง) สำหรับส่งให้ AI — ส่งเฉพาะค่าสรุปรายวัน ไม่ส่งข้อมูลดิบ
  static String buildAiContext(UserProfile p, List<DaySummary> days, {HunterScore? score}) {
    String f(num? v, [int digits = 0]) => v == null ? '-' : v.toStringAsFixed(digits);
    final b = StringBuffer()
      ..writeln('## โปรไฟล์ผู้ใช้')
      ..writeln(
        'เพศ: ${p.sex == Sex.male ? 'ชาย' : 'หญิง'}, อายุ ${p.age} ปี, '
        'ส่วนสูง ${p.heightCm} ซม., น้ำหนัก ${p.weightKg} กก., BMI ${p.bmi.toStringAsFixed(1)}',
      )
      ..writeln('เป้าหมาย: เดิน ${p.stepGoal} ก้าว/วัน, นอน ${f(p.sleepGoalHours, 1)} ชม./คืน')
      ..writeln()
      ..writeln('## ข้อมูลรายวันจากนาฬิกา (ล่าสุดอยู่ล่างสุด; "-" = ไม่มีข้อมูล)')
      ..writeln(
        'วันที่ | นอน(ชม.) | หลับลึก(นาที) | ตื่นกลางดึก(ครั้ง) | HRพัก | HRเฉลี่ย | HRสูงสุด | '
        'SpO2เฉลี่ย | SpO2ต่ำสุด | ความดัน | HRV(ms) | ความเครียด(0-100) | อุณหภูมิ | น้ำตาล(mmol/L) | MET | หายใจ/นาที | ก้าว',
      );
    for (final d in days) {
      final bp = d.systolic == null ? '-' : '${f(d.systolic)}/${f(d.diastolic)}';
      b.writeln(
        [
          dayKey(d.date),
          f(d.sleep?.hours, 1),
          f(d.sleep?.deepMinutes),
          f(d.sleep?.wakeCount),
          f(d.restingHr),
          f(d.avgHr),
          f(d.maxHr),
          f(d.spo2),
          f(d.minSpo2),
          bp,
          f(d.hrv),
          f(d.stress),
          f(d.temperature, 1),
          f(d.glucose, 2),
          f(d.met, 1),
          f(d.respiration),
          f(d.steps),
        ].join(' | '),
      );
    }
    if (score != null) {
      b
        ..writeln()
        ..writeln(
          '## Hunter Score วันนี้: ${score.score}/100'
          '${score.delta == null ? '' : ' (เทียบเมื่อวาน ${score.delta! >= 0 ? '+' : ''}${score.delta})'}',
        )
        ..writeln(
          'สูตร: ก้าว 50% + การนอน 30% + หัวใจขณะพัก 20% → '
          '${score.parts.entries.map((e) => '${e.key} ${e.value}').join(', ')}',
        );
    }
    return b.toString();
  }
}

double? mean(List<double> xs) => xs.isEmpty ? null : xs.reduce((a, b) => a + b) / xs.length;

double percentile(List<double> xs, double q) {
  final s = List.of(xs)..sort();
  final idx = ((s.length - 1) * q).round();
  return s[idx];
}
