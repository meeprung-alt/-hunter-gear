import 'dart:math' as math;

import '../route/route_models.dart';
import '../workout/workout_models.dart';
import 'event_models.dart';

/// ระยะสะสม (เมตร) + เวลาเคลื่อนที่สะสม (วินาที ไม่นับช่วงพักระหว่าง segment) ของทุกจุด GPS
(List<double>, List<double>) _profile(List<TrackPoint> track) {
  final d = <double>[0], t = <double>[0];
  for (var i = 1; i < track.length; i++) {
    final a = track[i - 1], b = track[i];
    final same = a.segment == b.segment;
    d.add(d.last + (same ? haversineM(a.lat, a.lon, b.lat, b.lon) : 0));
    t.add(t.last + (same ? (b.t - a.t) / 1000 : 0));
  }
  return (d, t);
}

/// เวลาเคลื่อนที่ ณ ระยะ [m] (ประมาณค่าระหว่างจุด) — null ถ้าไปไม่ถึง
double? _timeAt(List<double> d, List<double> t, double m) {
  if (d.isEmpty || d.last < m) return null;
  for (var i = 1; i < d.length; i++) {
    if (d[i] >= m) {
      final f = d[i] == d[i - 1] ? 1.0 : (m - d[i - 1]) / (d[i] - d[i - 1]);
      return t[i - 1] + (t[i] - t[i - 1]) * f;
    }
  }
  return null;
}

/// เวลาที่เร็วที่สุดของระยะ [targetM] ช่วงใดก็ได้ในกิจกรรม (best effort) — null ถ้าวิ่งไม่ถึงระยะ
int? bestEffortS(List<TrackPoint> track, double targetM) {
  if (track.length < 2) return null;
  final (d, t) = _profile(track);
  if (d.last < targetM) return null;
  double? best;
  var i = 0;
  for (var j = 1; j < d.length; j++) {
    if (d[j] < targetM) continue;
    // เลื่อนจุดเริ่มให้ใกล้ที่สุดโดยระยะยังครบ
    while (i + 1 < j && d[j] - d[i + 1] >= targetM) {
      i++;
    }
    // จุดเริ่มจริงอยู่ระหว่าง i กับ i+1 ที่ระยะ d[j] - target พอดี
    final startM = d[j] - targetM;
    final k = i + 1;
    final f = d[k] == d[i] ? 0.0 : ((startM - d[i]) / (d[k] - d[i])).clamp(0.0, 1.0);
    final ts = t[i] + (t[k] - t[i]) * f;
    final s = t[j] - ts;
    if (s > 0 && (best == null || s < best)) best = s;
  }
  return best?.round();
}

/// เวลาตั้งแต่เริ่มจนครบระยะ [targetM] (ผลงานของงาน Virtual Run) — null ถ้าไม่ครบ
int? timeToDistanceS(List<TrackPoint> track, double targetM) {
  if (track.length < 2) return null;
  final (d, t) = _profile(track);
  return _timeAt(d, t, targetM)?.round();
}

/// เวลาแต่ละกิโลเมตร (วินาที) ถึงระยะ [uptoM] (null = ทั้งกิจกรรม) — กิโลสุดท้ายอาจไม่ครบ 1 กม.
List<int> kmSplits(List<TrackPoint> track, {double? uptoM}) {
  if (track.length < 2) return const [];
  final (d, t) = _profile(track);
  final end = math.min(uptoM ?? d.last, d.last);
  final out = <int>[];
  var prev = 0.0;
  for (var k = 1000.0; k < end + 1000; k += 1000) {
    final at = _timeAt(d, t, math.min(k, end));
    if (at == null) break;
    final s = (at - prev).round();
    if (k > end && end - (k - 1000) < 50) break; // เศษท้ายสั้นเกินไม่แสดง
    out.add(s);
    prev = at;
    if (k >= end) break;
  }
  return out;
}

/// สถิติส่วนตัว (best effort) ของแต่ละระยะ จากกิจกรรมวิ่ง/เดินที่มี GPS
const pbDistances = [(1000.0, '1K'), (5000.0, '5K'), (10000.0, '10K'), (21097.5, '21K')];

