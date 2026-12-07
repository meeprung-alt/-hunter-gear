import 'dart:math' as math;

import '../models/health_models.dart' show dayKey;

/// กติกาเกม (XP / เลเวล / ภารกิจ / ดาว) — **ตัวเลขทั้งหมดเป็นค่าตัวอย่าง** รอเจ้าของเคาะสูตรจริง
/// รวมไว้ที่เดียว แก้ที่นี่ที่เดียวทั้งแอปเปลี่ยนตาม
class GameRules {
  GameRules._();

  /// XP ต่อเลเวล (คงที่ทุกเลเวล — แบบง่ายสำหรับต้นแบบ)
  static const xpPerLevel = 500;

  static int levelOf(int xp) => 1 + math.max(0, xp) ~/ xpPerLevel;
  static int xpIntoLevel(int xp) => math.max(0, xp) % xpPerLevel;

  /// รับรางวัลภารกิจรายวัน: XP = เหรียญ × 2
  static int questXp(int coins) => coins * 2;

  /// วัดค่าสุขภาพสำเร็จ (นับครั้งแรกของแต่ละค่าในแต่ละวัน)
  static const measureXp = 5;

  /// กิจกรรม: พื้นฐาน + ทุก 10 วินาทีที่ทำตามเป้าภารกิจ + โบนัสดาว
  static int workoutXp({required int activeS, required int missionS, required int stars}) {
    if (activeS < 60) return 0;
    return 20 + missionS ~/ 10 + stars * 20;
  }

  static int workoutCoins(int stars) => stars * 10;

  /// คอมโบ: อยู่ในโซนเป้าหมายต่อเนื่องทุก 60 วินาที +1 (สูงสุด x5)
  static int combo(int streakS) => streakS <= 0 ? 0 : math.min(5, 1 + streakS ~/ 60);
}

/// ภารกิจของการออกกำลัง — เป้าคือ "เวลาในโซนหัวใจ" (เทียบกับตัวเอง ไม่ใช่แข่งความไกล)
enum Mission {
  free('ฟรีสไตล์', 'ไม่มีเป้า — ได้ดาวตามเวลาที่ออกกำลัง', minZone: 1, maxZone: 5, targetS: 30 * 60, level: 0),
  easy('เดินสบาย ๆ', 'อยู่โซน 2 ขึ้นไป ให้ครบ 10 นาที', minZone: 2, maxZone: 5, targetS: 10 * 60, level: 1),
  normal('เผาผลาญ', 'อยู่โซน 2–3 ให้ครบ 20 นาที', minZone: 2, maxZone: 3, targetS: 20 * 60, level: 2),
  hard('ท้าทายหัวใจ', 'แตะโซน 4 ขึ้นไป รวม 5 นาที (วอร์มอัพก่อนเสมอ)', minZone: 4, maxZone: 5, targetS: 5 * 60, level: 3);

  const Mission(this.label, this.desc, {required this.minZone, required this.maxZone, required this.targetS, required this.level});
  final String label, desc;
  final int minZone, maxZone, targetS;

  /// ความยาก 0–3 (ดาวบนการ์ด)
  final int level;

  static Mission fromCode(String? c) => values.firstWhere((m) => m.name == c, orElse: () => free);

  bool inTarget(int zone) => zone >= minZone && zone <= maxZone;

  /// วินาทีที่นับเป็นความคืบหน้าของภารกิจ (ฟรีสไตล์ = เวลาออกกำลังทั้งหมด)
  int progressS({required List<int> zoneSeconds, required int activeS}) {
    if (this == free) return activeS;
    var s = 0;
    for (var z = minZone; z <= maxZone; z++) {
      s += zoneSeconds[z - 1];
    }
    return s;
  }

  /// ดาว: 1 = ออกกำลังครบ 1 นาที, 2 = ได้ครึ่งเป้า, 3 = ครบเป้า
  int stars({required int progressS, required int activeS}) {
    if (activeS < 60) return 0;
    if (progressS >= targetS) return 3;
    if (progressS * 2 >= targetS) return 2;
    return 1;
  }
}

/// วันที่ติดต่อกัน (streak) จากชุดวันที่มีการเล่น (`yyyy-mm-dd`) — นับถึงวันนี้ หรือถึงเมื่อวานถ้าวันนี้ยังไม่ได้เล่น
int streakDays(Set<String> days, DateTime today) {
  var d = DateTime(today.year, today.month, today.day);
  if (!days.contains(dayKey(d))) d = d.subtract(const Duration(days: 1));
  var n = 0;
  while (days.contains(dayKey(d))) {
    n++;
    d = d.subtract(const Duration(days: 1));
  }
  return n;
}
