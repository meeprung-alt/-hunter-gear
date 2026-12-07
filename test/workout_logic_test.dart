import 'package:flutter_test/flutter_test.dart';
import 'package:hunter_gear/data/workout/workout_logic.dart';
import 'package:hunter_gear/data/workout/workout_models.dart';

void main() {
  group('HrZones', () {
    test('220 − อายุ และขอบโซน', () {
      final z = HrZones.forAge(34); // 186
      expect(z.hrMax, 186);
      expect(z.zoneOf(90), 0); // < 50%
      expect(z.zoneOf(93), 1); // 50%
      expect(z.zoneOf(120), 2);
      expect(z.zoneOf(140), 3);
      expect(z.zoneOf(150), 4);
      expect(z.zoneOf(170), 5);
      expect(z.range(1), (93, 111));
      expect(z.range(5), (167, 186));
    });
  });

  group('ZoneChangeDetector', () {
    test('ต้องอยู่โซนใหม่ 10 วิก่อนแจ้ง และไม่แจ้งซ้ำโซนเดิม', () {
      final d = ZoneChangeDetector();
      int? out;
      for (var t = 0; t < 9; t++) {
        out = d.feed(2, t);
        expect(out, isNull);
      }
      expect(d.feed(2, 10), 2);
      expect(d.feed(2, 11), isNull);
    });

    test('HR แกว่งที่ขอบโซนไม่ทำให้สั่นถี่', () {
      final d = ZoneChangeDetector();
      var alerts = 0;
      for (var t = 0; t < 120; t++) {
        if (d.feed(t.isEven ? 3 : 4, t) != null) alerts++;
      }
      expect(alerts, 0);
    });

    test('มีช่วงพักระหว่างการแจ้ง (cooldown 30 วิ)', () {
      final d = ZoneChangeDetector();
      final alerts = <int>[];
      for (var t = 0; t < 15; t++) {
        final z = d.feed(2, t);
        if (z != null) alerts.add(t);
      }
      for (var t = 15; t < 30; t++) {
        final z = d.feed(3, t);
        if (z != null) alerts.add(t);
      }
      expect(alerts, [10]); // โซน 3 ถึงเกณฑ์ 10 วิที่ t=25 แต่ยังไม่ครบ cooldown
      for (var t = 30; t < 45; t++) {
        final z = d.feed(3, t);
        if (z != null) alerts.add(t);
      }
      expect(alerts, [10, 40]);
    });
  });

  group('GpsTrackBuilder (ACT-08)', () {
    const lat = 13.75, lon = 100.50;
    const dLat10m = 10 / 111320; // ~10 ม.

    test('ทิ้งจุดความแม่นยำต่ำ และจุดกระโดด', () {
      final b = GpsTrackBuilder(SportType.run);
      expect(b.add(lat, lon, 0, acc: 5), isTrue);
      expect(b.add(lat + dLat10m, lon, 3000, acc: 80), isFalse); // ±80 ม.
      expect(b.add(lat + 0.01, lon, 4000, acc: 5), isFalse); // 1.1 กม. ใน 4 วิ
      expect(b.add(lat + dLat10m, lon, 5000, acc: 5), isTrue);
      expect(b.rejected, 2);
      expect(b.distanceM, closeTo(10, 0.5));
    });

    test('สัญญาณขาดนาน → ช่วงใหม่ ไม่นับระยะข้ามช่วง', () {
      final b = GpsTrackBuilder(SportType.walk);
      b.add(lat, lon, 0, acc: 5);
      b.add(lat + dLat10m, lon, 10000, acc: 5);
      b.add(lat + dLat10m * 20, lon, 70000, acc: 5); // ขาด 60 วิ
      expect(b.points.last.segment, 1);
      expect(b.distanceM, closeTo(10, 0.5));
    });

    test('ไม่มีค่าความแม่นยำ = ไม่รับ (ไม่เดา)', () {
      final b = GpsTrackBuilder(SportType.walk);
      expect(b.add(lat, lon, 0), isFalse);
    });
  });

  test('Workout เก็บ/อ่านกลับครบ (round-trip)', () {
    final w = Workout(
      id: 'x',
      sport: SportType.run,
      startedAt: DateTime.utc(2026, 12, 4, 1),
      endedAt: DateTime.utc(2026, 12, 4, 1, 30),
      timezone: 'Asia/Bangkok',
      elapsedS: 1800,
      movingS: 1700,
      sources: const [DataSource.phoneGps, DataSource.bandHr],
      distanceM: 5000,
      avgHr: 150,
      zoneSeconds: const [10, 20, 30, 40, 50],
      track: const [TrackPoint(13.7, 100.5, 1000, acc: 5)],
      hrSeries: const [(0, 120), (5, 130)],
    );
    final back = Workout.fromRow(w.toRow());
    expect(back.sport, SportType.run);
    expect(back.distanceM, 5000);
    expect(back.zoneSeconds, [10, 20, 30, 40, 50]);
    expect(back.track.single.alt, isNull);
    expect(back.hrSeries, [(0, 120), (5, 130)]);
    expect(back.paceSPerKm, 340);
    expect(back.verificationStatus, 'PENDING');
  });
}