Map<double, int> personalBests(Iterable<Workout> workouts, {String? excludeId}) {
  final out = <double, int>{};
  for (final w in workouts) {
    if (w.id == excludeId || w.track.length < 2) continue;
    if (w.sport != SportType.run && w.sport != SportType.walk && w.sport != SportType.hike) continue;
    for (final (m, _) in pbDistances) {
      if ((w.distanceM ?? 0) < m * 0.98) continue;
      final s = bestEffortS(w.track, m);
      if (s != null && (out[m] == null || s < out[m]!)) out[m] = s;
    }
  }
  return out;
}

/// ตรวจผลเบื้องต้นในเครื่อง (ระบบจริงต้องตรวจซ้ำที่เซิร์ฟเวอร์ — ADR-002)
List<VerifyCheck> verifyRun(Workout w, RunEvent e, {required bool routeDone, required List<int> splits}) {
  final km = (w.distanceM ?? 0) / 1000;
  final hasBand = w.sources.contains(DataSource.bandHr) && w.hrSeries.length >= 10;
  final cov = w.gpsCoverage;
  final fastest = splits.isEmpty ? null : splits.take(math.max(1, splits.length - 1)).reduce(math.min);
  return [
    e.hasRoute
        ? VerifyCheck('วิ่งครบเส้นทาง', routeDone, routeDone ? 'ผ่านทุกช่วงของเส้นทางงาน' : 'ยังไม่ถึงเส้นชัยของเส้นทาง')
        : VerifyCheck(
            'ระยะครบ ${e.km} กม.',
            km * 1000 >= e.distanceM * 0.98,
            'GPS วัดได้ ${km.toStringAsFixed(2)} กม.',
          ),
    VerifyCheck(
      'หัวใจจากสายรัด',
      hasBand,
      hasBand ? 'มีค่าหัวใจตลอดการวิ่ง · เฉลี่ย ${w.avgHr ?? '—'}' : 'ไม่มีข้อมูลหัวใจจากสายรัด',
    ),
    VerifyCheck(
      'สัญญาณ GPS',
      cov != null && cov >= 0.8,
      cov == null ? 'ไม่มีข้อมูล GPS' : 'จุดที่ใช้ได้ ${(cov * 100).round()}%',
    ),
    VerifyCheck(
      'ความเร็วสมจริง',
      fastest == null || fastest >= 150,
      fastest == null ? 'ไม่มีข้อมูลรายกิโล' : 'กิโลที่เร็วสุด ${fmtPaceS(fastest)} /กม.',
    ),
  ];
}

String fmtPaceS(num s) {
  final v = s.round();
  return '${v ~/ 60}:${(v % 60).toString().padLeft(2, '0')}';
}

/// อันดับจำลองจากเพซ (ไม่ใช่อันดับจริง — ต้องมีเซิร์ฟเวอร์รวมผล): เพซ 7:00/กม. ≈ กลางตาราง
int demoRank(double paceSPerKm, int field) {
  final p = 1 / (1 + math.exp((420 - paceSPerKm) / 45));
  return math.max(1, (p * field).round());
}

/// คะแนนตัวอย่าง (รอเจ้าของเคาะ): Championship = เข้าเส้นชัย + ผ่านการตรวจ + PB, Hunt = ตอบถูก
class EventPoints {
  const EventPoints(this.championship, this.hunt, this.xp);
  final int championship, hunt, xp;

  factory EventPoints.of(EventResult r) => EventPoints(
    100 + (r.verified ? 50 : 0) + (r.pb ? 50 : 0),
    r.quizCorrect * 20,
    100 + r.quizCorrect * 20,
  );
}

/// งานวิ่งตัวอย่าง — **ข้อมูลจำลอง** รอเปิดระบบงานวิ่งจริง (ต้องมีเซิร์ฟเวอร์รับสมัคร/รวมผล)
class EventDemo {
  EventDemo._();

  /// Championship ซีซันนี้ (จำลอง)
  static const seasonRank = 1245, seasonOf = 52180, seasonPts = 1860;

