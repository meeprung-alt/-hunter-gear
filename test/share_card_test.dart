// การ์ดแชร์ (Facebook/LINE): วาดได้ไม่ล้นกรอบ ทั้งแบบกิจกรรมและแบบเส้นทาง
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hunter_gear/core/theme/app_theme.dart';
import 'package:hunter_gear/data/route/route_models.dart';
import 'package:hunter_gear/data/workout/workout_models.dart';
import 'package:hunter_gear/features/route/share_card.dart';
import 'package:material_ui/material_ui.dart';

/// วิ่งวนรอบสวน ~5 กม. (รูปไข่บิดเล็กน้อย) 1 จุด/5 วินาที
List<TrackPoint> _loop() => [
  for (var i = 0; i <= 360; i++)
    TrackPoint(
      13.7310 + 0.0065 * math.sin(i * math.pi / 180) + 0.0008 * math.sin(i * math.pi / 45),
      100.5410 + 0.0072 * math.cos(i * math.pi / 180),
      i * 5,
    ),
];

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
    kcalEstimate: 352,
    track: _loop(),
    stars: 3,
    routeId: 'r1',
    routeDone: true,
  );

  testWidgets('share cards render without overflow', (tester) async {
    final cards = [
      ShareCardData.fromWorkout(w, routeName: 'รอบสวนลุมฯ'),
      ShareCardData.fromRoute(
        RouteDef(
          id: 'r1',
          name: 'รอบสวนลุมฯ',
          sport: SportType.run,
          points: withDistances([for (final p in w.track) (p.lat, p.lon)]),
          createdAt: DateTime(2026, 12, 1),
          myBestS: 1800,
          attempts: 4,
        ),
      ),
    ];
    expect(cards.first.trimmed, isTrue);
    expect(cards.first.caption, contains('5.12 กม.'));

    await tester.binding.setSurfaceSize(const Size(760, 470));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Row(
            children: [
              for (var i = 0; i < 2; i++) ...[const SizedBox(width: 10), ShareCard(d: cards[i], showMap: false)],
            ],
          ),
        ),
      ),
    );
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 300));
      await tester.runAsync(GoogleFonts.pendingFonts);
    }
    await tester.pump();
    expect(tester.takeException(), isNull);

    // ภาพตัวอย่างสำหรับดูด้วยตา (ไม่ตรวจทุกครั้ง): SHARE_GOLDEN=1 flutter test test/share_card_test.dart --update-goldens
    if (Platform.environment['SHARE_GOLDEN'] != null) {
      await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/09-share-card.png'));
    }
  });
}
