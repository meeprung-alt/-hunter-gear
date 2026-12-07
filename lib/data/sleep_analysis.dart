import 'dart:math';

import 'models/health_models.dart';

/// ช่วงต่อเนื่องของการนอนช่วงหนึ่ง (ใช้วาด hypnogram)
class SleepSegment {
  const SleepSegment(this.stage, this.startMinute, this.minutes);
  final SleepStage stage;

  /// นาทีนับจากเริ่มนอน
  final int startMinute;
  final int minutes;
}

class SleepTip {
  const SleepTip(this.title, this.detail, {this.good = false});
  final String title;
  final String detail;

  /// true = คำชม (สิ่งที่ทำได้ดี), false = สิ่งที่ควรปรับ
  final bool good;
}

/// ผลวิเคราะห์การนอนหนึ่งคืน — เน้นหลับลึก
class SleepAnalysis {
  const SleepAnalysis({
    required this.session,
    required this.segments,
    required this.stageMinutes,
    required this.score,
    required this.parts,
    required this.asleepMinutes,
    required this.timeInBedMinutes,
    required this.efficiency,
    required this.latencyToDeep,
    required this.longestDeep,
    required this.deepFirstHalfPct,
    required this.deepBlocks,
    required this.tips,
  });

  final SleepSession session;
  final List<SleepSegment> segments;
  final Map<SleepStage, int> stageMinutes;

  /// คะแนนการนอน 0–100
  final int score;

  /// คะแนนย่อย 0–100: ระยะเวลา, หลับลึก, ประสิทธิภาพ, ความต่อเนื่อง, REM
  final Map<String, int> parts;
  final int asleepMinutes;
  final int timeInBedMinutes;

  /// เวลาหลับจริง / เวลาบนเตียง (0–1)
  final double efficiency;

  /// นาทีจนถึงหลับลึกครั้งแรก
  final int? latencyToDeep;

  /// ช่วงหลับลึกต่อเนื่องที่นานที่สุด (นาที)
  final int longestDeep;

  /// สัดส่วนหลับลึกที่อยู่ในครึ่งแรกของคืน (0–1) — ปกติร่างกายหลับลึกมากในช่วงต้นคืน
  final double? deepFirstHalfPct;

  /// จำนวนช่วงหลับลึก (ประมาณจำนวนรอบการนอนที่ได้หลับลึก)
  final int deepBlocks;
  final List<SleepTip> tips;

  int minutes(SleepStage s) => stageMinutes[s] ?? 0;
  double pct(SleepStage s) => asleepMinutes == 0 ? 0 : minutes(s) / asleepMinutes;

  String get label => score >= 85
      ? 'หลับดีมาก'
      : score >= 70
      ? 'หลับดี'
      : score >= 55
      ? 'พอใช้'
      : 'ควรปรับปรุง';
}

/// ช่วงที่แนะนำ (ผู้ใหญ่): หลับลึก 15–25%, REM 20–25%, ตื้น 45–60%
class SleepTargets {
  static const deep = (min: 0.15, max: 0.25);
  static const rem = (min: 0.20, max: 0.25);
  static const light = (min: 0.45, max: 0.60);
}

class SleepAnalyzer {
  /// แตกกราฟการนอนเป็นช่วงต่อเนื่อง
  static List<SleepSegment> segments(SleepSession s) {
    final line = s.line;
    if (line == null || line.isEmpty) return const [];
    final out = <SleepSegment>[];
    SleepStage? cur;
    var start = 0, len = 0;
    for (var i = 0; i < line.length; i++) {
      final st = s.stageAt(i);
      if (st == null) continue;
      if (st == cur) {
        len++;
      } else {
        if (cur != null) out.add(SleepSegment(cur, start * s.unitMinutes, len * s.unitMinutes));
        cur = st;
        start = i;
        len = 1;
      }
    }
    if (cur != null) out.add(SleepSegment(cur, start * s.unitMinutes, len * s.unitMinutes));
    return out;
  }

