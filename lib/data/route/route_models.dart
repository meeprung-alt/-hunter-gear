import 'dart:convert';
import 'dart:math' as math;

import '../workout/workout_models.dart';

/// จุดบนเส้นทาง พร้อมระยะสะสมจากจุดเริ่ม (เมตร)
class RoutePt {
  const RoutePt(this.lat, this.lon, this.d);
  final double lat, lon, d;
}

/// โปรไฟล์ "เงา": ระยะสะสม (เมตร) ↔ เวลาจากเริ่ม (วินาที) — ใช้หาว่าเงาอยู่ตรงไหน ณ เวลาหนึ่ง
class Ghost {
  const Ghost(this.name, this.samples);

  /// ชื่อเจ้าของเงา: null = ตัวเราเอง, ไม่ใช่ null = เพื่อนที่ท้ามา
  final String? name;

  /// (ระยะ m, เวลา s) เรียงตามระยะ ไม่ลดลง
  final List<(double, int)> samples;

  int get totalS => samples.isEmpty ? 0 : samples.last.$2;
  String get label => name ?? 'ตัวคุณ';

  /// เวลาที่เงาใช้ไปถึงระยะ [d]
  double timeAt(double d) {
    if (samples.isEmpty) return 0;
    if (d <= samples.first.$1) return samples.first.$2.toDouble();
    for (var i = 1; i < samples.length; i++) {
      final (d1, t1) = samples[i];
      if (d <= d1) {
        final (d0, t0) = samples[i - 1];
        final f = d1 == d0 ? 1.0 : (d - d0) / (d1 - d0);
        return t0 + (t1 - t0) * f;
      }
    }
    return samples.last.$2.toDouble();
  }

  /// ระยะที่เงาไปถึง ณ เวลา [t]
  double distanceAt(double t) {
    if (samples.isEmpty) return 0;
    if (t <= samples.first.$2) return samples.first.$1;
    for (var i = 1; i < samples.length; i++) {
      final (d1, t1) = samples[i];
      if (t <= t1) {
        final (d0, t0) = samples[i - 1];
        final f = t1 == t0 ? 1.0 : (t - t0) / (t1 - t0);
        return d0 + (d1 - d0) * f;
      }
    }
    return samples.last.$1;
  }

  Map<String, Object?> toJson() => {
    'name': name,
    's': [for (final (d, t) in samples) [double.parse(d.toStringAsFixed(1)), t]],
  };

  static Ghost? fromJson(Object? j) {
    if (j is! Map) return null;
    return Ghost(j['name'] as String?, [
      for (final s in (j['s'] as List? ?? const [])) (((s as List)[0] as num).toDouble(), (s[1] as num).toInt()),
    ]);
  }
}

/// เส้นทางที่บันทึกไว้ (ของเราเอง หรือที่เพื่อนส่งมาท้า)
class RouteDef {
  const RouteDef({
    required this.id,
    required this.name,
    required this.sport,
    required this.points,
    required this.createdAt,
    this.fromName,
    this.ghost,
    this.myBestS,
    this.attempts = 0,
  });

  final String id;
  final String name;
  final SportType sport;
  final List<RoutePt> points;
  final DateTime createdAt;

  /// ชื่อเพื่อนที่ส่งเส้นทางนี้มา (null = เส้นทางของเราเอง)
  final String? fromName;

  /// เงาที่เร็วที่สุดที่รู้ (ของเพื่อน หรือสถิติดีสุดของเรา)
  final Ghost? ghost;
  final int? myBestS;
  final int attempts;

  double get distanceM => points.isEmpty ? 0 : points.last.d;
  bool get fromFriend => fromName != null;
  bool get isLoop =>
      points.length > 2 && haversineM(points.first.lat, points.first.lon, points.last.lat, points.last.lon) < 60;

