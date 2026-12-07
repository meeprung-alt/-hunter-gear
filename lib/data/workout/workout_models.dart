import 'dart:convert';
import 'dart:math' as math;

/// กีฬาใน P0 (PRD ACT-01) — ขยายได้ภายหลังโดยเพิ่ม enum
enum SportType {
  walk('WALK', 'เดิน', usesGps: true, met: 3.5, maxSpeedMs: 3.5),
  run('RUN', 'วิ่ง', usesGps: true, met: 9.0, maxSpeedMs: 8.0),
  hike('HIKE', 'เดินป่า', usesGps: true, met: 6.0, maxSpeedMs: 3.5),
  ride('RIDE', 'ปั่นจักรยาน', usesGps: true, met: 7.5, maxSpeedMs: 25.0),
  treadmill('TREADMILL', 'ลู่วิ่ง', usesGps: false, met: 8.0, maxSpeedMs: 0),
  workout('WORKOUT', 'ออกกำลังทั่วไป', usesGps: false, met: 5.0, maxSpeedMs: 0),
  strength('STRENGTH', 'เวทเทรนนิ่ง', usesGps: false, met: 5.0, maxSpeedMs: 0);

  const SportType(this.code, this.label, {required this.usesGps, required this.met, required this.maxSpeedMs});

  /// รหัสคงที่สำหรับเก็บ/ส่ง API (PRD §16.1 sportType)
  final String code;
  final String label;

  /// กีฬากลางแจ้งที่ใช้ GPS โทรศัพท์วัดระยะ — ในร่มไม่จำลอง GPS (ACT-21)
  final bool usesGps;

  /// ค่า MET โดยประมาณ ใช้คำนวณแคลอรี่แบบ "ค่าประมาณ" เท่านั้น
  final double met;

  /// ความเร็วสูงสุดที่ยอมรับได้ (ม./วินาที) — เกินนี้ถือว่า GPS กระโดด
  final double maxSpeedMs;

  static SportType fromCode(String c) => values.firstWhere((s) => s.code == c, orElse: () => workout);
}

/// ที่มาของข้อมูล (PRD DEV-12) — แสดงเสมอ ห้ามสร้างข้อมูลที่ไม่มี
enum DataSource {
  phoneGps('PHONE_GPS', 'GPS แท็บเล็ต'),
  bandHr('BAND_HR', 'หัวใจจากสายรัด'),
  manual('MANUAL', 'บันทึกเอง');

  const DataSource(this.code, this.label);
  final String code;
  final String label;
  static DataSource fromCode(String c) => values.firstWhere((s) => s.code == c, orElse: () => manual);
}

/// สถานะการบันทึก (PRD §4.1)
enum RecordPhase { idle, preparing, recording, paused, review }

/// จุด GPS ที่ผ่านการกรองแล้ว (เวลา UTC ms)
class TrackPoint {
  const TrackPoint(this.lat, this.lon, this.t, {this.alt, this.acc, this.segment = 0});
  final double lat, lon;
  final int t;
  final double? alt, acc;

  /// ช่วงต่อเนื่อง — ถ้าสัญญาณขาดนานจะขึ้นช่วงใหม่ และไม่ลากเส้น/นับระยะข้ามช่วง (ACT-08)
  final int segment;

  List<num?> toJson() => [lat, lon, t, alt, acc, segment];
  static TrackPoint fromJson(List<dynamic> j) => TrackPoint(
    (j[0] as num).toDouble(),
    (j[1] as num).toDouble(),
    (j[2] as num).toInt(),
    alt: _n(j[3]),
    acc: _n(j[4]),
    segment: (j[5] as num).toInt(),
  );
  static double? _n(Object? v) => v is num ? v.toDouble() : null;
}

/// ระยะทางระหว่างสองจุดบนโลก (Haversine, เมตร)
double haversineM(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371008.8;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1), dLon = rad(lon2 - lon1);
  final a = math.pow(math.sin(dLat / 2), 2) + math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLon / 2), 2);
  return 2 * r * math.asin(math.sqrt(a.toDouble()));
}

/// กิจกรรมที่บันทึกแล้ว — รูปแบบตาม DTO ใน PRD §16.1 (หน่วย SI, เวลา UTC, null = ไม่มีข้อมูล)
class Workout {
  const Workout({
    required this.id,
    required this.sport,
    required this.startedAt,
    required this.endedAt,
    required this.timezone,
    required this.elapsedS,
    required this.movingS,
    required this.sources,
    this.title = '',
    this.notes = '',
    this.distanceM,
    this.avgHr,
    this.maxHr,
    this.hrMax,
    this.zoneSeconds = const [0, 0, 0, 0, 0],
    this.kcalEstimate,
    this.rpe,
    this.track = const [],
    this.hrSeries = const [],
    this.gpsAccepted = 0,
    this.gpsRejected = 0,
    this.revision = 1,
    this.mission,
    this.stars,
    this.routeId,
    this.routeDone = false,
  });

  final String id;
  final SportType sport;
  final DateTime startedAt, endedAt;
  final String timezone;
  final int elapsedS, movingS;
  final List<DataSource> sources;
  final String title, notes;
  final double? distanceM;
  final int? avgHr, maxHr;

  /// HRmax ที่ใช้คำนวณโซนตอนบันทึก (เก็บไว้เพื่ออธิบายผล)
  final int? hrMax;

  /// วินาทีในโซน 1–5
  final List<int> zoneSeconds;