  static SleepAnalysis analyze(SleepSession s, {List<SleepSession> history = const [], double goalHours = 8}) {
    final segs = segments(s);

    // นาทีต่อช่วง: ใช้จากกราฟถ้ามี ไม่งั้นใช้ตัวเลขสรุปจากสายรัด
    final stage = <SleepStage, int>{};
    if (segs.isNotEmpty) {
      for (final g in segs) {
        stage[g.stage] = (stage[g.stage] ?? 0) + g.minutes;
      }
    } else {
      stage[SleepStage.deep] = s.deepMinutes;
      stage[SleepStage.light] = s.lightMinutes;
      stage[SleepStage.awake] = s.awakeMinutes;
    }
    final awake = stage[SleepStage.awake] ?? 0;
    final deep = stage[SleepStage.deep] ?? 0;
    final rem = stage[SleepStage.rem] ?? 0;
    final asleep = max(1, (stage.values.fold(0, (a, b) => a + b)) - awake);
    final inBed = s.start != null && s.end != null && s.end!.isAfter(s.start!)
        ? max(asleep + awake, s.end!.difference(s.start!).inMinutes)
        : asleep + awake;
    final efficiency = inBed == 0 ? 0.0 : (asleep / inBed).clamp(0.0, 1.0);

    // หลับลึก: ครั้งแรก, ยาวสุด, จำนวนช่วง, สัดส่วนในครึ่งแรกของคืน
    final deepSegs = segs.where((g) => g.stage == SleepStage.deep).toList();
    final latency = s.firstDeepMinutes ?? (deepSegs.isEmpty ? null : deepSegs.first.startMinute);
    final longestDeep = deepSegs.isEmpty ? 0 : deepSegs.map((g) => g.minutes).reduce(max);
    double? firstHalf;
    if (deepSegs.isNotEmpty && deep > 0) {
      final total = segs.last.startMinute + segs.last.minutes;
      final half = total / 2;
      var early = 0.0;
      for (final g in deepSegs) {
        final end = g.startMinute + g.minutes;
        early += max(0, min(end, half) - g.startMinute);
      }
      firstHalf = (early / deep).clamp(0.0, 1.0);
    }
    // ช่วงหลับลึกที่ห่างกันน้อยกว่า 10 นาทีนับเป็นช่วงเดียว (สายรัดอาจสลับลึก/ตื้นถี่ ๆ)
    var blocks = 0;
    int? lastEnd;
    for (final g in deepSegs) {
      if (lastEnd == null || g.startMinute - lastEnd >= 10) blocks++;
      lastEnd = g.startMinute + g.minutes;
    }

    // คะแนน
    final hours = asleep / 60;
    final durationScore = hours < 7
        ? (hours / 7 * 100)
        : hours <= 9
        ? 100.0
        : max(0.0, 100 - (hours - 9) * 25);
    final deepPct = deep / asleep;
    final deepScore = (deepPct / 0.20 * 100).clamp(0.0, 100.0);
    final effScore = efficiency >= 0.9 ? 100.0 : (efficiency / 0.9 * 100).clamp(0.0, 100.0);
    final wakeups = s.wakeCount;
    final contScore = (100 - wakeups * 15 - max(0, awake - 20) * 0.5).clamp(0.0, 100.0);
    final parts = <String, int>{
      'ระยะเวลา': durationScore.round(),
      'หลับลึก': deepScore.round(),
      'ประสิทธิภาพ': effScore.round(),
      'ความต่อเนื่อง': contScore.round(),
    };
    final w = <String, double>{'ระยะเวลา': 0.35, 'หลับลึก': 0.30, 'ประสิทธิภาพ': 0.15, 'ความต่อเนื่อง': 0.10};
    if (s.precise) {
      final remPct = rem / asleep;
      parts['REM'] = (remPct / 0.20 * 100).clamp(0.0, 100.0).round();
      w['REM'] = 0.10;
    }
    final totalW = w.values.fold(0.0, (a, b) => a + b);
    final score = (parts.entries.fold(0.0, (a, e) => a + e.value * w[e.key]!) / totalW).round();

    final analysis = SleepAnalysis(
      session: s,
      segments: segs,
      stageMinutes: stage,
      score: score,
      parts: parts,
      asleepMinutes: asleep,
      timeInBedMinutes: inBed,
      efficiency: efficiency,
      latencyToDeep: latency,
      longestDeep: longestDeep,
      deepFirstHalfPct: firstHalf,
      deepBlocks: blocks,
      tips: const [],
    );
    return SleepAnalysis(
      session: s,
      segments: segs,
      stageMinutes: stage,
      score: score,
      parts: parts,
      asleepMinutes: asleep,
      timeInBedMinutes: inBed,
      efficiency: efficiency,
      latencyToDeep: latency,
      longestDeep: longestDeep,
      deepFirstHalfPct: firstHalf,
      deepBlocks: blocks,
      tips: tipsFor(analysis, history: history, goalHours: goalHours),
    );
  }

