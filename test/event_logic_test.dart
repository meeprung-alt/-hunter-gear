import 'package:flutter_test/flutter_test.dart';
import 'package:hunter_gear/data/event/event_logic.dart';
import 'package:hunter_gear/data/event/event_models.dart';
import 'package:hunter_gear/data/workout/workout_models.dart';

/// เส้นตรงไปทางเหนือ: [n] จุด ห่างกันจุดละ ~[stepM] ม. ทุก [dtS] วินาที
List<TrackPoint> line(int n, {double stepM = 10, int dtS = 3, int segmentFrom = 1 << 30, int pauseS = 0}) => [
  for (var i = 0; i < n; i++)
    TrackPoint(
      13.7 + i * stepM / 110574,
      100.5,
      (i * dtS + (i >= segmentFrom ? pauseS : 0)) * 1000,
      segment: i >= segmentFrom ? 1 : 0,
    ),
];

void main() {
  test('best effort และเวลาถึงระยะ ไม่นับช่วงพัก', () {
    // 10 ม. ทุก 3 วิ = 300 วิ/กม. · พัก 600 วิ หลังจุดที่ 150 (ระหว่าง segment ไม่นับระยะและเวลา)
    final t = line(400, segmentFrom: 150, pauseS: 600);
    final b = bestEffortS(t, 1000)!;
    expect(b, inInclusiveRange(296, 304));
    final ttd = timeToDistanceS(t, 2000)!;
    expect(ttd, inInclusiveRange(592, 608)); // ไม่รวม 600 วิที่พัก
    expect(bestEffortS(t, 10000), isNull);
  });

  test('เวลารายกิโล', () {
    final s = kmSplits(line(351), uptoM: 3000);
    expect(s.length, 3);
    for (final x in s) {
      expect(x, inInclusiveRange(295, 305));
    }
  });

  test('ตรวจผล: ระยะครบ + สายรัด + GPS + ความเร็ว', () {
    final e = EventDemo.catalog(DateTime(2026, 12, 7)).firstWhere((e) => e.id == 'night-hunt-10k').withDistance(1000);
    final w = Workout(
      id: 'w',
      sport: SportType.run,
      startedAt: DateTime(2026, 12, 7),
      endedAt: DateTime(2026, 12, 7, 0, 10),
      timezone: 'Asia/Bangkok',
      elapsedS: 330,
      movingS: 300,
      sources: const [DataSource.phoneGps, DataSource.bandHr],
      distanceM: 1010,
      avgHr: 150,
      track: line(102),
      hrSeries: [for (var i = 0; i < 20; i++) (i * 15, 150)],
      gpsAccepted: 100,
      gpsRejected: 2,
    );
    final checks = verifyRun(w, e, routeDone: false, splits: kmSplits(w.track, uptoM: 1000));
    expect(checks.every((c) => c.ok), isTrue, reason: checks.map((c) => '${c.label}:${c.ok}').join(','));
    final noBand = verifyRun(
      Workout(
        id: 'x',
        sport: SportType.run,
        startedAt: w.startedAt,
        endedAt: w.endedAt,
        timezone: w.timezone,
        elapsedS: 300,
        movingS: 300,
        sources: const [DataSource.phoneGps],
        distanceM: 500,
      ),
      e,
      routeDone: false,
      splits: const [],
    );
    expect(noBand[0].ok, isFalse); // ระยะไม่ครบ
    expect(noBand[1].ok, isFalse); // ไม่มีสายรัด
  });

  test('งาน: เส้นทางลุมพินี ~5 กม. และ CP อยู่ในเส้นทาง · ซีรีส์ 5 จังหวัด', () {
    final all = EventDemo.catalog(DateTime(2026, 12, 7));
    final lum = all.firstWhere((e) => e.id == 'lumpini-5k');
    expect(lum.distanceM, inInclusiveRange(4700, 5200));
    for (final cp in lum.checkpoints) {
      expect(cp.atM, lessThan(lum.distanceM));
      expect(cp.answer, inInclusiveRange(0, cp.choices.length - 1));
    }
    final series = all.where((e) => e.kind == EventKind.race).toList();
    expect(series.map((e) => e.province), ['เชียงใหม่', 'ภูเก็ต', 'ตรัง', 'กระบี่', 'นครศรีธรรมราช']);
    for (final e in series) {
      expect(e.opensAt, DateTime(2027, 1, 9));
      expect(e.distanceOptions, [21097.5, 10000, 5000]);
      expect(e.packages.map((p) => p.priceBaht), [690, 3900]);
      expect(e.openAt(DateTime(2027, 1, 9, 6)), isTrue);
      expect(e.openAt(DateTime(2026, 12, 7)), isFalse);
    }
  });

  test('อันดับจำลองจากเพซ', () {
    expect(demoRank(420, 1000), 500);
    expect(demoRank(240, 1000), lessThan(50));
    expect(demoRank(700, 1000), greaterThan(950));
  });
}
