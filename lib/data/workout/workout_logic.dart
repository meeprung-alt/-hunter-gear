import 'package:flutter/painting.dart' show Color;

import 'workout_models.dart';

// ------------------------------------------------------------------ HR zones (TRN-09)

/// โซนหัวใจ 1–5 ตาม % ของ HRmax — ค่า HRmax เริ่มต้นเป็น "ค่าประมาณ" 220 − อายุ
class HrZones {
  const HrZones(this.hrMax);
  final int hrMax;

  factory HrZones.forAge(int age) => HrZones((220 - age).clamp(120, 220));

  /// ขอบล่างของโซน 1..5 (% HRmax)
  static const lowerPct = [0.50, 0.60, 0.70, 0.80, 0.90];

  static const names = ['วอร์มอัพ', 'เผาผลาญไขมัน', 'แอโรบิก', 'แอนแอโรบิก', 'สูงสุด'];

  static const colors = [
    Color(0xFF8A9197), // Z1 เทา
    Color(0xFF39D6FF), // Z2 ฟ้า
    Color(0xFF19E29A), // Z3 เขียว
    Color(0xFFFFB23E), // Z4 ส้ม
    Color(0xFFFF4D6D), // Z5 แดง
  ];

  /// โซนของ bpm นี้: 0 = ต่ำกว่าโซน 1, 1..5
  int zoneOf(double bpm) {
    for (var z = 5; z >= 1; z--) {
      if (bpm >= hrMax * lowerPct[z - 1]) return z;
    }
    return 0;
  }

  /// ช่วง bpm ของโซน z (1..5)
  (int, int) range(int z) {
    final lo = (hrMax * lowerPct[z - 1]).round();
    final hi = z == 5 ? hrMax : (hrMax * lowerPct[z]).round() - 1;
    return (lo, hi);
  }
}

/// ตัดสินว่า "เข้าโซนใหม่" จริงหรือยัง — ต้องอยู่โซนใหม่ต่อเนื่อง [holdSeconds] กันสั่นถี่เมื่อ HR แกว่งที่ขอบโซน
class ZoneChangeDetector {
  ZoneChangeDetector({this.holdSeconds = 10, this.cooldownSeconds = 30});
  final int holdSeconds;
  final int cooldownSeconds;

  int _announced = 0;
  int _candidate = 0;
  int _candidateSince = 0;
  int _lastAnnounceAt = -1 << 30;

  int get current => _announced;

  /// ป้อนโซนทุกวินาที (t = วินาทีนับจากเริ่ม) → คืนโซนใหม่เมื่อควรแจ้ง, ไม่งั้น null
  int? feed(int zone, int t) {
    if (zone != _candidate) {
      _candidate = zone;
      _candidateSince = t;
    }
    if (_candidate == _announced || _candidate == 0) {
      if (_candidate == 0 && t - _candidateSince >= holdSeconds) _announced = 0;
      return null;
    }
    if (t - _candidateSince < holdSeconds || t - _lastAnnounceAt < cooldownSeconds) return null;
    _announced = _candidate;
    _lastAnnounceAt = t;
    return _announced;
  }
}

// ------------------------------------------------------------------ GPS cleanup (ACT-08)

/// กรองจุด GPS: ทิ้งจุดความแม่นยำต่ำ/เก่า/ความเร็วเกินจริง, สัญญาณขาด > [gapSeconds] เริ่มช่วงใหม่ (ไม่นับระยะข้ามช่วง)
class GpsTrackBuilder {
  GpsTrackBuilder(this.sport, {this.maxAccuracyM = 25, this.gapSeconds = 30});
  final SportType sport;
  final double maxAccuracyM;
  final int gapSeconds;

  final List<TrackPoint> points = [];
  double distanceM = 0;
  int accepted = 0;
  int rejected = 0;
  int _segment = 0;

  /// วินาทีที่เคลื่อนที่จริง (ความเร็วระหว่างจุด > 0.5 ม./วิ)
  int movingS = 0;

  void restore(List<TrackPoint> pts, double dist, int acc, int rej, int moving) {
    points
      ..clear()
      ..addAll(pts);
    distanceM = dist;
    accepted = acc;
    rejected = rej;
    movingS = moving;
    _segment = pts.isEmpty ? 0 : pts.last.segment + 1; // หลังกู้คืน ถือเป็นช่วงใหม่เสมอ
  }

  /// เริ่มช่วงใหม่ (เช่น หลังกดพัก) — ไม่ลากเส้นระหว่างช่วง
  void breakSegment() {
    if (points.isNotEmpty && points.last.segment == _segment) _segment++;
  }

  /// คืน true ถ้ารับจุดนี้
  bool add(double lat, double lon, int tMs, {double? acc, double? alt, int ageMs = 0}) {
    if (acc == null || acc > maxAccuracyM || ageMs > 10000 || lat.abs() > 90 || lon.abs() > 180) {
      rejected++;
      return false;
    }
    final last = points.isEmpty ? null : points.last;
    if (last != null && last.segment == _segment) {
      final dt = (tMs - last.t) / 1000;
      if (dt <= 0) {
        rejected++;
        return false;
      }
      final d = haversineM(last.lat, last.lon, lat, lon);
      if (dt > gapSeconds) {
        _segment++;
      } else {
        if (d / dt > sport.maxSpeedMs) {
          rejected++; // กระโดด — ไม่ประดิษฐ์เส้นทาง
          return false;
        }
        // ตัด jitter ตอนยืนนิ่ง: ระยะน้อยกว่าความคลาดเคลื่อนรวม ไม่นับ
        if (d >= (acc + (last.acc ?? acc)) / 4) distanceM += d;
        if (d / dt > 0.5) movingS += dt.round();
      }
    }
    points.add(TrackPoint(lat, lon, tMs, alt: alt, acc: acc, segment: _segment));
    accepted++;
    return true;
  }
}

// ------------------------------------------------------------------ format

String fmtDuration(int s) {
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}

String fmtPace(double? sPerKm) {
  if (sPerKm == null || !sPerKm.isFinite || sPerKm <= 0 || sPerKm > 3600) return '—';
  final s = sPerKm.round();
  return "${s ~/ 60}'${(s % 60).toString().padLeft(2, '0')}\"";
}

String fmtKm(double? m) => m == null ? '—' : (m / 1000).toStringAsFixed(2);

/// แคลอรี่โดยประมาณ = MET × น้ำหนัก(กก.) × ชั่วโมงที่เคลื่อนที่
double kcalEstimate(SportType sport, double weightKg, int movingS) => sport.met * weightKg * movingS / 3600;