  /// ความสม่ำเสมอของเวลาเข้านอน: ส่วนเบี่ยงเบนมาตรฐาน (นาที) — ต่ำกว่า 30 = สม่ำเสมอดี
  static double? bedtimeSpread(List<SleepSession> nights) {
    final mins = [
      for (final n in nights)
        if (n.start != null) _clockMinutes(n.start!),
    ];
    if (mins.length < 3) return null;
    final m = mins.reduce((a, b) => a + b) / mins.length;
    final v = mins.map((x) => (x - m) * (x - m)).reduce((a, b) => a + b) / mins.length;
    return sqrt(v);
  }

  /// เวลาเข้านอนเฉลี่ย (นาทีนับจากเที่ยงคืน; ค่าหลังเที่ยงคืนเป็นบวก ก่อนเที่ยงคืนเป็นลบ)
  static double? averageBedtime(List<SleepSession> nights) {
    final mins = [
      for (final n in nights)
        if (n.start != null) _clockMinutes(n.start!),
    ];
    if (mins.isEmpty) return null;
    return mins.reduce((a, b) => a + b) / mins.length;
  }

  /// เวลาเข้านอนที่แนะนำ = เวลาตื่นเฉลี่ย − เป้าการนอน − 15 นาที (เผื่อเวลาหลับ)
  static DateTime? suggestedBedtime(List<SleepSession> nights, double goalHours) {
    final wakes = [
      for (final n in nights)
        if (n.end != null) n.end!.hour * 60 + n.end!.minute,
    ];
    if (wakes.isEmpty) return null;
    final avgWake = wakes.reduce((a, b) => a + b) / wakes.length;
    var bed = avgWake - goalHours * 60 - 15;
    while (bed < 0) {
      bed += 24 * 60;
    }
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, bed ~/ 60, (bed % 60).round());
  }

  // 21:00 → -180, 00:30 → 30 (ให้การเฉลี่ยข้ามเที่ยงคืนถูกต้อง)
  static double _clockMinutes(DateTime t) {
    final m = t.hour * 60 + t.minute;
    return (m >= 12 * 60 ? m - 24 * 60 : m).toDouble();
  }

  /// คำแนะนำแบบกฎ (ไม่ต้องใช้ AI) — เน้นหลับลึก
  static List<SleepTip> tipsFor(SleepAnalysis a, {List<SleepSession> history = const [], double goalHours = 8}) {
    final tips = <SleepTip>[];
    final deepPct = a.pct(SleepStage.deep);
    if (deepPct < SleepTargets.deep.min) {
      tips.add(
        const SleepTip(
          'เพิ่มการหลับลึก',
          'ออกกำลังกายแบบแอโรบิก 20–30 นาทีในช่วงบ่าย (ไม่ใกล้เวลานอนเกิน 3 ชม.) · ตั้งห้องให้เย็น 24–26°C · '
              'งดคาเฟอีนหลังเที่ยง และงดแอลกอฮอล์ก่อนนอน ซึ่งทำให้หลับลึกน้อยลง',
        ),
      );
    } else {
      tips.add(
        SleepTip(
          'หลับลึกได้ดี',
          'หลับลึก ${a.minutes(SleepStage.deep)} นาที (${(deepPct * 100).round()}%) อยู่ในช่วงที่แนะนำ 15–25% รักษากิจวัตรนี้ไว้',
          good: true,
        ),
      );
    }
    if ((a.latencyToDeep ?? 0) > 45) {
      tips.add(
        SleepTip(
          'เข้าสู่หลับลึกช้า (${a.latencyToDeep} นาที)',
          'ลองผ่อนคลาย 30 นาทีก่อนนอน: หรี่ไฟ งดจอ หายใจช้า 4-7-8 หรืออาบน้ำอุ่นก่อนนอน 1–2 ชม. ช่วยให้อุณหภูมิร่างกายลดลงและหลับลึกเร็วขึ้น',
        ),
      );
    }
    if ((a.deepFirstHalfPct ?? 1) < 0.5) {
      tips.add(
        const SleepTip(
          'หลับลึกช่วงต้นคืนน้อย',
          'ปกติร่างกายหลับลึกมากในช่วง 3 ชั่วโมงแรก ถ้ากินมื้อหนักหรือดื่มก่อนนอน การหลับลึกจะถูกเลื่อนออกไป ลองกินมื้อเย็นให้เสร็จก่อนนอน 3 ชม.',
        ),
      );
    }
    if (a.session.wakeCount >= 3) {
      tips.add(
        SleepTip(
          'ตื่นกลางดึก ${a.session.wakeCount} ครั้ง',
          'ลดน้ำดื่ม 1–2 ชม. ก่อนนอน · ทำห้องให้มืดและเงียบ (ผ้าม่านทึบ/ที่อุดหู) · ถ้าตื่นแล้วหลับต่อไม่ได้ใน 20 นาที ให้ลุกทำกิจกรรมเบา ๆ แสงสลัว',
        ),
      );
    }
    final shortBy = (goalHours * 60 - a.asleepMinutes).round();
    if (shortBy >= 30) {
      tips.add(
        SleepTip(
          'นอนน้อยกว่าเป้า $shortBy นาที',
          'เข้านอนเร็วขึ้นทีละ 15 นาทีต่อคืน จนถึงเป้า ${goalHours.toStringAsFixed(0)} ชั่วโมง — การนอนให้พอเป็นพื้นฐานของการหลับลึก',
        ),
      );
    }
    final spread = bedtimeSpread([...history, a.session]);
    if (spread != null && spread > 45) {
      tips.add(
        SleepTip(
          'เวลาเข้านอนไม่สม่ำเสมอ (คลาด ±${spread.round()} นาที)',
          'เข้านอนและตื่นเวลาเดิมทุกวัน รวมวันหยุด ช่วยให้นาฬิกาชีวิตคงที่และหลับลึกได้ดีขึ้น',
        ),
      );
    }
    if (a.efficiency < 0.85) {
      tips.add(
        SleepTip(
          'ประสิทธิภาพการนอน ${(a.efficiency * 100).round()}%',
          'ใช้เตียงสำหรับนอนเท่านั้น ไม่เล่นมือถือบนเตียง และขึ้นเตียงเมื่อง่วงจริง',
        ),
      );
    }
    return tips;
  }
}

