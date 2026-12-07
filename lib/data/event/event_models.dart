import 'dart:convert';

import '../route/route_models.dart';
import '../workout/workout_models.dart';

/// ประเภทงานวิ่ง
enum EventKind {
  virtual('VIRTUAL', 'Virtual Run', 'วิ่งที่ไหนก็ได้'),
  city('CITY', 'City Run', 'วิ่งในสถานที่จริง'),
  huntRace('HUNT', 'Hunt Race', 'วิ่ง + สถานีออกกำลัง'),
  race('RACE', 'Run Series', 'วิ่งจริงที่สนาม · สะสมเหรียญจังหวัด');

  const EventKind(this.code, this.label, this.desc);
  final String code, label, desc;
}

/// รุ่นการแข่งขัน (เลือกตอนสมัคร)
enum Division {
  rookie('มือใหม่'),
  open('ทั่วไป'),
  pro('โปร'),
  pair('คู่'),
  family('ทีม Family');

  const Division(this.label);
  final String label;
  static Division fromName(String? n) => values.firstWhere((d) => d.name == n, orElse: () => open);
}

/// จุดเช็คอินบนเส้นทาง (City Run) — ถึงจุดแล้วตอบคำถาม 1 ข้อ เวลาวิ่งหยุดระหว่างตอบ
class EventCheckpoint {
  const EventCheckpoint({
    required this.atM,
    required this.name,
    required this.question,
    required this.choices,
    required this.answer,
  });

  /// ระยะจากจุดเริ่มตามเส้นทาง (เมตร)
  final double atM;
  final String name, question;
  final List<String> choices;

  /// index ของคำตอบที่ถูก
  final int answer;
}

/// แพ็กเกจค่าสมัคร (ของที่ได้รับ)
class EventPackage {
  const EventPackage({required this.name, required this.priceBaht, required this.items, this.worthBaht});
  final String name;
  final int priceBaht;
  final List<String> items;
  final int? worthBaht;
}

/// งานวิ่ง 1 งาน
class RunEvent {
  const RunEvent({
    required this.id,
    required this.kind,
    required this.title,
    required this.place,
    required this.distanceM,
    required this.opensAt,
    required this.closesAt,
    required this.runners,
    required this.medal,
    this.route = const [],
    this.checkpoints = const [],
    this.priceBaht,
    this.soon = false,
    this.rules = const [],
    this.distances = const [],
    this.series,
    this.province,
    this.provinceEn,
    this.venue,
    this.colorValue,
    this.motif,
    this.packages = const [],
    this.sample = false,
    this.url,
  });

  final String id;
  final EventKind kind;
  final String title, place;
  final double distanceM;

  /// ช่วงเวลาที่ส่งผลได้ (เวลาท้องถิ่น)
  final DateTime opensAt, closesAt;

  /// จำนวนนักวิ่งที่สมัคร (ข้อมูลจำลอง)
  final int runners;
  final String medal;

  /// เส้นทางบังคับ (City Run) — ว่าง = วิ่งที่ไหนก็ได้
  final List<RoutePt> route;
  final List<EventCheckpoint> checkpoints;

  /// ราคาแพ็กเกจเหรียญจริง + เสื้อ (ยังไม่เปิดชำระเงิน)
  final int? priceBaht;

  /// ยังไม่เปิดให้วิ่ง
  final bool soon;
  final List<String> rules;

  /// ระยะที่เลือกได้ (เมตร) — ว่าง = มีระยะเดียวคือ [distanceM]
  final List<double> distances;

  /// ชื่อซีรีส์ (เช่น GO HUNTER RUN SERIES 2570)
  final String? series;
  final String? province, provinceEn, venue;

  /// สีประจำงาน (ARGB) — null = ตามประเภทงาน
  final int? colorValue;

  /// ลวดลายบนเหรียญ (คีย์ไอคอน: elephant / oldtown / dugong / cliff / stupa)
  final String? motif;
  final List<EventPackage> packages;

  /// งานตัวอย่าง (ไม่ใช่งานที่ประกาศจริง)
  final bool sample;

  /// เว็บสมัคร/รายละเอียด
  final String? url;

  bool get hasRoute => route.isNotEmpty;
  List<double> get distanceOptions => distances.isEmpty ? [distanceM] : distances;

  /// งานเดียวกันแต่ระยะที่เลือก
  RunEvent withDistance(double m) => m == distanceM
      ? this
      : RunEvent(
          id: id,
          kind: kind,
          title: title,
          place: place,
          distanceM: m,
          opensAt: opensAt,
          closesAt: closesAt,
          runners: runners,
          medal: medal,
          route: route,
          checkpoints: checkpoints,
          priceBaht: priceBaht,
          soon: soon,
          rules: rules,
          distances: distances,
          series: series,
          province: province,
          provinceEn: provinceEn,
          venue: venue,
          colorValue: colorValue,
          motif: motif,
          packages: packages,
          sample: sample,
          url: url,
        );
  String get km => kmLabel(distanceM);
  bool openAt(DateTime t) => !soon && !t.isBefore(opensAt) && t.isBefore(closesAt);