  RouteDef copyWith({String? name, Ghost? ghost, int? myBestS, int? attempts}) => RouteDef(
    id: id,
    name: name ?? this.name,
    sport: sport,
    points: points,
    createdAt: createdAt,
    fromName: fromName,
    ghost: ghost ?? this.ghost,
    myBestS: myBestS ?? this.myBestS,
    attempts: attempts ?? this.attempts,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'name': name,
    'created': createdAt.toUtc().millisecondsSinceEpoch,
    'data': jsonEncode({
      'sport': sport.code,
      'pts': [
        for (final p in points) [double.parse(p.lat.toStringAsFixed(6)), double.parse(p.lon.toStringAsFixed(6))],
      ],
      'from': fromName,
      'ghost': ghost?.toJson(),
      'best': myBestS,
      'attempts': attempts,
    }),
  };

  factory RouteDef.fromRow(Map<String, Object?> r) {
    final d = jsonDecode(r['data'] as String) as Map<String, dynamic>;
    return RouteDef(
      id: r['id'] as String,
      name: r['name'] as String? ?? 'เส้นทาง',
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created'] as int, isUtc: true),
      sport: SportType.fromCode(d['sport'] as String? ?? 'RUN'),
      points: withDistances([
        for (final p in (d['pts'] as List)) (((p as List)[0] as num).toDouble(), (p[1] as num).toDouble()),
      ]),
      fromName: d['from'] as String?,
      ghost: Ghost.fromJson(d['ghost']),
      myBestS: d['best'] as int?,
      attempts: d['attempts'] as int? ?? 0,
    );
  }
}

/// ใส่ระยะสะสมให้แต่ละจุด
List<RoutePt> withDistances(List<(double, double)> latLon) {
  final out = <RoutePt>[];
  var d = 0.0;
  for (var i = 0; i < latLon.length; i++) {
    if (i > 0) d += haversineM(latLon[i - 1].$1, latLon[i - 1].$2, latLon[i].$1, latLon[i].$2);
    out.add(RoutePt(latLon[i].$1, latLon[i].$2, d));
  }
  return out;
}

/// ตำแหน่งบนเส้นทางที่ระยะ [d] (ใช้วางจุดเงาบนแผนที่)
(double, double) pointAt(List<RoutePt> pts, double d) {
  if (pts.isEmpty) return (0, 0);
  if (d <= 0) return (pts.first.lat, pts.first.lon);
  for (var i = 1; i < pts.length; i++) {
    if (d <= pts[i].d) {
      final a = pts[i - 1], b = pts[i];
      final f = b.d == a.d ? 1.0 : (d - a.d) / (b.d - a.d);
      return (a.lat + (b.lat - a.lat) * f, a.lon + (b.lon - a.lon) * f);
    }
  }
  return (pts.last.lat, pts.last.lon);
}

/// ระยะ (เมตร) ในระนาบท้องถิ่น — พอสำหรับระยะไม่กี่กิโลเมตร
class _Local {
  _Local(double lat0) : kx = 111320 * math.cos(lat0 * math.pi / 180), ky = 110540;
  final double kx, ky;
}

/// ลดจำนวนจุด (Douglas–Peucker) โดยคลาดไม่เกิน [toleranceM] เมตร — เก็บจุดแรก/สุดท้ายเสมอ
List<int> simplifyIdx(List<(double, double)> pts, {double toleranceM = 4}) {
  if (pts.length < 3) return [for (var i = 0; i < pts.length; i++) i];
  final l = _Local(pts.first.$1);
  final keep = List<bool>.filled(pts.length, false)
    ..[0] = true
    ..[pts.length - 1] = true;
  final stack = <(int, int)>[(0, pts.length - 1)];
  while (stack.isNotEmpty) {
    final (a, b) = stack.removeLast();
    final ax = pts[a].$2 * l.kx, ay = pts[a].$1 * l.ky, bx = pts[b].$2 * l.kx, by = pts[b].$1 * l.ky;
    var maxD = -1.0;
    var idx = -1;
    for (var i = a + 1; i < b; i++) {
      final d = _segDist(pts[i].$2 * l.kx, pts[i].$1 * l.ky, ax, ay, bx, by).$1;
      if (d > maxD) {
        maxD = d;
        idx = i;
      }
    }
    if (idx >= 0 && maxD > toleranceM) {
      keep[idx] = true;
      stack
        ..add((a, idx))
        ..add((idx, b));
    }
  }
  return [for (var i = 0; i < pts.length; i++) if (keep[i]) i];
}