/// ข้อมูลการนอนแบบละเอียดสำหรับส่งให้ AI (ไม่ส่งกราฟดิบ ส่งเฉพาะค่าสรุป)
String buildSleepContext(List<SleepAnalysis> nights, {double goalHours = 8}) {
  String hm(DateTime? t) =>
      t == null ? '-' : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  String pct(double v) => '${(v * 100).round()}%';
  final b = StringBuffer()
    ..writeln(
      '## การนอนแบบละเอียด ${nights.length} คืนล่าสุด (ล่าสุดอยู่ล่างสุด) · เป้า ${goalHours.toStringAsFixed(0)} ชม.',
    )
    ..writeln(
      'วันที่ | เข้านอน | ตื่น | หลับจริง(นาที) | ลึก | ตื้น | REM | ตื่นกลางดึก(นาที/ครั้ง) | '
      'หลับลึก% | REM% | ถึงหลับลึกครั้งแรก(นาที) | หลับลึกยาวสุด(นาที) | หลับลึกช่วงครึ่งแรก% | ประสิทธิภาพ | คะแนน',
    );
  for (final a in nights) {
    final s = a.session;
    b.writeln(
      [
        '${s.date.year}-${s.date.month.toString().padLeft(2, '0')}-${s.date.day.toString().padLeft(2, '0')}',
        hm(s.start),
        hm(s.end),
        a.asleepMinutes,
        a.minutes(SleepStage.deep),
        a.minutes(SleepStage.light),
        s.precise ? a.minutes(SleepStage.rem) : '-',
        '${a.minutes(SleepStage.awake)}/${s.wakeCount}',
        pct(a.pct(SleepStage.deep)),
        s.precise ? pct(a.pct(SleepStage.rem)) : '-',
        a.latencyToDeep ?? '-',
        a.longestDeep,
        a.deepFirstHalfPct == null ? '-' : pct(a.deepFirstHalfPct!),
        pct(a.efficiency),
        a.score,
      ].join(' | '),
    );
  }
  final spread = SleepAnalyzer.bedtimeSpread([for (final a in nights) a.session]);
  if (spread != null) b.writeln('ความคลาดเคลื่อนเวลาเข้านอน: ±${spread.round()} นาที');
  b.writeln('ช่วงที่แนะนำ: หลับลึก 15–25%, REM 20–25%, ประสิทธิภาพ ≥85%');
  return b.toString();
}