  static List<RunEvent> catalog(DateTime now) {
    final m0 = DateTime(now.year, now.month);
    final m1 = DateTime(now.year, now.month + 1);
    return [
      ...runSeries2570,
      RunEvent(
        sample: true,
        id: 'night-hunt-10k',
        kind: EventKind.virtual,
        title: 'Bangkok Night Hunt 10K',
        place: 'วิ่งที่ไหนก็ได้ · ส่งผลภายในเดือนนี้',
        distanceM: 10000,
        opensAt: m0,
        closesAt: m1,
        runners: 8420,
        medal: 'Night Hunter',
        priceBaht: 390,
        rules: const [
          'วิ่งครบ 10 กม. ครั้งเดียวจบ ภายในช่วงเวลางาน',
          'ต้องใส่สายรัดตลอดการวิ่ง (ใช้ยืนยันว่าเป็นการวิ่งจริง)',
          'เปิด GPS · พักได้ เวลาพักไม่นับ',
          'ส่งได้หลายครั้ง นับครั้งที่ดีที่สุด',
        ],
      ),
      RunEvent(
        sample: true,
        id: 'lumpini-5k',
        kind: EventKind.city,
        title: 'Hunt Run สวนลุมพินี 5K',
        place: 'สวนลุมพินี กรุงเทพฯ · 2 รอบสวน',
        distanceM: lumpiniRoute.last.d,
        opensAt: m0,
        closesAt: m1,
        runners: 1260,
        medal: 'Lumpini Hunter',
        priceBaht: 390,
        route: lumpiniRoute,
        checkpoints: _lumpiniCps,
        rules: const [
          'เริ่มที่จุดปล่อยตัว วิ่งตามเส้นทางสีแดง 2 รอบ',
          'ถึงจุดเช็คอิน (CP) แอปจะถามคำถาม 1 ข้อ — เวลาวิ่งหยุดระหว่างตอบ',
          'ตอบถูกได้ Hunt Points · ตอบผิดไม่เสียเวลา',
          'ต้องใส่สายรัดและเปิด GPS ตลอดการวิ่ง',
        ],
      ),
      RunEvent(
        sample: true,
        id: 'hunt-race-4x1k',
        kind: EventKind.huntRace,
        title: 'Hunt Race 4×1K',
        place: 'วิ่ง 1 กม. สลับสถานีออกกำลัง 4 รอบ',
        distanceM: 4000,
        opensAt: m1,
        closesAt: DateTime(now.year, now.month + 2),
        runners: 0,
        medal: 'Hunt Racer',
        soon: true,
        rules: const ['วิ่ง 1 กม. → สถานี (สควอท / เบอร์พี / ยกน้ำหนัก / แพลงก์) × 4 รอบ', 'สถานีนับครั้งด้วยสายรัด'],
      ),
    ];
  }

  /// GO HUNTER RUN SERIES 2570 — วิ่งสะสมเหรียญจังหวัด (ตามโปสเตอร์ของเจ้าของ)
  static const seriesName = 'GO HUNTER RUN SERIES 2570';
  static final raceDay = DateTime(2027, 1, 9);
  static const _packages = [
    EventPackage(name: 'สมัครเริ่มต้น', priceBaht: 690, items: ['เสื้อวิ่ง', 'เหรียญ', 'กระบอกน้ำ']),
    EventPackage(
      name: 'สมัครพิเศษ · ได้ครบทั้งเซ็ต',
      priceBaht: 3900,
      items: ['เสื้อวิ่ง', 'เหรียญ', 'กระบอกน้ำ', 'นาฬิกาสุขภาพ'],
      worthBaht: 4950,
    ),
  ];

  static RunEvent _series(String id, String th, String en, String venue, int color, String motif) => RunEvent(
    id: 'series2570-$id',
    kind: EventKind.race,
    title: '$en Marathon 2570',
    place: '$th · $venue',
    distanceM: 21097.5,
    distances: const [21097.5, 10000, 5000],
    opensAt: raceDay,
    closesAt: raceDay.add(const Duration(days: 1)),
    runners: 0,
    medal: '$en Finisher',
    series: seriesName,
    province: th,
    provinceEn: en,
    venue: venue,
    colorValue: color,
    motif: motif,
    packages: _packages,
    url: 'https://www.gohuntergame.com',
    rules: [
      'วันแข่ง 9 มกราคม 2570 · สนามวิ่ง $th ($venue)',
      'เลือกระยะ 21.1 / 10 / 5 กม. ตอนสมัคร',
      'วันงาน: ใส่สายรัด เปิด GPS แล้วกดเริ่มในแอป — ผลเข้าสถิติส่วนตัวและ Championship',
      'เข้าเส้นชัยได้เหรียญ Finisher $th · สะสมให้ครบ 5 จังหวัด',
    ],
  );

