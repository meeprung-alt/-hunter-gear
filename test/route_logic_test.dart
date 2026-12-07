import 'package:flutter_test/flutter_test.dart';
import 'package:hunter_gear/data/route/route_logic.dart';
import 'package:hunter_gear/data/route/route_models.dart';
import 'package:hunter_gear/data/workout/workout_models.dart';

/// เส้นตรงไปทางตะวันออก ~2.17 กม. (กรุงเทพฯ) จุดละ ~108 ม.
List<RoutePt> straight() => withDistances([for (var i = 0; i <= 20; i++) (13.75, 100.50 + i * 0.001)]);

/// วงสี่เหลี่ยม ~1.6 กม. จุดเริ่ม = จุดจบ
List<RoutePt> loop() =>
    withDistances([(13.750, 100.500), (13.750, 100.504), (13.754, 100.504), (13.754, 100.500), (13.750, 100.500)]);

void main() {
  test('ghost interpolates time ↔ distance', () {
    const g = Ghost(null, [(0, 0), (1000, 300), (2000, 660)]);
    expect(g.timeAt(500), 150);
    expect(g.timeAt(1500), 480);
    expect(g.distanceAt(480), 1500);
    expect(g.totalS, 660);
  });

  test('follower advances along the route and measures how far off it is', () {
    final f = RouteFollower(straight());
    var fix = f.update(13.75, 100.5005);
    expect(fix.started, isTrue);
    expect(fix.progressM, closeTo(54, 3));
    fix = f.update(13.7503, 100.505); // ~33 ม. ทางเหนือของเส้น
    expect(fix.offM, closeTo(33, 3));
    expect(fix.progressM, closeTo(540, 5));
    // กระโดดไปข้างหน้า 1 กม. ทันที → ไม่นับ (ค้นหาแค่ 250 ม. ล่วงหน้า)
    fix = f.update(13.75, 100.516);
    expect(fix.progressM, closeTo(540, 5));
  });

  test('loop route: standing at the start is not the finish', () {
    final pts = loop();
    final f = RouteFollower(pts);
    final coach = RouteCoach(totalM: pts.last.d);
    final fix = f.update(13.750, 100.500);
    expect(fix.progressM, lessThan(5));
    expect(coach.feed(fix, 1).any((e) => e.kind == RouteEventKind.finished), isFalse);
  });

  test('coach: off-route needs 5 fixes, then back-on, checkpoint, finish', () {
    final pts = straight();
    final f = RouteFollower(pts);
    final coach = RouteCoach(totalM: pts.last.d);
    List<RouteEvent> at(double lat, double lon, int t) => coach.feed(f.update(lat, lon), t);

    at(13.75, 100.5005, 10);
    for (var i = 0; i < 4; i++) {
      expect(at(13.7506, 100.501, 20 + i), isEmpty); // ~66 ม. นอกเส้น ยังไม่ครบ 5 ครั้ง
    }
    expect(at(13.7506, 100.501, 25).single.kind, RouteEventKind.offRoute);
    expect(at(13.75, 100.5012, 26).single.kind, RouteEventKind.backOnRoute);

    var p = 100.5012;
    final kinds = <RouteEventKind>[];
    var t = 30;
    while (p <= 100.52) {
      kinds.addAll(at(13.75, p, t).map((e) => e.kind));
      p += 0.0008;
      t += 30;
    }
    kinds.addAll(at(13.75, 100.52, t).map((e) => e.kind));
    expect(kinds.where((k) => k == RouteEventKind.checkpoint).length, 2); // 1 กม. และ 2 กม.
    expect(kinds.last, RouteEventKind.finished);
  });

  test('coach: overtaking the ghost', () {
    final pts = straight();
    final f = RouteFollower(pts);
    // เงาวิ่ง 1 ม./วิ ตลอดทาง
    final ghost = Ghost(null, [for (final p in pts) (p.d, p.d.round())]);
    final coach = RouteCoach(totalM: pts.last.d, ghost: ghost);
    // ช้ากว่าเงาตอนต้น (ถึง 216 ม. ที่ 230 วิ) แล้วเร่งแซง (ถึง 432 ม. ที่ 400 วิ)
    coach.feed(f.update(13.75, 100.502), 230);
    final ev = coach.feed(f.update(13.75, 100.504), 400);
    expect(ev.map((e) => e.kind), contains(RouteEventKind.overtook));
    expect(coach.gapAt(f.progressM, 400), lessThan(0));
  });

  test('stars for route runs', () {
    const g = Ghost(null, [(0, 0), (1000, 600)]);
    expect(routeStars(done: true, timeS: 590, activeS: 590, ghost: g), 3);
    expect(routeStars(done: true, timeS: 625, activeS: 625, ghost: g), 2);
    expect(routeStars(done: true, timeS: 700, activeS: 700, ghost: g), 1);
    expect(routeStars(done: true, timeS: 700, activeS: 700), 3); // ครั้งแรก
    expect(routeStars(done: false, timeS: 0, activeS: 30), 0);
  });

  test('trim for sharing removes 200 m at both ends and rebases ghost time', () {
    final pts = straight();
    final ghost = Ghost(null, [for (final p in pts) (p.d, p.d.round())]);
    final (t, g) = trimForShare(pts, ghost);
    expect(t.last.d, closeTo(pts.last.d - 400, 2));
    expect(t.first.lon, greaterThan(100.5015));
    expect(g!.samples.first, (0.0, 0));
    expect(g.totalS, closeTo(pts.last.d - 400, 2));
  });

  test('GPX round trip keeps name, sender, sport and ghost times', () {
    final pts = straight();
    final ghost = Ghost(null, [for (final p in pts) (p.d, (p.d / 2).round())]);
    final xml = toGpx(name: 'รอบบึง', pts: pts, ghost: ghost, from: 'Runa', sport: SportType.walk);
    final g = parseGpx(xml)!;
    expect(g.name, 'รอบบึง');
    expect(g.from, 'Runa');
    expect(g.sport, SportType.walk);
    expect(g.points.length, pts.length);
    final r = routeFromGpx(g, id: 'x');
    expect(r.fromName, 'Runa');
    expect(r.distanceM, closeTo(pts.last.d, 1));
    expect(r.ghost!.totalS, closeTo(ghost.totalS, 1));
    expect(parseGpx('not xml'), isNull);
  });

  test('route from a GPS track keeps distance and builds a ghost', () {
    final track = [for (var i = 0; i <= 100; i++) TrackPoint(13.75, 100.50 + i * 0.0001, 1000000 + i * 4000, acc: 5)];
    final (pts, ghost) = routeFromTrack(track);
    expect(pts.length, 2); // เส้นตรง → เหลือ 2 จุด
    expect(pts.last.d, closeTo(1081, 5));
    expect(ghost.totalS, 400);
    final r = RouteDef(
      id: 'r',
      name: 'n',
      sport: SportType.run,
      points: pts,
      createdAt: DateTime.utc(2026),
      ghost: ghost,
    );
    final back = RouteDef.fromRow(r.toRow());
    expect(back.distanceM, closeTo(r.distanceM, 1));
    expect(back.ghost!.totalS, 400);
  });
}
