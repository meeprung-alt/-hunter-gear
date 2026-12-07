import 'dart:convert';
import 'dart:math' as math;

import 'package:xml/xml.dart';

import '../workout/workout_models.dart';
import 'route_models.dart';

/// ตำแหน่งปัจจุบันเทียบกับเส้นทาง
class FollowFix {
  const FollowFix({
    required this.offM,
    required this.progressM,
    required this.toStartM,
    required this.toEndM,
    required this.started,
  });

  /// ห่างจากเส้นทางกี่เมตร
  final double offM;

  /// ระยะที่วิ่งไปแล้วตามเส้นทาง (ไม่ลดลง)
  final double progressM;
  final double toStartM, toEndM;

  /// เข้าเส้นทางแล้ว (อยู่ใกล้ช่วงต้นเส้นทาง) — ก่อนหน้านี้ยังไม่เริ่มนับ
  final bool started;
}

/// ติดตามว่าเราอยู่ตรงไหนของเส้นทาง — ค้นหาเฉพาะช่วงใกล้ตำแหน่งล่าสุด
/// (เส้นทางวนรอบ จุดเริ่ม = จุดจบ จะไม่กระโดดไปนับว่าจบตั้งแต่ก้าวแรก)
class RouteFollower {
  RouteFollower(this.pts, {double progressM = 0})
    : _progress = progressM,
      _started = progressM > 0,
      _kx = 111320 * math.cos((pts.isEmpty ? 0 : pts.first.lat) * math.pi / 180);

  final List<RoutePt> pts;
  final double _kx;
  static const _ky = 110540.0;

  /// รัศมีที่ถือว่า "อยู่บนเส้นทาง" สำหรับขยับความคืบหน้า
  static const snapM = 50.0;
  double _progress;
  bool _started;

  double get progressM => _progress;
  double get totalM => pts.isEmpty ? 0 : pts.last.d;

  FollowFix update(double lat, double lon) {
    final px = lon * _kx, py = lat * _ky;
    // ช่วงที่ค้นหา: ก่อนเริ่ม = 300 ม. แรก, หลังเริ่ม = ย้อน 30 ม. ถึงล่วงหน้า 250 ม.
    // ถ้าไม่เจอ (เช่น GPS ขาดไปนาน) ขยายเป็นล่วงหน้า 600 ม. — ไกลกว่านั้นไม่นับ (กันตัดทางลัด)
    var (best, bestD) = _search(px, py, _started ? _progress - 30 : 0, _started ? _progress + 250 : 300);
    if (best > snapM && _started) (best, bestD) = _search(px, py, _progress - 30, _progress + 600);
    if (best <= snapM) {
      _started = true;
      if (bestD > _progress) _progress = math.min(bestD, totalM);
    }
    // ระยะห่างจากเส้นทาง = จุดที่ใกล้ที่สุดของทั้งเส้น
    final off = _search(px, py, double.negativeInfinity, double.infinity).$1;
    final first = pts.first, last = pts.last;
    return FollowFix(
      offM: off,
      progressM: _progress,
      toStartM: haversineM(lat, lon, first.lat, first.lon),
      toEndM: haversineM(lat, lon, last.lat, last.lon),
      started: _started,
    );
  }

  (double, double) _search(double px, double py, double lo, double hi) {
    var best = double.infinity;
    var bestD = _progress;
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i], b = pts[i + 1];
      if (b.d < lo || a.d > hi) continue;
      final (dist, t) = _seg(px, py, a, b);
      if (dist < best) {
        best = dist;
        bestD = a.d + (b.d - a.d) * t;
      }
    }
    return (best, bestD);
  }

  (double, double) _seg(double px, double py, RoutePt a, RoutePt b) {
    final ax = a.lon * _kx, ay = a.lat * _ky, bx = b.lon * _kx, by = b.lat * _ky;
    final dx = bx - ax, dy = by - ay;
    final len2 = dx * dx + dy * dy;
    final t = len2 == 0 ? 0.0 : (((px - ax) * dx + (py - ay) * dy) / len2).clamp(0.0, 1.0);
    final cx = ax + dx * t, cy = ay + dy * t;
    return (math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy)), t);
  }
}

enum RouteEventKind { offRoute, backOnRoute, checkpoint, overtook, ghostPassed, finished }

class RouteEvent {
  const RouteEvent(this.kind, {this.km = 0, this.gapS, this.offM = 0});
  final RouteEventKind kind;
  final int km;

