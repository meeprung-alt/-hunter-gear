import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/game/game_fx.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/phone_frame.dart';
import 'core/widgets/widgets.dart';
import 'features/ai_coach/ai_coach_screen.dart';
import 'features/health/health_home_screen.dart';
import 'features/health/health_monitor_screen.dart';
import 'features/health/health_quest_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/sleep/sleep_screen.dart';
import 'providers.dart';

class HunterGearApp extends StatelessWidget {
  const HunterGearApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Hunter Health',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.build(),
    // GameFxLayer: จอสั่น/แวบสี/ป้ายแบบเกม ครอบทุกหน้า · เว็บ (พรีวิวบน PC) แสดงในกรอบมือถือ
    builder: (context, child) => GameFxLayer(child: kIsWeb ? PhoneFrame(child: child!) : child!),
    home: const _Root(),
  );
}

/// ตัดสินใจว่าจะแสดง onboarding หรือหน้าหลัก
class _Root extends ConsumerWidget {
  const _Root();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return settings.when(
      loading: () => const Scaffold(
        body: GradientBackground(child: Center(child: CircularProgressIndicator())),
      ),
      error: (e, _) => Scaffold(body: Center(child: Text('โหลดการตั้งค่าไม่สำเร็จ: $e'))),
      data: (s) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 500),
        child: s.profile == null && !(kIsWeb && Uri.base.queryParameters.containsKey('open'))
            ? const OnboardingScreen()
            : const HomeShell(),
      ),
    );
  }
}

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  @override
  void initState() {
    super.initState();
    // พรีวิวบนเว็บ: ?open=sleep เปิดหน้าการนอนทันที (ใช้ตรวจหน้าจอระหว่างพัฒนา)
    if (kIsWeb && Uri.base.queryParameters['open'] == 'sleep') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) SleepScreen.open(context);
      });
    }
  }

  static const _pages = [
    HealthHomeScreen(),
    HealthMonitorScreen(),
    HealthQuestScreen(),
    AiCoachScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(tabProvider);
    ref.watch(autoReconnectProvider); // ต่อสายรัดเครื่องล่าสุดเมื่อเปิดแอป
    // เปิดโหมดเรียลไทม์ไว้ตลอดที่หน้าหลักแสดงอยู่ (listen = ไม่ rebuild ทั้ง shell ทุกวินาที)
    ref.listen(liveVitalsProvider, (_, __) {});
    // โหลดผู้ช่วยนอน-ตื่น — ถ้าข้อความเก่าเกิน 18 ชม. จะให้ AI เขียนใหม่และตั้งเตือนใหม่เอง
    ref.listen(assistantProvider, (_, __) {});
    return Scaffold(
      extendBody: true,
      body: GradientBackground(
        // TickerMode: หยุดแอนิเมชัน (เช่น ลูกแก้วอนุภาค) ของแท็บที่ไม่ได้แสดง
        child: IndexedStack(
          index: index,
          children: [for (var i = 0; i < _pages.length; i++) TickerMode(enabled: i == index, child: _pages[i])],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: ref.read(tabProvider.notifier).go,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.blur_circular_rounded),
            selectedIcon: Icon(Icons.blur_on_rounded),
            label: 'Health',
          ),
          NavigationDestination(
            icon: Icon(Icons.monitor_heart_outlined),
            selectedIcon: Icon(Icons.monitor_heart_rounded),
            label: 'Monitor',
          ),
          NavigationDestination(
            icon: Icon(Icons.emoji_events_outlined),
            selectedIcon: Icon(Icons.emoji_events_rounded),
            label: 'Quest',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome),
            label: 'Coach',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune_rounded),
            label: 'ตั้งค่า',
          ),
        ],
      ),
    );
  }
}
