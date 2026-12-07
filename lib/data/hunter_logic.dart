import 'health_summary.dart';
import 'models/health_models.dart';

/// Hunter Score 0–100 (HUNTER-HEALTH-HANDOFF ข้อ 6 — สูตรเริ่มต้น รอเจ้าของเคาะ)
/// ก้าว 50% (เต็มที่ 10,000) + นอน 30% (เต็มที่ 7–9 ชม.) + หัวใจขณะพัก 20%
/// ข้อมูลตัวไหนไม่มี ให้กระจายน้ำหนักไปตัวที่มี
///
/// เมื่อย้ายเข้า GO HUNTER: สูตรนี้ต้องคิดฝั่งเซิร์ฟเวอร์ (GET /health/day) — ฝั่งแอปใช้แค่แสดงผล
class HunterScore {
  const HunterScore({required this.score, required this.parts, this.delta});

  final int score;

  /// คะแนนย่อย 0–100: {'ก้าว': 68, 'การนอน': 100, 'หัวใจขณะพัก': 80}
  final Map<String, int> parts;

  /// ต่างจากเมื่อวานกี่คะแนน (null = เมื่อวานไม่มีข้อมูล)
  final int? delta;
}

class HunterLogic {
  static const stepFull = 10000;
  static const _wSteps = 0.5, _wSleep = 0.3, _wHr = 0.2;

  static int? stepsPart(int? steps) => steps == null ? null : (steps / stepFull * 100).clamp(0, 100).round();

  /// 7–9 ชม. = เต็ม, น้อยกว่า 7 ลดตามสัดส่วน, เกิน 9 ลด 25 คะแนน/ชม.
  static int? sleepPart(SleepSession? s) {
    if (s == null || s.totalMinutes <= 0) return null;
    final h = s.hours;
    if (h < 7) return (h / 7 * 100).round();
    if (h <= 9) return 100;
    return (100 - (h - 9) * 25).clamp(0, 100).round();
  }

  /// HR ขณะพัก ≤55 = เต็ม, ≥95 = 0 (เส้นตรงระหว่างนั้น)
  static int? restingHrPart(double? rhr) => rhr == null ? null : ((95 - rhr) / 40 * 100).clamp(0, 100).round();

  static int? _raw(DaySummary d) {
    final parts = _parts(d);
    if (parts.isEmpty) return null;
    final w = {'ก้าว': _wSteps, 'การนอน': _wSleep, 'หัวใจขณะพัก': _wHr};
    final totalW = parts.keys.fold(0.0, (a, k) => a + w[k]!);
    return (parts.entries.fold(0.0, (a, e) => a + e.value * w[e.key]!) / totalW).round();
  }

  static Map<String, int> _parts(DaySummary d) => {
    if (stepsPart(d.steps) case final v?) 'ก้าว': v,
    if (sleepPart(d.sleep) case final v?) 'การนอน': v,
    if (restingHrPart(d.restingHr) case final v?) 'หัวใจขณะพัก': v,
  };

  static HunterScore? score(DaySummary day, {DaySummary? previous}) {
    final s = _raw(day);
    if (s == null) return null;
    final prev = previous == null ? null : _raw(previous);
    return HunterScore(score: s, parts: _parts(day), delta: prev == null ? null : s - prev);
  }