  /// เส้นทางสำหรับระบบวิ่งตามเส้นทาง (ใช้ตัวติดตาม/เส้นชัยเดียวกับ "เส้นทางของฉัน")
  RouteDef toRoute() => RouteDef(
    id: 'event-$id',
    name: title,
    sport: SportType.run,
    points: route,
    createdAt: opensAt,
  );
}

/// 21097.5 → "21.1", 10000 → "10"
String kmLabel(double m) => (m / 1000).toStringAsFixed(m % 1000 == 0 ? 0 : 1);

/// การสมัครงาน (เก็บในเครื่อง — ยังไม่ได้ชำระเงิน)
class EventEntry {
  const EventEntry({required this.eventId, required this.division, required this.at, this.distanceM, this.packagePrice});
  final String eventId;
  final Division division;
  final DateTime at;

  /// ระยะที่เลือก (งานที่มีหลายระยะ)
  final double? distanceM;

  /// แพ็กเกจที่เลือก (ราคา) — null = สมัครฟรี/เหรียญดิจิทัล
  final int? packagePrice;

  Map<String, Object?> toJson() => {
    'e': eventId,
    'd': division.name,
    'at': at.millisecondsSinceEpoch,
    'm': distanceM,
    'p': packagePrice,
  };
  static EventEntry fromJson(Map<String, dynamic> j) => EventEntry(
    eventId: j['e'] as String,
    division: Division.fromName(j['d'] as String?),
    at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
    distanceM: (j['m'] as num?)?.toDouble(),
    packagePrice: j['p'] as int?,
  );
}

/// ผลการตรวจข้อหนึ่ง
class VerifyCheck {
  const VerifyCheck(this.label, this.ok, this.detail);
  final String label, detail;
  final bool ok;
}

/// ผลการวิ่งงานหนึ่ง (เก็บในเครื่อง)
class EventResult {
  const EventResult({
    required this.eventId,
    required this.workoutId,
    required this.finishedAt,
    required this.timeS,
    required this.distanceM,
    required this.splits,
    required this.division,
    required this.verified,
    required this.checks,
    this.pb = false,
    this.prevBestS,
    this.quizCorrect = 0,
    this.quizTotal = 0,
    this.avgHr,
  });

  final String eventId, workoutId;
  final DateTime finishedAt;

  /// เวลาที่ใช้ (วินาที ไม่รวมช่วงพัก/ตอบคำถาม)
  final int timeS;
  final double distanceM;

  /// เวลาของแต่ละกิโลเมตร (วินาที) — ช่วงสุดท้ายอาจไม่ครบ 1 กม.
  final List<int> splits;
  final Division division;
  final bool verified;
  final List<VerifyCheck> checks;

  /// ทำลายสถิติส่วนตัวของระยะนี้
  final bool pb;
  final int? prevBestS;
  final int quizCorrect, quizTotal;
  final int? avgHr;

  double get paceSPerKm => distanceM <= 0 ? 0 : timeS / (distanceM / 1000);

  Map<String, Object?> toJson() => {
    'e': eventId,
    'w': workoutId,
    'at': finishedAt.millisecondsSinceEpoch,
    't': timeS,
    'm': distanceM.round(),
    'sp': splits,
    'd': division.name,
    'v': verified,
    'c': [for (final c in checks) [c.label, c.ok, c.detail]],
    'pb': pb,
    'prev': prevBestS,
    'qc': quizCorrect,
    'qt': quizTotal,
    'hr': avgHr,
  };

  static EventResult fromJson(Map<String, dynamic> j) => EventResult(
    eventId: j['e'] as String,
    workoutId: j['w'] as String,
    finishedAt: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
    timeS: j['t'] as int,
    distanceM: (j['m'] as num).toDouble(),
    splits: [for (final s in (j['sp'] as List? ?? const [])) (s as num).toInt()],
    division: Division.fromName(j['d'] as String?),
    verified: j['v'] as bool? ?? false,
    checks: [
      for (final c in (j['c'] as List? ?? const [])) VerifyCheck((c as List)[0] as String, c[1] as bool, c[2] as String),
    ],
    pb: j['pb'] as bool? ?? false,
    prevBestS: j['prev'] as int?,
    quizCorrect: j['qc'] as int? ?? 0,
    quizTotal: j['qt'] as int? ?? 0,
    avgHr: j['hr'] as int?,
  );

  static List<EventResult> listFrom(String? s) {
    if (s == null || s.isEmpty) return [];
    try {
      return [for (final j in jsonDecode(s) as List) fromJson(j as Map<String, dynamic>)];
    } catch (_) {
      return [];
    }
  }
}
