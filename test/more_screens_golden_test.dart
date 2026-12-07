// ภาพหน้าอื่น ๆ (ธีมหัวมืด ตัวขาว): flutter test test/more_screens_golden_test.dart --update-goldens
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hunter_gear/core/theme/app_theme.dart';
import 'package:hunter_gear/core/widgets/widgets.dart';
import 'package:hunter_gear/data/models/health_models.dart';
import 'package:hunter_gear/data/route/route_models.dart';
import 'package:hunter_gear/data/workout/workout_models.dart';
import 'package:hunter_gear/data/workout/workout_store.dart';
import 'package:hunter_gear/features/league/league_screen.dart';
import 'package:hunter_gear/features/record/record_controller.dart';
import 'package:hunter_gear/features/record/record_screen.dart';
import 'package:hunter_gear/features/record/workout_history_screen.dart';
import 'package:hunter_gear/features/route/routes_screen.dart';
import 'package:hunter_gear/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final root =
        Platform.environment['FLUTTER_ROOT'] ??
        // flutter_tester อยู่ที่ <root>/bin/cache/artifacts/engine/<platform>/
        File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
    final f = File('$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf');
    if (f.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(f.readAsBytes().then(ByteData.sublistView))).load();
    }
  });

  testWidgets('render league, routes, record, history', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in [
      'hunter/veepoo/events',
      'hunter/veepoo',
      'hunter/record',
      'hunter/record/events',
      'hunter/assistant',
    ]) {
      m.setMockMethodCallHandler(MethodChannel(ch), (call) async => null);
    }
    // แคชภาพแผนที่ของ flutter_map ใช้ path_provider
    m.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => Directory.systemTemp.path,
    );
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final store = MemoryWorkoutStore();
    final track = [
      for (var i = 0; i <= 120; i++)
        TrackPoint(13.731 + 0.006 * math.sin(i * math.pi / 60), 100.541 + 0.007 * math.cos(i * math.pi / 60), i * 15),
    ];
    final w = Workout(
      id: 'w1',
      sport: SportType.run,
      startedAt: DateTime(2026, 12, 4, 6, 10),
      endedAt: DateTime(2026, 12, 4, 6, 40),
      timezone: 'Asia/Bangkok',
      elapsedS: 1830,
      movingS: 1800,
      sources: const [DataSource.phoneGps, DataSource.bandHr],
      title: 'วิ่งเช้า',
      distanceM: 5120,
      avgHr: 148,
      maxHr: 171,
      kcalEstimate: 352,
      zoneSeconds: const [120, 400, 700, 450, 130],
      track: track,
      stars: 3,
    );
    await tester.runAsync(() async {
      await store.save(w);
      await store.saveRoute(
        RouteDef(
          id: 'r1',
          name: 'รอบสวนลุมฯ',
          sport: SportType.run,
          points: withDistances([for (final p in track) (p.lat, p.lon)]),
          createdAt: DateTime(2026, 12, 1),
          ghost: const Ghost('ต้น', [(0, 0), (5000, 1750)]),
          myBestS: 1800,
          attempts: 4,
          fromName: 'ต้น',
        ),
      );
    });

    final c = ProviderContainer(
      overrides: [
        useMockProvider.overrideWithValue(true),
        workoutStoreProvider.overrideWith((ref) async => store),
        profileProvider.overrideWithValue(const UserProfile(age: 40)),
      ],
    );
    addTearDown(c.dispose);

    Future<void> shot(Widget screen, String name) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            theme: AppTheme.build(),
            debugShowCheckedModeBanner: false,
            home: Scaffold(body: GradientBackground(child: screen)),
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.runAsync(GoogleFonts.pendingFonts);
      }
      await tester.pump(const Duration(seconds: 2));
      await expectLater(find.byType(Scaffold).first, matchesGoldenFile('goldens/$name.png'));
    }

    await shot(const LeagueScreen(), '10-league');
    await shot(const RoutesScreen(), '11-routes');
    await shot(const RecordScreen(), '12-record');
    await shot(const WorkoutHistoryScreen(), '13-history');
    await shot(const WorkoutDetailScreen(id: 'w1'), '14-workout');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