  static final runSeries2570 = [
    _series('chiangmai', 'เชียงใหม่', 'Chiang Mai', 'ประตูท่าแพ', 0xFF6A2FB8, 'elephant'),
    _series('phuket', 'ภูเก็ต', 'Phuket', 'หาดป่าตอง', 0xFF0B86B0, 'oldtown'),
    _series('trang', 'ตรัง', 'Trang', 'สวนสาธารณะตรัง', 0xFFD12E7E, 'dugong'),
    _series('krabi', 'กระบี่', 'Krabi', 'หาดอ่าวนาง', 0xFF0F7A5A, 'cliff'),
    _series('nakhonsi', 'นครศรีธรรมราช', 'Nakhon Si Thammarat', 'สนามหน้าเมือง', 0xFFC0392B, 'stupa'),
  ];

  /// เส้นทางตัวอย่างรอบสวนลุมพินี 2 รอบ (เริ่ม/จบมุมตะวันตกเฉียงใต้)
  static final List<RoutePt> lumpiniRoute = _loop(
    south: 13.7282,
    north: 13.7348,
    west: 100.5403,
    east: 100.5452,
    laps: 2,
  );

  static List<RoutePt> _loop({
    required double south,
    required double north,
    required double west,
    required double east,
    required int laps,
  }) {
    // มุมโค้งรัศมี ~35 ม.
    const r = 0.00032;
    final corners = [(north, west), (north, east), (south, east), (south, west)]; // ตามเข็มนาฬิกา: ขึ้นเหนือก่อน
    final lap = <(double, double)>[];
    for (final (lat, lon) in corners) {
      final cLat = lat == north ? lat - r : lat + r;
      final cLon = lon == west ? lon + r : lon - r;
      final a0 = switch ((lat == north, lon == west)) {
        (true, true) => math.pi, // ตะวันตก → เหนือ
        (true, false) => math.pi / 2, // เหนือ → ตะวันออก
        (false, false) => 0.0, // ตะวันออก → ใต้
        (false, true) => -math.pi / 2, // ใต้ → ตะวันตก
      };
      for (var k = 0; k <= 4; k++) {
        final a = a0 - k * math.pi / 8;
        lap.add((cLat + r * math.sin(a), cLon + r * math.cos(a)));
      }
    }
    final start = (south + r, west);
    final pts = <(double, double)>[start];
    for (var i = 0; i < laps; i++) {
      pts.addAll(lap); // จุดสุดท้ายของโค้งมุมตะวันตกเฉียงใต้ = จุดเริ่ม
    }
    return withDistances(pts);
  }

  static const _lumpiniCps = [
    EventCheckpoint(
      atM: 1200,
      name: 'CP1',
      question: 'ชื่อ “ลุมพินี” มาจากสถานที่ใด',
      choices: ['ลุมพินีวัน สถานที่ประสูติของพระพุทธเจ้า', 'พุทธคยา', 'สารนาถ', 'กุสินารา'],
      answer: 0,
    ),
    EventCheckpoint(
      atM: 2500,
      name: 'CP2',
      question: 'สวนลุมพินีสร้างขึ้นในรัชกาลใด',
      choices: ['รัชกาลที่ 4', 'รัชกาลที่ 5', 'รัชกาลที่ 6', 'รัชกาลที่ 7'],
      answer: 2,
    ),
    EventCheckpoint(
      atM: 3800,
      name: 'CP3',
      question: 'สัตว์ที่พบได้บ่อยและมีชื่อเสียงในสวนลุมพินีคืออะไร',
      choices: ['กระรอกบิน', 'ตัวเงินตัวทอง', 'นกยูง', 'เต่าบก'],
      answer: 1,
    ),
  ];
}
