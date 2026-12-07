import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/game/game_fx.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/hunter_coin.dart';
import '../../core/widgets/widgets.dart';
import '../../data/device/device_service.dart';
import '../../data/game/game_rules.dart';
import '../../data/game/progress.dart';
import '../../data/hunter_logic.dart';
import '../../providers.dart';
import '../device/device_screen.dart';
import '../game/game_widgets.dart';

/// จอที่ 3: Health Quest — ภารกิจรายวันรับเหรียญ + วิธีเชื่อมสายรัด
class HealthQuestScreen extends ConsumerStatefulWidget {
  const HealthQuestScreen({super.key});

  @override
  ConsumerState<HealthQuestScreen> createState() => _HealthQuestScreenState();
}

class _HealthQuestScreenState extends ConsumerState<HealthQuestScreen> {
  /// จำนวนเหรียญที่เพิ่งได้ (แสดงแอนิเมชันเหรียญพุ่ง) — null = ไม่แสดง
  int? _burst;

  Future<void> _claim() async {
    final gained = await ref.read(questProvider.notifier).claimAll();
    if (gained <= 0 || !mounted) return;
    HapticFeedback.heavyImpact();
    GameFx.hit(HH.gold, strength: 0.8);
    setState(() => _burst = gained);
    // XP ตามเหรียญที่ได้ (ตัวเลขตัวอย่าง) — นับครั้งเดียวต่อวันต่อยอดเหรียญ
    final now = DateTime.now();
    final a = await ref
        .read(progressProvider.notifier)
        .award('quest-${now.year}-${now.month}-${now.day}-${now.millisecondsSinceEpoch}', xp: GameRules.questXp(gained));
    if (a.levelUp) celebrate(a, reason: 'รับรางวัลภารกิจ');
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    if (mounted) setState(() => _burst = null);
  }

  @override
  Widget build(BuildContext context) {
    final quest = ref.watch(questProvider);
    final conn = ref.watch(connectionProvider).value ?? const DeviceConnection();
    final coins = quest.value?.coins ?? 0;

    return SafeArea(
      bottom: false,
      child: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 110),
            children: [
              const ScreenHeader(title: 'Health Quest', subtitle: 'รีเซ็ตทุกเที่ยงคืน'),
              const SizedBox(height: 4),
              _Wallet(coins: coins, claimable: quest.value?.claimable ?? 0),
              const LeagueCard(),
              const SizedBox(height: 12),
              quest.when(
                loading: () => const SizedBox(height: 200, child: Center(child: CircularProgressIndicator())),
                error: (e, _) => Text('โหลดภารกิจไม่สำเร็จ: $e'),
                data: (s) => GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, q) in s.quests.indexed) _QuestRow(status: q, first: i == 0),
                      const SizedBox(height: 14),
                      GameButton(
                        leading: s.claimable > 0 ? const HunterCoin(size: 26) : null,
                        label: s.claimable > 0 ? 'รับรางวัล ${s.claimable} เหรียญ' : 'ยังไม่มีรางวัลให้รับ',
                        onPressed: s.claimable > 0 ? _claim : null,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (conn.isConnected) _ConnectedCard(conn: conn) else const _ConnectSteps(),
              const SizedBox(height: 12),
              Text(
                'ต้นแบบ: เหรียญเก็บไว้ในเครื่องนี้เท่านั้น เมื่อต่อกับเกมจริงเซิร์ฟเวอร์จะตรวจข้อมูลก่อนจ่ายเหรียญ',
                textAlign: TextAlign.center,
                style: context.text.labelSmall?.copyWith(color: context.hh.muted, fontWeight: FontWeight.w300),
              ),
            ],
          ),
          if (_burst != null)
            Positioned.fill(
              child: IgnorePointer(child: _CoinBurst(amount: _burst!)),
            ),
        ],
      ),
    );
  }
}

/// กระเป๋าเหรียญ: เหรียญใหญ่ลอยขึ้นลงเบา ๆ + ยอดเหรียญสีทอง
class _Wallet extends StatelessWidget {
  const _Wallet({required this.coins, required this.claimable});
  final int coins;
  final int claimable;

  @override
  // การ์ดพื้นมืดบนแผ่นขาว → ใช้ชุดสีโซนมืด (ตัวหนังสือ/สีเน้นสว่าง)
  Widget build(BuildContext context) => DarkZone(child: Builder(builder: _card));