  /// ส่วนต่างกับเงา (วินาที): ลบ = นำหน้า, บวก = ตามหลัง
  final int? gapS;
  final double offM;
}

/// ตัดสินเหตุการณ์ระหว่างวิ่งตามเส้นทาง (ออกนอกเส้น / เช็กพอยต์ / แซงเงา / เส้นชัย) — ไม่มีสถานะ UI
class RouteCoach {
  RouteCoach({required this.totalM, this.ghost, int checkpoint = 0, this.finished = false}) : _cp = checkpoint;

  final double totalM;
  final Ghost? ghost;
  bool finished;

  static const offM = 40.0, backM = 25.0, offFixes = 5;
  int _offCount = 0;
  bool _offAlerted = false;
  int _cp;
  int? _ahead; // 1 = นำ, -1 = ตาม, null = ยังไม่รู้
  int get checkpoint => _cp;

  /// ส่วนต่างกับเงา ณ ระยะ [progressM] ที่เวลา [activeS] (ลบ = นำหน้า)
  int? gapAt(double progressM, int activeS) {
    final g = ghost;
    if (g == null || g.samples.isEmpty || progressM < 50) return null;
    return (activeS - g.timeAt(progressM)).round();
  }

  List<RouteEvent> feed(FollowFix f, int activeS) {
    final ev = <RouteEvent>[];
    if (finished || !f.started) return ev;
    // ออกนอกเส้นทาง: เกิน 40 ม. ต่อเนื่อง 5 ครั้ง (กัน GPS แกว่ง) · กลับเข้ามาเมื่อใกล้กว่า 25 ม.
    if (f.offM > offM) {
      _offCount++;
      if (_offCount >= offFixes && !_offAlerted) {
        _offAlerted = true;
        ev.add(RouteEvent(RouteEventKind.offRoute, offM: f.offM));
      }
    } else {
      _offCount = 0;
      if (_offAlerted && f.offM < backM) {
        _offAlerted = false;
        ev.add(const RouteEvent(RouteEventKind.backOnRoute));
      }
    }
    final gap = gapAt(f.progressM, activeS);
    final km = f.progressM ~/ 1000;
    if (km > _cp && f.progressM < totalM - 100) {
      _cp = km;
      ev.add(RouteEvent(RouteEventKind.checkpoint, km: km, gapS: gap));
    }
    if (gap != null) {
      final now = gap <= -3 ? 1 : (gap >= 3 ? -1 : _ahead);
      if (_ahead == -1 && now == 1) ev.add(RouteEvent(RouteEventKind.overtook, gapS: gap));
      if (_ahead == 1 && now == -1) ev.add(RouteEvent(RouteEventKind.ghostPassed, gapS: gap));
      _ahead = now;
    }
    if (f.progressM >= totalM - 25 && f.toEndM < 35) {
      finished = true;
      ev.add(RouteEvent(RouteEventKind.finished, gapS: gap));
    }
    return ev;
  }
}

/// ดาวของการวิ่งตามเส้นทาง: 3 = ทำลายสถิติ/ชนะเงา (หรือครั้งแรก), 2 = ช้ากว่าไม่เกิน 5%, 1 = วิ่งจบ, 0 = ไม่จบและสั้นกว่า 1 นาที
int routeStars({required bool done, required int timeS, required int activeS, Ghost? ghost}) {
  if (!done) return activeS >= 60 ? 1 : 0;
  final g = ghost?.totalS ?? 0;
  if (g <= 0 || timeS < g) return 3;
  if (timeS <= g * 1.05) return 2;
  return 1;
}

// ================================================================== GPX (แชร์/นำเข้าเส้นทาง)

/// ข้อมูลที่อ่านจากไฟล์ .gpx
class ParsedGpx {
  const ParsedGpx({required this.name, required this.points, this.from, this.sport, this.times});
  final String name;
  final List<(double, double)> points;
  final String? from;
  final SportType? sport;

  /// วินาทีจากจุดแรก (null = ไฟล์ไม่มีเวลา → ไม่มีเงา)
  final List<int>? times;
}

/// เวลาในไฟล์เริ่มที่ 2000-01-01 เสมอ (ไม่บอกวัน/เวลาจริงที่ไปวิ่ง)
final _epoch = DateTime.utc(2000);

