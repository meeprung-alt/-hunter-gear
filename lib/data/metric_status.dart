import 'models/health_models.dart';

/// ระดับของค่าที่วัดได้ — ใช้กำหนดสีป้ายและข้อความ
enum StatusLevel { low, normal, elevated, high }

class MetricStatus {
  const MetricStatus(this.label, this.level);
  final String label;
  final StatusLevel level;

  bool get warn => level != StatusLevel.normal;
}

/// จัดระดับค่าสุขภาพตามเกณฑ์ทั่วไป (ไม่ใช่การวินิจฉัย)
/// อ้างอิงคร่าว ๆ: ความดันตาม ACC/AHA 2017, SpO₂ ≥95% ปกติ, น้ำตาลขณะอดอาหาร 3.9–5.5 mmol/L
MetricStatus? statusOf(MetricType type, double value, {double? value2}) => switch (type) {
  MetricType.heartRate =>
    value < 50
        ? const MetricStatus('ต่ำ', StatusLevel.low)
        : value <= 100
        ? const MetricStatus('ปกติ', StatusLevel.normal)
        : const MetricStatus('สูง', StatusLevel.high),
  MetricType.bloodPressure => _bp(value, value2 ?? 0),
  MetricType.spo2 =>
    value >= 95
        ? const MetricStatus('ปกติ', StatusLevel.normal)
        : value >= 90
        ? const MetricStatus('ต่ำเล็กน้อย', StatusLevel.elevated)
        : const MetricStatus('ต่ำ', StatusLevel.low),
  MetricType.glucose =>
    value < 3.9
        ? const MetricStatus('ต่ำ', StatusLevel.low)
        : value <= 5.5
        ? const MetricStatus('ปกติ', StatusLevel.normal)
        : value < 7.0
        ? const MetricStatus('ค่อนข้างสูง', StatusLevel.elevated)
        : const MetricStatus('สูง', StatusLevel.high),
  MetricType.met =>
    value < 3
        ? const MetricStatus('ความเข้มข้นต่ำ', StatusLevel.normal)
        : value < 6
        ? const MetricStatus('ปานกลาง', StatusLevel.normal)
        : const MetricStatus('หนัก', StatusLevel.elevated),
  MetricType.stress =>
    value < 30
        ? const MetricStatus('ผ่อนคลาย', StatusLevel.normal)
        : value < 60
        ? const MetricStatus('ปกติ', StatusLevel.normal)
        : value < 80
        ? const MetricStatus('ค่อนข้างสูง', StatusLevel.elevated)
        : const MetricStatus('สูง', StatusLevel.high),
  MetricType.temperature =>
    value < 35.5
        ? const MetricStatus('ต่ำ', StatusLevel.low)
        : value <= 37.3
        ? const MetricStatus('ปกติ', StatusLevel.normal)
        : const MetricStatus('สูง', StatusLevel.high),
  MetricType.respiration =>
    value < 12
        ? const MetricStatus('ต่ำ', StatusLevel.low)
        : value <= 20
        ? const MetricStatus('ปกติ', StatusLevel.normal)
        : const MetricStatus('สูง', StatusLevel.elevated),
  MetricType.hrv || MetricType.steps || MetricType.sleep => null,
};

MetricStatus _bp(double sys, double dia) {
  if (sys < 90 || dia < 60) return const MetricStatus('ต่ำ', StatusLevel.low);
  if (sys >= 140 || dia >= 90) return const MetricStatus('สูงมาก', StatusLevel.high);
  if (sys >= 130 || dia >= 80) return const MetricStatus('สูง', StatusLevel.high);
  if (sys >= 120) return const MetricStatus('สูงเล็กน้อย', StatusLevel.elevated);
  return const MetricStatus('ปกติ', StatusLevel.normal);
}