/// ระยะจากจุดถึงเส้นตรง และสัดส่วนตำแหน่งที่ฉายลง (0–1)
(double, double) _segDist(double px, double py, double ax, double ay, double bx, double by) {
  final dx = bx - ax, dy = by - ay;
  final len2 = dx * dx + dy * dy;
  var t = len2 == 0 ? 0.0 : ((px - ax) * dx + (py - ay) * dy) / len2;
  t = t.clamp(0.0, 1.0);
  final cx = ax + dx * t, cy = ay + dy * t;
  return (math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy)), t);
}

/// สร้างเส้นทาง + เงา จากจุด GPS ของกิจกรรม (ทุกช่วงต่อกันเป็นเส้นเดียว)
(List<RoutePt>, Ghost) routeFromTrack(List<TrackPoint> track, {double toleranceM = 4}) {
  final ll = [for (final p in track) (p.lat, p.lon)];
  final idx = simplifyIdx(ll, toleranceM: toleranceM);
  final full = withDistances(ll); // ระยะสะสมจากทุกจุด (ไม่ใช่จุดที่ลดแล้ว) → เวลาเงาแม่น
  final pts = [for (final i in idx) RoutePt(ll[i].$1, ll[i].$2, full[i].d)];
  // เวลาเงา = เวลาที่เคลื่อนที่จริง: ไม่นับช่วงพัก (ระหว่างช่วง segment ที่ต่างกัน)
  final samples = <(double, int)>[];
  var activeMs = 0;
  for (var i = 0; i < track.length; i++) {
    if (i > 0 && track[i].segment == track[i - 1].segment) activeMs += track[i].t - track[i - 1].t;
    if (i == 0 || i == track.length - 1 || full[i].d - samples.last.$1 >= 10) {
      samples.add((full[i].d, (activeMs / 1000).round()));
    }
  }
  return (pts, Ghost(null, samples));
}

/// ตัดช่วงต้น/ท้าย [cutM] เมตรออกก่อนแชร์ (ไม่เผยตำแหน่งบ้าน — PRD SAFE-04) และเลื่อนเวลาเงาให้เริ่มที่ 0
(List<RoutePt>, Ghost?) trimForShare(List<RoutePt> pts, Ghost? ghost, {double cutM = 200}) {
  final total = pts.isEmpty ? 0.0 : pts.last.d;
  if (total < cutM * 2 + 200) return (pts, ghost); // สั้นเกินจะตัด — ผู้ใช้จะถูกเตือนที่หน้าแชร์
  final start = cutM, end = total - cutM;
  final ll = <(double, double)>[pointAt(pts, start)];
  for (final p in pts) {
    if (p.d > start && p.d < end) ll.add((p.lat, p.lon));
  }
  ll.add(pointAt(pts, end));
  Ghost? g;
  if (ghost != null && ghost.samples.isNotEmpty) {
    final ts = ghost.timeAt(start), te = ghost.timeAt(end);
    final s = <(double, int)>[(0, 0)];
    for (final (d, t) in ghost.samples) {
      if (d > start && d < end) s.add((d - start, (t - ts).round()));
    }
    s.add((end - start, (te - ts).round()));
    g = Ghost(ghost.name, s);
  }
  return (withDistances(ll), g);
}

String fmtClock(int s) {
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, ss = s % 60;
  return h > 0
      ? '$h:${m.toString().padLeft(2, '0')}:${ss.toString().padLeft(2, '0')}'
      : '$m:${ss.toString().padLeft(2, '0')}';
}
