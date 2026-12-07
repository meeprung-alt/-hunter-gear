import 'package:flutter_test/flutter_test.dart';
import 'package:hunter_gear/data/game/game_rules.dart';
import 'package:hunter_gear/data/workout/workout_models.dart';

void main() {
  test('level and xp within level', () {
    expect(GameRules.levelOf(0), 1);
    expect(GameRules.levelOf(499), 1);
    expect(GameRules.levelOf(500), 2);
    expect(GameRules.xpIntoLevel(1340), 340);
    expect(GameRules.levelOf(-10), 1);
  });

  test('mission progress counts only target zones; free counts active time', () {
    const zones = [60, 300, 400, 120, 0];
    expect(Mission.normal.progressS(zoneSeconds: zones, activeS: 900), 700); // Z2 + Z3
    expect(Mission.easy.progressS(zoneSeconds: zones, activeS: 900), 820); // Z2..Z5
    expect(Mission.hard.progressS(zoneSeconds: zones, activeS: 900), 120); // Z4..Z5
    expect(Mission.free.progressS(zoneSeconds: zones, activeS: 900), 900);
  });

  test('stars: none under 1 min, 1 started, 2 half, 3 done', () {
    expect(Mission.normal.stars(progressS: 2000, activeS: 59), 0);
    expect(Mission.normal.stars(progressS: 10, activeS: 120), 1);
    expect(Mission.normal.stars(progressS: 600, activeS: 900), 2);
    expect(Mission.normal.stars(progressS: 1200, activeS: 1300), 3);
  });

  test('workout xp and combo', () {
    expect(GameRules.workoutXp(activeS: 30, missionS: 30, stars: 0), 0);
    expect(GameRules.workoutXp(activeS: 1200, missionS: 1200, stars: 3), 20 + 120 + 60);
    expect(GameRules.combo(0), 0);
    expect(GameRules.combo(1), 1);
    expect(GameRules.combo(60), 2);
    expect(GameRules.combo(10000), 5);
  });

  test('streak counts back from today, or from yesterday if today not played', () {
    final today = DateTime(2026, 12, 4);
    expect(streakDays({'2026-12-04', '2026-12-03', '2026-12-02', '2026-11-30'}, today), 3);
    expect(streakDays({'2026-12-03', '2026-12-02'}, today), 2);
    expect(streakDays({'2026-12-01'}, today), 0);
    expect(streakDays({'2026-12-01', '2026-11-30'}, DateTime(2026, 12, 1)), 2); // ข้ามเดือน
  });

  test('workout keeps mission and stars through a DB round trip', () {
    final w = Workout(
      id: 'x',
      sport: SportType.run,
      startedAt: DateTime.utc(2026, 12, 4, 1),
      endedAt: DateTime.utc(2026, 12, 4, 2),
      timezone: 'Asia/Bangkok',
      elapsedS: 3600,
      movingS: 3500,
      sources: const [DataSource.bandHr],
      mission: Mission.normal.name,
      stars: 2,
    );
    final back = Workout.fromRow(w.toRow());
    expect(Mission.fromCode(back.mission), Mission.normal);
    expect(back.stars, 2);
    expect(Mission.fromCode(null), Mission.free);
  });
}
