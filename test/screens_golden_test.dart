// สร้างภาพหน้าจอจากข้อมูลจำลอง เพื่อเทียบกับภาพร่าง
//   flutter test test/screens_golden_test.dart --update-goldens   → เขียนภาพใหม่ลง test/goldens/
//   flutter test                                                → เทียบกับภาพเดิม
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hunter_gear/app.dart';
import 'package:hunter_gear/data/device/device_service.dart';
import 'package:hunter_gear/data/device/mock_device_service.dart';
import 'package:hunter_gear/data/health_repository.dart';
import 'package:hunter_gear/data/health_summary.dart';
import 'package:hunter_gear/data/hunter_logic.dart';
import 'package:hunter_gear/data/models/health_models.dart';
import 'package:hunter_gear/data/settings_store.dart';
import 'package:hunter_gear/data/workout/workout_store.dart';
import 'package:hunter_gear/features/record/record_controller.dart';
import 'package:hunter_gear/providers.dart';

class _FakeSettings extends SettingsNotifier {
  @override
  Future<AppSettings> build() async => AppSettings(
    profile: const UserProfile(name: 'Hunter', stepGoal: 10000),
    useMock: true,
    lastSync: DateTime.now().subtract(const Duration(minutes: 2)),
  );
}

class _FakeQuest extends QuestNotifier {
  _FakeQuest(this.day);
  final DaySummary day;

  @override
  Future<QuestState> build() async => QuestState(quests: HunterLogic.questStatus(day, const {}), coins: 1240);
}

Future<void> _loadIconFont() async {
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      // flutter_tester อยู่ที่ <root>/bin/cache/artifacts/engine/<platform>/
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
  final file = File('$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf');
  if (!file.existsSync()) return;
  final loader = FontLoader('MaterialIcons')..addFont(file.readAsBytes().then(ByteData.sublistView));
  await loader.load();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false; // ใช้ฟอนต์ที่ฝังใน assets เท่านั้น
    await _loadIconFont();
  });

  testWidgets('render Hunter Health screens', (tester) async {
    // ช่องทาง native ที่ไม่มีในการทดสอบ: ตอบเฉย ๆ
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
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    // ข้อมูลจำลอง 14 วัน → สรุปรายวัน (ไม่ผ่าน SQLite)
    late DashboardData dash;
    late List<HealthSample> todayHr;
    await tester.runAsync(() async {
      final bundle = await MockDeviceService(seed: 3).syncHistory(days: 14);
      final now = DateTime.now();
      final days = HealthSummarizer.summarize(
        samples: {for (final t in MetricType.values) t: bundle.samples.where((s) => s.type == t).toList()},
        sleep: bundle.sleep,
        activity: bundle.activity,
        from: now.subtract(const Duration(days: 13)),
        to: now,
      );
      // ให้วันนี้ตรงกับตัวอย่างในภาพร่าง (6,812 ก้าว, นอน 7:10)
      final t = days.last;
      days[days.length - 1] = DaySummary(
        date: t.date,
        restingHr: 64,
        avgHr: t.avgHr,
        maxHr: t.maxHr,
        spo2: 97,
        minSpo2: 95,
        systolic: t.systolic,
        diastolic: t.diastolic,
        hrv: t.hrv,
        stress: 42,
        temperature: t.temperature,
        steps: 6812,
        kcal: 318,
        sleep: SleepSession(
          date: t.date,
          totalMinutes: 430,
          deepMinutes: 92,
          lightMinutes: 318,
          wakeCount: 1,
          quality: 4,
        ),
      );
      dash = DashboardData(
        days: days,
        today: days.last,
        score: HunterLogic.score(days.last, previous: days[days.length - 2]),
        trends: const {},
      );
      todayHr = bundle.samples.where((s) => s.type == MetricType.heartRate && dayKey(s.time) == dayKey(now)).toList();
    });

    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(_FakeSettings.new),
        dashboardProvider.overrideWith((ref) async => dash),
        todayHrProvider.overrideWith((ref) async => todayHr),
        questProvider.overrideWith(() => _FakeQuest(dash.today)),
        connectionProvider.overrideWith(
          (ref) => Stream.value(
            const DeviceConnection(
              phase: ConnectionPhase.connected,
              name: 'VANTA Health Band',
              mac: 'D4:3A:2C:11:7E:01',
            ),
          ),
        ),
        batteryProvider.overrideWith((ref) async => 82),
        workoutStoreProvider.overrideWith((ref) async => MemoryWorkoutStore()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const HunterGearApp()));

    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 600));
        await tester.runAsync(GoogleFonts.pendingFonts);
      }
      await tester.pump(const Duration(seconds: 2));
    }

    const names = ['01-health', '02-monitor', '03-quest', '04-coach'];
    for (var i = 0; i < names.length; i++) {
      container.read(tabProvider.notifier).go(i);
      await settle();
      await expectLater(find.byType(HomeShell), matchesGoldenFile('goldens/${names[i]}.png'));
    }
  });
}
