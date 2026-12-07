import 'package:shared_preferences/shared_preferences.dart';

import 'models/health_models.dart';

/// เก็บภารกิจที่รับรางวัลแล้ว (แยกรายวัน) และเหรียญสะสม ในเครื่อง
class QuestStore {
  static const _kCoins = 'hunter_coins';
  static String _kDay(DateTime d) => 'quest_claimed_${dayKey(d)}';

  Future<Set<String>> claimed(DateTime day) async =>
      ((await SharedPreferences.getInstance()).getStringList(_kDay(day)) ?? const []).toSet();

  Future<int> coins() async => (await SharedPreferences.getInstance()).getInt(_kCoins) ?? 0;

  Future<void> claim(DateTime day, Iterable<String> ids, int coins) async {
    final prefs = await SharedPreferences.getInstance();
    final set = (prefs.getStringList(_kDay(day)) ?? const []).toSet()..addAll(ids);
    await prefs.setStringList(_kDay(day), set.toList());
    await prefs.setInt(_kCoins, (prefs.getInt(_kCoins) ?? 0) + coins);
  }
}
