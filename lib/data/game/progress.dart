import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/health_models.dart' show dayKey;
import 'game_rules.dart';

/// ความก้าวหน้าของผู้เล่น (XP / เลเวล / เหรียญ / วันติดต่อกัน) — เก็บในเครื่อง
///
/// ⚠️ ต้นแบบ: ให้รางวัลในเครื่อง ไม่ผ่านการตรวจ — เมื่อต่อ GO HUNTER ต้องให้เซิร์ฟเวอร์เป็นผู้ให้ XP/เหรียญ
class PlayerProgress {
  const PlayerProgress({this.xp = 0, this.coins = 0, this.streak = 0, this.playedToday = false});
  final int xp, coins, streak;
  final bool playedToday;

  int get level => GameRules.levelOf(xp);
  int get xpIntoLevel => GameRules.xpIntoLevel(xp);
  double get levelProgress => xpIntoLevel / GameRules.xpPerLevel;
}

/// ผลการให้รางวัล — ใช้แสดง "+XP" / "LEVEL UP"
class Award {
  const Award({required this.xp, required this.coins, required this.levelBefore, required this.levelAfter});
  final int xp, coins, levelBefore, levelAfter;
  bool get levelUp => levelAfter > levelBefore;
  bool get none => xp == 0 && coins == 0;
  static const zero = Award(xp: 0, coins: 0, levelBefore: 0, levelAfter: 0);
}

class ProgressStore {
  static const _kXp = 'hunter_xp';
  static const _kCoins = 'hunter_coins'; // ใช้ร่วมกับ QuestStore
  static const _kAwarded = 'hunter_xp_awarded';
  static const _kDays = 'hunter_active_days';

  Future<PlayerProgress> load() async {
    final p = await SharedPreferences.getInstance();
    final days = (p.getStringList(_kDays) ?? const []).toSet();
    final now = DateTime.now();
    return PlayerProgress(
      xp: p.getInt(_kXp) ?? 0,
      coins: p.getInt(_kCoins) ?? 0,
      streak: streakDays(days, now),
      playedToday: days.contains(dayKey(now)),
    );
  }

  /// ให้รางวัลครั้งเดียวต่อ [id] (idempotent) — คืน `null` ถ้าเคยให้แล้ว
  Future<Award?> award(String id, {required int xp, int coins = 0}) async {
    final p = await SharedPreferences.getInstance();
    final done = (p.getStringList(_kAwarded) ?? const []).toList();
    if (done.contains(id)) return null;
    // เก็บแค่ 400 รายการล่าสุด กันไฟล์ prefs โตไม่หยุด
    done.add(id);
    if (done.length > 400) done.removeRange(0, done.length - 400);
    final before = p.getInt(_kXp) ?? 0;
    await p.setStringList(_kAwarded, done);
    await p.setInt(_kXp, before + xp);
    if (coins != 0) await p.setInt(_kCoins, (p.getInt(_kCoins) ?? 0) + coins);
    final days = (p.getStringList(_kDays) ?? const []).toSet()..add(dayKey(DateTime.now()));
    final keep = days.toList()..sort();
    await p.setStringList(_kDays, keep.length > 120 ? keep.sublist(keep.length - 120) : keep);
    return Award(
      xp: xp,
      coins: coins,
      levelBefore: GameRules.levelOf(before),
      levelAfter: GameRules.levelOf(before + xp),
    );
  }
}

class ProgressNotifier extends AsyncNotifier<PlayerProgress> {
  final _store = ProgressStore();

  @override
  Future<PlayerProgress> build() => _store.load();

  Future<Award> award(String id, {required int xp, int coins = 0}) async {
    final a = await _store.award(id, xp: xp, coins: coins);
    ref.invalidateSelf();
    return a ?? Award.zero;
  }

  /// เรียกเมื่อเหรียญเปลี่ยนจากที่อื่น (เช่น รับรางวัลภารกิจ)
  void refresh() => ref.invalidateSelf();
}

final progressProvider = AsyncNotifierProvider<ProgressNotifier, PlayerProgress>(ProgressNotifier.new);
