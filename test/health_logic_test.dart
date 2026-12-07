import 'package:flutter_test/flutter_test.dart';
import 'package:hunter_gear/data/device/mock_device_service.dart';
import 'package:hunter_gear/data/device/veepoo_device_service.dart';
import 'package:hunter_gear/core/widgets/widgets.dart';
import 'package:hunter_gear/data/health_summary.dart';
import 'package:hunter_gear/data/hunter_logic.dart';
import 'package:hunter_gear/features/health/health_common.dart';
import 'package:hunter_gear/data/models/health_models.dart';

void main() {
  group('VeepooMapper', () {
    final today = DateTime(2026, 12, 3, 15);

    test('maps origin rows to samples, filtering invalid values', () {
      final ts = DateTime(2026, 12, 3, 10, 5).millisecondsSinceEpoch;
      final b = VeepooMapper.toBundle(
        today: today,
        origin: [
          {'ts': ts, 'hr': 72, 'sys': 118, 'dia': 76, 'spo2': 97.4, 'stress': 35, 'temp': 36.5, 'steps': 120},
          {'ts': ts + 300000, 'hr': 0, 'sys': 0, 'dia': 0, 'spo2': 0, 'stress': 0, 'temp': 0, 'steps': 80},
        ],
      );
      final byType = {for (final s in b.samples) s.type: s};
      expect(byType[MetricType.heartRate]!.value, 72);
      expect(byType[MetricType.bloodPressure]!.value2, 76);
      expect(byType[MetricType.spo2]!.value, 97);
      expect(byType[MetricType.temperature]!.value, 36.5);
      expect(b.samples.where((s) => s.type == MetricType.heartRate), hasLength(1));
      // ก้าวจาก origin รวมรายวัน
      expect(b.activity.single.steps, 200);
    });

    test('today steps come from readSteps and override origin sum', () {
      final b = VeepooMapper.toBundle(
        today: today,
        steps: {'steps': 5421, 'dist': 3.9, 'kcal': 210.0},
        origin: [
          {'ts': DateTime(2026, 12, 3, 9).millisecondsSinceEpoch, 'steps': 100},
        ],
      );
      expect(b.activity.single.steps, 5421);
      expect(b.activity.single.distanceKm, 3.9);
    });

    test('merges multiple sleep segments of the same night', () {
      final b = VeepooMapper.toBundle(
        today: today,
        sleep: [
          {'date': '2026-12-03', 'total': 300, 'deep': 60, 'light': 230, 'wake': 1, 'quality': 3},
          {'date': '2026-12-03', 'total': 120, 'deep': 30, 'light': 85, 'wake': 0, 'quality': 4},
          {'date': 'bad', 'total': 100},
        ],
      );
      final s = b.sleep.single;
      expect(s.totalMinutes, 420);
      expect(s.deepMinutes, 90);
      expect(s.quality, 4);
    });
  });

  group('HealthSummarizer', () {
    const profile = UserProfile(age: 30, heightCm: 175, weightKg: 70, sleepGoalHours: 8);

    test('summarize from mock data + AI context include Hunter Score', () async {
      final bundle = await MockDeviceService(seed: 1).syncHistory(days: 14);
      final now = DateTime.now();
      final days = HealthSummarizer.summarize(
        samples: {for (final t in MetricType.values) t: bundle.samples.where((s) => s.type == t).toList()},
        sleep: bundle.sleep,
        activity: bundle.activity,
        from: now.subtract(const Duration(days: 13)),
        to: now,
      );
      expect(days, hasLength(14));
      expect(days.last.restingHr, inInclusiveRange(40, 90));
      expect(days.last.sleep, isNotNull);

      final score = HunterLogic.score(days.last, previous: days[days.length - 2])!;
      expect(score.score, inInclusiveRange(0, 100));
      expect(score.delta, isNotNull);

      final ctx = HealthSummarizer.buildAiContext(profile, days, score: score);
      expect(ctx, contains('BMI 22.9'));
      expect(ctx, contains('Hunter Score วันนี้: ${score.score}/100'));
      expect(ctx.split('\n').where((l) => RegExp(r'^\d{4}-\d{2}-\d{2} \|').hasMatch(l)), hasLength(14));
    });
  });

  group('HunterLogic.score (ก้าว 50% + นอน 30% + หัวใจขณะพัก 20%)', () {
    SleepSession sleep(int minutes) => SleepSession(
      date: DateTime(2026, 12, 3),
      totalMinutes: minutes,
      deepMinutes: minutes ~/ 5,
      lightMinutes: minutes * 3 ~/ 4,
    );

    test('full marks at 10,000 steps, 7–9 h sleep, resting HR ≤ 55', () {
      final s = HunterLogic.score(DaySummary(date: DateTime(2026), steps: 12000, sleep: sleep(480), restingHr: 52))!;
      expect(s.score, 100);
      expect(s.parts, {'ก้าว': 100, 'การนอน': 100, 'หัวใจขณะพัก': 100});
    });

    test('weighted mix matches the formula', () {
      // ก้าว 6,812 → 68, นอน 7:10 → 100, HR 75 → (95-75)/40 = 50
      final s = HunterLogic.score(DaySummary(date: DateTime(2026), steps: 6812, sleep: sleep(430), restingHr: 75))!;
      expect(s.parts, {'ก้าว': 68, 'การนอน': 100, 'หัวใจขณะพัก': 50});
      expect(s.score, (68 * 0.5 + 100 * 0.3 + 50 * 0.2).round()); // 74
    });

    test('missing data redistributes weight to what exists', () {
      // มีแต่ก้าว → คะแนน = คะแนนก้าว
      expect(HunterLogic.score(DaySummary(date: DateTime(2026), steps: 5000))!.score, 50);
      // ก้าว + นอน: (50*0.5 + 100*0.3) / 0.8 = 68.75
      expect(HunterLogic.score(DaySummary(date: DateTime(2026), steps: 5000, sleep: sleep(450)))!.score, 69);
      expect(HunterLogic.score(DaySummary(date: DateTime(2026))), isNull);
    });

    test('sleep curve and delta vs yesterday', () {
      expect(HunterLogic.sleepPart(sleep(210)), 50); // 3.5 ชม.
      expect(HunterLogic.sleepPart(sleep(600)), 75); // 10 ชม. → เกิน 9 ไป 1 ชม.
      final s = HunterLogic.score(
        DaySummary(date: DateTime(2026, 12, 3), steps: 8000),
        previous: DaySummary(date: DateTime(2026, 12, 2), steps: 6000),
      )!;
      expect(s.delta, 20);
    });
  });

  group('coach summary + quests', () {
    const profile = UserProfile(stepGoal: 10000);
    SleepSession sleep(int m) =>
        SleepSession(date: DateTime(2026, 12, 3), totalMinutes: m, deepMinutes: 60, lightMinutes: m - 80);

    test('summary mentions sleep vs average and remaining steps', () {
      final history = [for (var i = 1; i <= 5; i++) DaySummary(date: DateTime(2026, 11, 25 + i), sleep: sleep(390))];
      final today = DaySummary(date: DateTime(2026, 12, 3), steps: 6812, sleep: sleep(430), restingHr: 60);
      final r = HunterLogic.coachSummary(today, history: history, profile: profile, score: HunterLogic.score(today));
      expect(r.body, contains('เมื่อคืนนอนได้ 7 ชม. 10 นาที มากกว่าค่าเฉลี่ยของคุณ 40 นาที'));
      expect(r.body, contains('เดินอีก 3,188 ก้าวจะครบเป้า'));
      expect(r.body, isNot(contains('โรค')));
    });

    test('quests: progress, claimable coins, claimed excluded', () {
      final day = DaySummary(date: DateTime(2026, 12, 3), steps: 6812, sleep: sleep(430));
      final q = HunterLogic.questStatus(day, const {});
      expect(q.map((e) => e.done), [true, true, false]);
      expect(HunterLogic.claimableCoins(q), 30);
      expect(q[2].progress, closeTo(0.6812, 1e-9));

      final afterClaim = HunterLogic.questStatus(day, const {'walk_5k'});
      expect(HunterLogic.claimableCoins(afterClaim), 10);
    });

    test('updatedAgo / hoursColon formatting', () {
      final now = DateTime(2026, 12, 3, 12);
      expect(updatedAgo(now.subtract(const Duration(minutes: 2)), now: now), 'อัปเดต 2 นาทีที่แล้ว');
      expect(updatedAgo(null), 'ยังไม่เคยซิงก์');
      expect(hoursColon(430), '7:10');
      expect(formatInt(6812), '6,812');
    });
  });
}