String toGpx({required String name, required List<RoutePt> pts, Ghost? ghost, String? from, SportType? sport}) {
  final b = XmlBuilder()..processing('xml', 'version="1.0" encoding="UTF-8"');
  b.element(
    'gpx',
    attributes: {
      'version': '1.1',
      'creator': 'Hunter Health',
      'xmlns': 'http://www.topografix.com/GPX/1/1',
    },
    nest: () {
      b.element(
        'metadata',
        nest: () {
          b.element('name', nest: name);
          b.element(
            'desc',
            nest: jsonEncode({
              'app': 'hunter-health',
              'v': 1,
              'from': ?from,
              'timeS': ?ghost?.totalS,
              'sport': ?sport?.code,
            }),
          );
        },
      );
      b.element(
        'trk',
        nest: () {
          b.element('name', nest: name);
          b.element(
            'trkseg',
            nest: () {
              for (final p in pts) {
                b.element(
                  'trkpt',
                  attributes: {'lat': p.lat.toStringAsFixed(6), 'lon': p.lon.toStringAsFixed(6)},
                  nest: () {
                    if (ghost != null && ghost.samples.isNotEmpty) {
                      final t = _epoch.add(Duration(seconds: ghost.timeAt(p.d).round()));
                      b.element('time', nest: t.toIso8601String());
                    }
                  },
                );
              }
            },
          );
        },
      );
    },
  );
  return b.buildDocument().toXmlString(pretty: true);
}

/// อ่าน .gpx จากแอปเรา หรือแอปวิ่งอื่น (trkpt หรือ rtept) — คืน null ถ้าไม่ใช่ไฟล์เส้นทาง
ParsedGpx? parseGpx(String text) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(text);
  } catch (_) {
    return null;
  }
  final pts = <(double, double)>[];
  final times = <DateTime?>[];
  for (final e in doc.descendants.whereType<XmlElement>()) {
    final n = e.name.local;
    if (n != 'trkpt' && n != 'rtept') continue;
    final lat = double.tryParse(e.getAttribute('lat') ?? '');
    final lon = double.tryParse(e.getAttribute('lon') ?? '');
    if (lat == null || lon == null || lat.abs() > 90 || lon.abs() > 180) continue;
    pts.add((lat, lon));
    final t = e.children.whereType<XmlElement>().where((c) => c.name.local == 'time').firstOrNull;
    times.add(t == null ? null : DateTime.tryParse(t.innerText.trim()));
  }
  if (pts.length < 2) return null;
  String? name;
  String? from;
  SportType? sport;
  for (final e in doc.descendants.whereType<XmlElement>()) {
    if (name == null && e.name.local == 'name' && e.innerText.trim().isNotEmpty) name = e.innerText.trim();
    if (e.name.local == 'desc') {
      try {
        final j = jsonDecode(e.innerText) as Map<String, dynamic>;
        if (j['app'] == 'hunter-health') {
          from = j['from'] as String?;
          final s = j['sport'] as String?;
          if (s != null) sport = SportType.fromCode(s);
        }
      } catch (_) {}
    }
  }
  final allTimed = times.every((t) => t != null);
  return ParsedGpx(
    name: name ?? 'เส้นทางนำเข้า',
    points: pts,
    from: from,
    sport: sport,
    times: allTimed ? [for (final t in times) t!.difference(times.first!).inSeconds] : null,
  );
}

/// แปลงไฟล์ที่นำเข้าเป็นเส้นทาง (ลดจุด + สร้างเงาจากเวลาในไฟล์ถ้ามี)
RouteDef routeFromGpx(ParsedGpx g, {required String id, String? fallbackFrom}) {
  final idx = simplifyIdx(g.points);
  final full = withDistances(g.points);
  Ghost? ghost;
  final t = g.times;
  if (t != null && t.last > 0) {
    final s = <(double, int)>[];
    for (var i = 0; i < full.length; i++) {
      if (s.isEmpty || i == full.length - 1 || full[i].d - s.last.$1 >= 10) s.add((full[i].d, t[i]));
    }
    ghost = Ghost(g.from ?? fallbackFrom ?? 'เพื่อน', s);
  }
  return RouteDef(
    id: id,
    name: g.name,
    sport: g.sport ?? SportType.run,
    points: [for (final i in idx) full[i]],
    createdAt: DateTime.now().toUtc(),
    fromName: g.from ?? fallbackFrom ?? 'เพื่อน',
    ghost: ghost,
  );
}
