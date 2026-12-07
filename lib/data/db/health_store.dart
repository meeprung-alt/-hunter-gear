import '../models/health_models.dart';

/// ที่เก็บข้อมูลสุขภาพ — มือถือใช้ SQLite (HealthDb), เว็บ/พรีวิวใช้หน่วยความจำ (MemoryHealthStore)
abstract class HealthStore {
  Future<void> saveBundle(SyncBundle b);
  Future<void> saveSample(HealthSample s);
  Future<List<HealthSample>> samples(MetricType type, DateTime from, [DateTime? to]);
  Future<List<SleepSession>> sleep(DateTime from);
  Future<List<DailyActivity>> activity(DateTime from);
  Future<void> clear();
}

/// เก็บในหน่วยความจำ (หายเมื่อรีเฟรชหน้า) — ใช้กับเวอร์ชันเว็บสำหรับทดสอบบน PC
class MemoryHealthStore implements HealthStore {
  final _samples = <String, HealthSample>{};
  final _sleep = <String, SleepSession>{};
  final _activity = <String, DailyActivity>{};

  static String _key(HealthSample s) => '${s.type.key}@${s.time.millisecondsSinceEpoch}';

  @override
  Future<void> saveBundle(SyncBundle b) async {
    for (final s in b.samples) {
      _samples[_key(s)] = s;
    }
    for (final s in b.sleep) {
      _sleep[dayKey(s.date)] = s;
    }
    for (final a in b.activity) {
      _activity[dayKey(a.date)] = a;
    }
  }

  @override
  Future<void> saveSample(HealthSample s) async => _samples[_key(s)] = s;

  @override
  Future<List<HealthSample>> samples(MetricType type, DateTime from, [DateTime? to]) async {
    final end = to ?? DateTime.now().add(const Duration(days: 1));
    return _samples.values.where((s) => s.type == type && !s.time.isBefore(from) && s.time.isBefore(end)).toList()
      ..sort((a, b) => a.time.compareTo(b.time));
  }

  @override
  Future<List<SleepSession>> sleep(DateTime from) async =>
      _sleep.values.where((s) => dayKey(s.date).compareTo(dayKey(from)) >= 0).toList()
        ..sort((a, b) => a.date.compareTo(b.date));

  @override
  Future<List<DailyActivity>> activity(DateTime from) async =>
      _activity.values.where((a) => dayKey(a.date).compareTo(dayKey(from)) >= 0).toList()
        ..sort((a, b) => a.date.compareTo(b.date));

  @override
  Future<void> clear() async {
    _samples.clear();
    _sleep.clear();
    _activity.clear();
  }
}