  Widget _card(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 16, 18, 16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1B2A6B), Color(0xFF15171A), Color(0xFF2A2208)],
        stops: [0.0, 0.55, 1.0],
      ),
      border: Border.all(color: const Color(0x55FFC92E)),
    ),
    child: Row(
      children: [
        Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0x66FFC92E), blurRadius: 24, spreadRadius: 2)],
              ),
              child: const HunterCoin(size: 64),
            )
            .animate(onPlay: (c) => c.repeat(reverse: true))
            .moveY(begin: -3, end: 3, duration: 1600.ms, curve: Curves.easeInOut)
            .animate(onPlay: (c) => c.repeat())
            .shimmer(delay: 2400.ms, duration: 1100.ms, color: const Color(0x88FFFFFF)),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'เหรียญของคุณ'.toUpperCase(),
                style: labelCaps(color: context.hh.muted, forText: 'ไทย'),
              ),
              const SizedBox(height: 6),
              TweenAnimationBuilder<double>(
                tween: Tween(end: coins.toDouble()),
                duration: const Duration(milliseconds: 1200),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => Text(
                  formatInt(v.round()),
                  style: numberStyle(34, color: const Color(0xFFFFD84D), weight: FontWeight.w900),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                claimable > 0 ? 'มีรางวัลรอรับ +$claimable' : 'ทำภารกิจให้สำเร็จเพื่อรับเหรียญ',
                style: context.text.labelSmall?.copyWith(color: claimable > 0 ? context.hh.green : context.hh.muted),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// แอนิเมชันตอนรับรางวัล: เหรียญกระจายจากกลางจอ + "+N" ลอยขึ้น
class _CoinBurst extends StatelessWidget {
  const _CoinBurst({required this.amount});
  final int amount;

  @override
  Widget build(BuildContext context) {
    final rnd = Random(amount);
    return Stack(
      alignment: Alignment.center,
      children: [
        for (var i = 0; i < 12; i++)
          Builder(
            builder: (_) {
              final angle = i / 12 * 2 * pi + rnd.nextDouble() * 0.4;
              final dist = 110 + rnd.nextDouble() * 70;
              return const HunterCoin(size: 30)
                  .animate(delay: (i * 25).ms)
                  .scaleXY(begin: 0.2, end: 1, duration: 250.ms, curve: Curves.easeOutBack)
                  .move(
                    begin: Offset.zero,
                    end: Offset(cos(angle) * dist, sin(angle) * dist - 60),
                    duration: 900.ms,
                    curve: Curves.easeOutCubic,
                  )
                  .rotate(end: rnd.nextDouble() * 2 - 1, duration: 900.ms)
                  .then(delay: 200.ms)
                  .fadeOut(duration: 400.ms);
            },
          ),
        Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const HunterCoin(size: 84),
                const SizedBox(height: 8),
                Text(
                  '+$amount',
                  style: numberStyle(44, color: const Color(0xFFFFD84D), weight: FontWeight.w900),
                ),
              ],
            )
            .animate()
            .scaleXY(begin: 0.4, end: 1, duration: 420.ms, curve: Curves.easeOutBack)
            .then(delay: 700.ms)
            .moveY(end: -80, duration: 450.ms, curve: Curves.easeIn)
            .fadeOut(duration: 450.ms),
      ],
    );
  }
}

class _QuestRow extends StatelessWidget {
  const _QuestRow({required this.status, required this.first});
  final QuestStatus status;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final q = status;
    final right = q.claimed
        ? 'รับแล้ว'
        : q.done
        ? 'สำเร็จ'
        : q.def.kind == QuestKind.sleepMinutes
        ? '${(q.current / 60).toStringAsFixed(1)} / ${q.def.target ~/ 60} ชม.'
        : '${formatInt(q.current)} / ${formatInt(q.def.target)}';
    final reward = Opacity(
      opacity: q.claimed ? 0.45 : 1,
      child: Container(
        margin: const EdgeInsets.only(left: 10),
        padding: const EdgeInsets.fromLTRB(3, 3, 9, 3),
        decoration: BoxDecoration(
          color: q.done && !q.claimed ? const Color(0x33FFC92E) : context.hh.card2,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: q.done && !q.claimed ? const Color(0x88FFC92E) : context.hh.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const HunterCoin(size: 18),
            const SizedBox(width: 4),
            Text(
              '+${q.def.reward}',
              style: numberStyle(12.5, color: const Color(0xFFFFD84D), weight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!first) Divider(height: 1, color: context.hh.line),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              Expanded(
                child: Text(q.def.title, style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
              ),
              Text(right, style: context.text.bodySmall?.copyWith(color: q.done ? context.hh.green : context.hh.muted)),
              reward,
            ],
          ),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: q.progress),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => LinearProgressIndicator(
              value: v,
              minHeight: 3,
              color: q.claimed ? HH.green2 : context.hh.green,
              backgroundColor: context.hh.line,
            ),
          ),
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}

class _ConnectSteps extends ConsumerWidget {
  const _ConnectSteps();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const steps = [
      'เปิดบลูทูธ แล้ววางสายรัดใกล้โทรศัพท์',
      'ปิดแอปของสายรัดก่อน (ต่อพร้อมกันสองแอปไม่ได้)',
      'กด "ค้นหาสายรัด" แล้วเลือกสายรัดของคุณ',
    ];
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'ยังไม่ได้เชื่อมสายรัด',
            style: labelCaps(color: context.hh.muted, forText: 'ไทย'),
          ),
          const SizedBox(height: 12),
          for (final (i, s) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: context.hh.tick),
                    ),
                    child: Text('${i + 1}', style: numberStyle(10.5)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s,
                      style: context.text.bodySmall?.copyWith(color: context.hh.soft, fontWeight: FontWeight.w300),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          FilledButton.icon(
            onPressed: () => DeviceScreen.open(context),
            icon: const Icon(Icons.bluetooth_searching_rounded, size: 20),
            label: const Text('ค้นหาสายรัด'),
          ),
        ],
      ),
    );
  }
}

class _ConnectedCard extends ConsumerWidget {
  const _ConnectedCard({required this.conn});
  final DeviceConnection conn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final battery = ref.watch(batteryProvider).value;
    return GlassCard(
      onTap: () => DeviceScreen.open(context),
      child: Row(
        children: [
          Icon(Icons.watch_rounded, color: context.hh.green),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'เชื่อมสายรัดแล้ว',
                  style: labelCaps(size: 9.5, color: context.hh.green, forText: 'ไทย'),
                ),
                const SizedBox(height: 4),
                Text(conn.name ?? 'สายรัด', style: context.text.bodyMedium),
              ],
            ),
          ),
          if (battery != null) Text('$battery%', style: numberStyle(16)),
          Icon(Icons.chevron_right_rounded, color: context.hh.muted),
        ],
      ),
    );
  }
}