  /// แคลอรี่โดยประมาณ (MET × น้ำหนัก × ชั่วโมง) — ไม่ใช้แข่งขัน
  final double? kcalEstimate;

  /// ความเหนื่อยที่รู้สึก 0–10 (ผู้ใช้ใส่เอง)
  final int? rpe;
  final List<TrackPoint> track;

  /// [วินาทีนับจากเริ่ม, bpm]
  final List<(int, int)> hrSeries;
  final int gpsAccepted, gpsRejected;
  final int revision;

  /// ภารกิจที่เลือกตอนเริ่ม (รหัส `Mission.name`) และดาวที่ได้ 0–3 — null สำหรับบันทึกเอง/ข้อมูลเก่า
  final String? mission;
  final int? stars;

  /// วิ่งตามเส้นทางไหน และวิ่งจนถึงเส้นชัยหรือไม่
  final String? routeId;
  final bool routeDone;

  /// บันทึกในเครื่องยังไม่มีการตรวจสอบจาก server → personal-only (PRD §4.1 "saved ≠ verified")
  String get verificationStatus => 'PENDING';
  String get visibility => 'ONLY_ME';

  bool get isManual => sources.contains(DataSource.manual);

  /// เพซเฉลี่ย (วินาที/กม.) จากเวลาเคลื่อนที่ — null เมื่อไม่มีระยะ
  double? get paceSPerKm => (distanceM ?? 0) > 0 ? movingS / (distanceM! / 1000) : null;

  double? get gpsCoverage => gpsAccepted + gpsRejected == 0 ? null : gpsAccepted / (gpsAccepted + gpsRejected);

  String get displayTitle => title.isNotEmpty ? title : sport.label;

  Workout copyWith({String? title, String? notes, int? rpe, SportType? sport}) => Workout(
    id: id,
    sport: sport ?? this.sport,
    startedAt: startedAt,
    endedAt: endedAt,
    timezone: timezone,
    elapsedS: elapsedS,
    movingS: movingS,
    sources: sources,
    title: title ?? this.title,
    notes: notes ?? this.notes,
    distanceM: distanceM,
    avgHr: avgHr,
    maxHr: maxHr,
    hrMax: hrMax,
    zoneSeconds: zoneSeconds,
    kcalEstimate: kcalEstimate,
    rpe: rpe ?? this.rpe,
    track: track,
    hrSeries: hrSeries,
    gpsAccepted: gpsAccepted,
    gpsRejected: gpsRejected,
    revision: revision + 1,
    mission: mission,
    stars: stars,
    routeId: routeId,
    routeDone: routeDone,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'sport': sport.code,
    'started': startedAt.toUtc().millisecondsSinceEpoch,
    'ended': endedAt.toUtc().millisecondsSinceEpoch,
    'tz': timezone,
    'elapsed': elapsedS,
    'moving': movingS,
    'distance': distanceM,
    'avg_hr': avgHr,
    'max_hr': maxHr,
    'kcal': kcalEstimate,
    'title': title,
    'revision': revision,
    'data': jsonEncode({
      'sources': [for (final s in sources) s.code],
      'notes': notes,
      'hrMax': hrMax,
      'zones': zoneSeconds,
      'rpe': rpe,
      'track': [for (final p in track) p.toJson()],
      'hr': [for (final (t, v) in hrSeries) [t, v]],
      'gpsAccepted': gpsAccepted,
      'gpsRejected': gpsRejected,
      'mission': mission,
      'stars': stars,
      'routeId': routeId,
      'routeDone': routeDone,
    }),
  };

  factory Workout.fromRow(Map<String, Object?> r) {
    final d = jsonDecode(r['data'] as String? ?? '{}') as Map<String, dynamic>;
    return Workout(
      id: r['id'] as String,
      sport: SportType.fromCode(r['sport'] as String),
      startedAt: DateTime.fromMillisecondsSinceEpoch(r['started'] as int, isUtc: true),
      endedAt: DateTime.fromMillisecondsSinceEpoch(r['ended'] as int, isUtc: true),
      timezone: r['tz'] as String? ?? 'Asia/Bangkok',
      elapsedS: r['elapsed'] as int,
      movingS: r['moving'] as int,
      distanceM: (r['distance'] as num?)?.toDouble(),
      avgHr: r['avg_hr'] as int?,
      maxHr: r['max_hr'] as int?,
      kcalEstimate: (r['kcal'] as num?)?.toDouble(),
      title: r['title'] as String? ?? '',
      revision: r['revision'] as int? ?? 1,
      sources: [for (final s in (d['sources'] as List? ?? const [])) DataSource.fromCode(s as String)],
      notes: d['notes'] as String? ?? '',
      hrMax: d['hrMax'] as int?,
      zoneSeconds: [for (final z in (d['zones'] as List? ?? const [0, 0, 0, 0, 0])) (z as num).toInt()],
      rpe: d['rpe'] as int?,
      track: [for (final p in (d['track'] as List? ?? const [])) TrackPoint.fromJson(p as List)],
      hrSeries: [for (final h in (d['hr'] as List? ?? const [])) ((h as List)[0] as int, h[1] as int)],
      gpsAccepted: d['gpsAccepted'] as int? ?? 0,
      gpsRejected: d['gpsRejected'] as int? ?? 0,
      mission: d['mission'] as String?,
      stars: d['stars'] as int?,
      routeId: d['routeId'] as String?,
      routeDone: d['routeDone'] as bool? ?? false,
    );
  }
}
