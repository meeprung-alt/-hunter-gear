import 'db/health_store.dart';
import 'device/device_service.dart';
import 'health_summary.dart';
import 'hunter_logic.dart';
import 'models/health_models.dart';

class DashboardData {
  const DashboardData({
    required this.days,
    required this.today,
    required this.score,
    required this.trends,
    this.latest = const {},
  });

  /// 14 วันล่าสุด เรียงเก่า → ใหม่
  final List<DaySummary> days;
  final DaySummary today;

  /// Hunter Score ของวันนี้
  final HunterScore? score;

  /// ค่ารายวัน 7 วันล่าสุดของแต่ละ metric (ใช้วาด sparkline)
  final Map<MetricType, List<double>> trends;

  /// ค่าล่าสุดของแต่ละ metric ภายใน 3 วัน (แสดงแบบ "22:50 ปกติ")
  final Map<MetricType, HealthSample> latest;
}

class HealthRepository {
  HealthRepository(this._db);
  final HealthStore _db;

  Future<SyncBundle> sync(DeviceService device, {int days = 3, void Function(double)? onProgress}) async {
    final bundle = await device.syncHistory(days: days, onProgress: onProgress);
    await _db.saveBundle(bundle);
    return bundle;
  }

  Future<void> saveMeasurement(HealthSample s) => _db.saveSample(s);

  Future<List<DaySummary>> daySummaries(int days, UserProfile profile) async {
    final now = DateTime.now();
    final from = dateOnly(now.subtract(Duration(days: days - 1)));
    final samples = <MetricType, List<HealthSample>>{};
    for (final t in MetricType.values) {
      if (t == MetricType.steps || t == MetricType.sleep) continue;
      samples[t] = await _db.samples(t, from);
    }
    return HealthSummarizer.summarize(
      samples: samples,
      sleep: await _db.sleep(from),
      activity: await _db.activity(from),
      from: from,
      to: now,
    );
  }

  Future<DashboardData> dashboard(UserProfile profile) async {
    final days = await daySummaries(14, profile);
    final last7 = days.sublist(days.length - 7);
    final trends = <MetricType, List<double>>{
      for (final t in MetricType.values) t: last7.map((d) => d.valueOf(t)).whereType<double>().toList(),
    };
    final since = DateTime.now().subtract(const Duration(days: 3));
    final latest = <MetricType, HealthSample>{};
    for (final t in MetricType.values) {
      if (t == MetricType.steps || t == MetricType.sleep) continue;
      final list = await _db.samples(t, since);
      if (list.isNotEmpty) latest[t] = list.last;
    }
    return DashboardData(
      days: days,
      today: days.last,
      score: HunterLogic.score(days.last, previous: days[days.length - 2]),
      trends: trends,
      latest: latest,
    );
  }

  /// ข้อมูลสำหรับหน้า detail: ช่วง "วัน" ใช้ sample ดิบ, "สัปดาห์/เดือน" ใช้ค่ารายวัน
  Future<List<HealthSample>> intraday(MetricType t, DateTime day) =>
      _db.samples(t, dateOnly(day), dateOnly(day).add(const Duration(days: 1)));

  Future<void> clearAll() => _db.clear();
}
