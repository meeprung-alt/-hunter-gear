// ภาพหน้าการนอนจากข้อมูลจำลอง: flutter test test/sleep_golden_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hunter_gear/core/theme/app_theme.dart';
import 'package:hunter_gear/core/widgets/widgets.dart';
import 'package:hunter_gear/data/device/mock_device_service.dart';
import 'package:hunter_gear/data/models/health_models.dart';
import 'package:hunter_gear/data/settings_store.dart';
import 'package:hunter_gear/data/sleep_analysis.dart';
import 'package:hunter_gear/features/sleep/sleep_screen.dart';
import 'package:hunter_gear/providers.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSettings extends SettingsNotifier {
  @override
  Future<AppSettings> build() async => const AppSettings(profile: UserProfile(name: 'Hunter'), useMock: true);
}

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

  testWidgets('render sleep screen', (tester) async {
    tester.view.physicalSize = const Size(1170, 5400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    late List<SleepAnalysis> nights;
    await tester.runAsync(() async {
      final b = await MockDeviceService(seed: 5).syncHistory(days: 14);
      final sessions = b.sleep.sublist(b.sleep.length - 10);
      nights = [
        for (var i = 0; i < sessions.length; i++) SleepAnalyzer.analyze(sessions[i], history: sessions.sublist(0, i)),
      ];
    });

    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(_FakeSettings.new),
        sleepNightsProvider.overrideWith((ref) async => nights),
        preciseSleepOnProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.build(),
          debugShowCheckedModeBanner: false,
          home: const Scaffold(body: GradientBackground(child: SleepScreen())),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 600));
      await tester.runAsync(GoogleFonts.pendingFonts);
    }
    await tester.pump(const Duration(seconds: 2));
    await expectLater(find.byType(SleepScreen), matchesGoldenFile('goldens/05-sleep.png'));
  });
}
