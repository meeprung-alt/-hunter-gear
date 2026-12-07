import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hunter_gear/data/models/health_models.dart';
import 'package:hunter_gear/data/route/route_models.dart';
import 'package:hunter_gear/data/workout/workout_models.dart';
import 'package:hunter_gear/data/workout/workout_store.dart';
import 'package:hunter_gear/features/record/record_controller.dart';
import 'package:hunter_gear/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// วิ่งตามเส้นทางครบวงจรผ่าน RecordNotifier จริง (GPS จำลองวิ่งไปตามเส้นทาง) →
/// ต้องจบเองที่เส้นชัย ได้ดาว และหลังบันทึก เส้นทางต้องมีสถิติ/เงาใหม่
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    // ช่องทาง native ที่ไม่มีในการทดสอบ: ตอบเฉย ๆ
    for (final ch in ['hunter/record', 'flutter.baseflow.com/permissions/methods', 'hunter/assistant']) {
      m.setMockMethodCallHandler(
        MethodChannel(ch),
        (call) async => call.method == 'requestPermissions' ? {17: 1} : null,
      );
    }
  });

  testWidgets('mock GPS run follows the route, auto-finishes and updates the ghost', (tester) async {
    final store = MemoryWorkoutStore();
    // เส้นตรงไปทางตะวันออก ~650 ม. (เงาเดิม 1000 วินาที — ช้ามาก จะได้ชนะ)
    final pts = withDistances([for (var i = 0; i <= 6; i++) (13.7563, 100.5018 + i * 0.001)]);
    final route = RouteDef(
      id: 'r1',
      name: 'ทดสอบ',
      sport: SportType.run,
      points: pts,
      createdAt: DateTime.utc(2026),
      ghost: Ghost(null, [(0, 0), (pts.last.d, 1000)]),
      myBestS: 1000,
      attempts: 1,
    );
    await store.saveRoute(route);

    final c = ProviderContainer(
      overrides: [
        useMockProvider.overrideWithValue(true),
        workoutStoreProvider.overrideWith((ref) async => store),
        profileProvider.overrideWithValue(const UserProfile(age: 40)),
      ],
    );
    addTearDown(c.dispose);
    final sub = c.listen(recordProvider, (_, __) {});
    await tester.pump();

    final n = c.read(recordProvider.notifier);
    n.setOptions(speak: false, vibrate: false);
    n.followRoute(route);
    expect(c.read(recordProvider).phase, RecordPhase.preparing);
    await n.start();
    expect(c.read(recordProvider).phase, RecordPhase.recording);

    // GPS จำลอง: ทุก 2 วินาทีขยับ 6 ม. (เร็วขึ้นหลังจุดที่ 40) → ~650 ม. ใช้ราว 90 ครั้ง
    for (var i = 0; i < 150 && c.read(recordProvider).phase == RecordPhase.recording; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    // ปล่อยให้ finish() ทำงานจบ (async)
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 3));

    final s = c.read(recordProvider);
    expect(s.routeDone, isTrue, reason: 'ต้องถึงเส้นชัยเอง (progress ${s.routeProgressM.round()} ม.)');
    expect(s.phase, RecordPhase.review);
    expect(s.draft!.routeId, 'r1');
    expect(s.draft!.routeDone, isTrue);
    expect(s.draft!.stars, 3); // เร็วกว่าเงา 1000 วินาที

    await n.save(title: 'รอบทดสอบ');
    final updated = (await store.route('r1'))!;
    expect(updated.attempts, 2);
    expect(updated.myBestS, lessThan(1000));
    expect(updated.ghost!.totalS, updated.myBestS);
    expect(updated.ghost!.name, isNull);
    final saved = await store.list();
    expect(saved.single.routeId, 'r1');
    sub.close();
    // ปิด timer ที่ค้าง (toast/HR)
    await tester.pump(const Duration(seconds: 5));
  });
}