  /// ข้อความสรุปจากชุดประโยคสำเร็จรูป (ยังไม่ใช้ AI ตามข้อกำหนด) — ห้ามวินิจฉัยโรค
  static ({String title, String body}) coachSummary(
    DaySummary day, {
    required List<DaySummary> history,
    required UserProfile profile,
    HunterScore? score,
  }) {
    if (score == null) {
      return (title: 'ยังไม่มีข้อมูลของวันนี้', body: 'เชื่อมสายรัดแล้วซิงก์ข้อมูล เพื่อดูคะแนนและภารกิจของวันนี้');
    }
    final title = switch (score.score) {
      >= 80 => 'ฟิตและพักผ่อนพอ',
      >= 60 => 'วันนี้ไปได้ดี',
      >= 40 => 'ค่อย ๆ เพิ่มอีกนิด',
      _ => 'วันนี้เน้นพักฟื้น',
    };

    final lines = <String>[];
    final s = day.sleep;
    if (s != null) {
      var line = 'เมื่อคืนนอนได้ ${s.totalMinutes ~/ 60} ชม. ${s.totalMinutes % 60} นาที';
      final past = history.map((d) => d.sleep?.totalMinutes).whereType<int>().toList();
      if (past.length >= 3) {
        final avg = past.reduce((a, b) => a + b) / past.length;
        final diff = (s.totalMinutes - avg).round();
        if (diff >= 10) {
          line += ' มากกว่าค่าเฉลี่ยของคุณ $diff นาที';
        } else if (diff <= -10) {
          line += ' น้อยกว่าค่าเฉลี่ยของคุณ ${-diff} นาที';
        }
      }
      lines.add(line);
    }

    final goal = profile.stepGoal;
    final steps = day.steps ?? 0;
    if (steps >= goal) {
      lines.add('เดินครบเป้า ${_fmt(goal)} ก้าวแล้ว เยี่ยมมาก');
    } else {
      lines.add('เดินอีก ${_fmt(goal - steps)} ก้าวจะครบเป้าและรับเหรียญเพิ่ม');
    }

    final baseRhr = mean(history.map((d) => d.restingHr).whereType<double>().toList());
    if (day.restingHr != null && baseRhr != null && day.restingHr! - baseRhr >= 5) {
      lines.add('หัวใจขณะพักสูงกว่าปกติของคุณเล็กน้อย คืนนี้ลองเข้านอนเร็วขึ้น');
    } else if ((day.stress ?? 0) >= 60) {
      lines.add('ระดับความเครียดค่อนข้างสูง ลองพักหายใจช้า ๆ สัก 5 นาที');
    }
    return (title: title, body: lines.join(' '));
  }

  static String _fmt(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }

  // ---------------------------------------------------------------- quests

  /// ภารกิจรายวัน — ตัวเลขเป็นตัวอย่างจากภาพร่าง รอเจ้าของเคาะ
  static const quests = [
    QuestDef(id: 'walk_5k', title: 'เดิน 5,000 ก้าว', reward: 20, target: 5000, kind: QuestKind.steps),
    QuestDef(id: 'sleep_7h', title: 'นอนครบ 7 ชั่วโมง', reward: 10, target: 420, kind: QuestKind.sleepMinutes),
    QuestDef(id: 'walk_10k', title: 'เดิน 10,000 ก้าว', reward: 30, target: 10000, kind: QuestKind.steps),
  ];

  static List<QuestStatus> questStatus(DaySummary day, Set<String> claimed) => [
    for (final q in quests)
      QuestStatus(
        def: q,
        current: switch (q.kind) {
          QuestKind.steps => day.steps ?? 0,
          QuestKind.sleepMinutes => day.sleep?.totalMinutes ?? 0,
        },
        claimed: claimed.contains(q.id),
      ),
  ];

  static int claimableCoins(List<QuestStatus> list) =>
      list.where((q) => q.done && !q.claimed).fold(0, (a, q) => a + q.def.reward);
}

enum QuestKind { steps, sleepMinutes }

class QuestDef {
  const QuestDef({
    required this.id,
    required this.title,
    required this.reward,
    required this.target,
    required this.kind,
  });
  final String id;
  final String title;
  final int reward;
  final int target;
  final QuestKind kind;
}

class QuestStatus {
  const QuestStatus({required this.def, required this.current, required this.claimed});
  final QuestDef def;
  final int current;
  final bool claimed;

  bool get done => current >= def.target;
  double get progress => (current / def.target).clamp(0, 1);
}
