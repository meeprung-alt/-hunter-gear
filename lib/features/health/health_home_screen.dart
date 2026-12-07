import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'health_monitor_screen.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/health_repository.dart';
import '../../data/hunter_logic.dart';
import '../../providers.dart';
import 'health_common.dart';
import 'live_strip.dart';
import '../game/game_widgets.dart';
import '../sleep/sleep_screen.dart';
import '../record/record_controller.dart';
import '../record/record_screen.dart';
import '../route/routes_screen.dart';
import '../../data/workout/workout_logic.dart';
import '../../data/models/health_models.dart';

/// จอที่ 1: Hunter Health — ลูกแก้ว Hunter Score + ก้าววันนี้ + สรุป
class HealthHomeScreen extends ConsumerStatefulWidget {
  const HealthHomeScreen({super.key});

  @override
  ConsumerState<HealthHomeScreen> createState() => _HealthHomeScreenState();
}

class _HealthHomeScreenState extends ConsumerState<HealthHomeScreen> {
  /// 0 = วันนี้, 1 = เมื่อวาน, ...
  var _back = 0;
  var _autoSynced = false;

  Future<void> _sync() async {
    HapticFeedback.mediumImpact();
    await ref.read(syncProvider.notifier).run(days: 3, loot: true);
    final err = ref.read(syncProvider).error;
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ซิงก์ไม่สำเร็จ: $err')));
    }
  }

  void _explain() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.hh.card,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('HUNTER SCORE คิดอย่างไร', style: labelCaps(size: 12, forText: 'ไทย')),
          const SizedBox(height: 12),
          for (final (k, v) in const [
            ('ก้าวเดิน 50%', 'เต็มเมื่อเดินครบ 10,000 ก้าว'),
            ('การนอน 30%', 'เต็มเมื่อนอน 7–9 ชั่วโมง'),
            ('หัวใจขณะพัก 20%', 'ยิ่งต่ำ (ในช่วงปกติ) ยิ่งได้คะแนนมาก'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  SizedBox(width: 130, child: Text(k, style: ctx.text.bodyMedium)),
                  Expanded(
                    child: Text(v, style: ctx.text.bodySmall?.copyWith(color: context.hh.muted)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'ถ้าข้อมูลตัวไหนไม่มี น้ำหนักจะถูกกระจายไปตัวที่มี',
            style: ctx.text.bodySmall?.copyWith(color: context.hh.muted),
          ),
          const HealthDisclaimer(),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final dash = ref.watch(dashboardProvider);
    final sync = ref.watch(syncProvider);
    final lastSync = ref.watch(settingsProvider).value?.lastSync;

    // โหมดเดโม: เติมข้อมูลตัวอย่างให้อัตโนมัติครั้งแรก
    final data = dash.value;
    if (!_autoSynced &&
        ref.watch(useMockProvider) &&
        data != null &&
        data.today.avgHr == null &&
        data.today.sleep == null) {
      _autoSynced = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
    }

    final content = dash.value == null ? null : _content(dash.value!);
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _sync,
        color: context.hh.green,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 110),
          children: [
            ScreenHeader(
              title: 'Hunter Health',
              subtitle: sync.running ? 'กำลังซิงก์…' : updatedAgo(lastSync),
              leading: IconButton(
                tooltip: 'ซิงก์ข้อมูล',
                onPressed: sync.running ? null : _sync,
                icon: const Icon(Icons.sync_rounded, size: 22),
              ),
              trailing: IconButton(
                tooltip: 'วิธีคิดคะแนน',
                onPressed: _explain,
                icon: const Icon(Icons.info_outline_rounded, size: 22),
              ),
              below: [
                if (sync.running)
                  LinearProgressIndicator(
                    value: sync.progress > 0 ? sync.progress : null,
                    minHeight: 2,
                    color: HH.green,
                    backgroundColor: HH.line,
                  ),
                const PlayerHud(),
                ...?content?.$1,
              ],
            ),
            ...dash.when(
              loading: () => [const SizedBox(height: 300, child: Center(child: CircularProgressIndicator()))],
              error: (e, _) => [Padding(padding: const EdgeInsets.all(24), child: Text('โหลดข้อมูลไม่สำเร็จ\n$e'))],
              data: (_) => content!.$2,
            ),
          ],
        ),
      ),
    );
  }

  /// (ส่วนหัวมืด: เลือกวัน + ลูกแก้ว, ส่วนเนื้อหาสีขาว)
  (List<Widget>, List<Widget>) _content(DashboardData d) {
    final profile = ref.watch(profileProvider);
    final maxBack = d.days.length - 1;
    final i = d.days.length - 1 - _back;
    final day = d.days[i];
    final prev = i > 0 ? d.days[i - 1] : null;
    final score = HunterLogic.score(day, previous: prev);
    final summary = HunterLogic.coachSummary(day, history: d.days.sublist(0, i), profile: profile, score: score);
    final steps = day.steps ?? 0;
    final goal = profile.stepGoal;

    return (
      [
        // context ของ Builder = โซนมืด (อยู่ใน HeadBand)
        Builder(
          builder: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // เลือกวัน ‹ วันนี้ · 3 ธ.ค. ›
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed: _back < maxBack ? () => setState(() => _back++) : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                    color: context.hh.muted,
                  ),
                  Text(
                    '${_back == 0
                        ? 'วันนี้'
                        : _back == 1
                        ? 'เมื่อวาน'
                        : '$_back วันก่อน'} · ${thaiShortDate(day.date)}',
                    style: labelCaps(size: 11, forText: 'ไทย'),
                  ),
                  IconButton(
                    onPressed: _back > 0 ? () => setState(() => _back--) : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                    color: context.hh.muted,
                  ),
                ],
              ),
              // แตะลูกแก้ว → หน้ารวมค่าทั้งหมด (Monitor)
              Center(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    HealthMonitorScreen.open(context);
                  },
                  child: ParticleOrb(
                    size: 290,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        score == null
                            ? Text('--', style: numberStyle(52))
                            : AnimatedNumber(
                                key: ValueKey(day.date),
                                value: score.score.toDouble(),
                                style: numberStyle(52),
                              ),
                        const SizedBox(height: 8),
                        Text('HUNTER SCORE', style: labelCaps()),
                        if (score?.delta case final delta?) ...[
                          const SizedBox(height: 8),
                          Text(
                            delta == 0
                                ? 'เท่ากับเมื่อวาน'
                                : delta > 0
                                ? 'ดีกว่าเมื่อวาน $delta คะแนน'
                                : 'น้อยกว่าเมื่อวาน ${-delta} คะแนน',
                            style: context.text.labelMedium?.copyWith(
                              color: delta >= 0 ? context.hh.green : context.hh.amber,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Text(
                          'แตะเพื่อดูค่าทั้งหมด ›',
                          style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
      [
        if (_back == 0) const LiveStrip(),
        if (_back == 0) const _RecordCta(),
        if (_back == 0) const LeagueCard(),
        if (_back == 0) const _RoutesTeaser(),
        if (_back == 0) const _SleepTeaser(),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(_back == 0 ? 'ก้าววันนี้' : 'ก้าว', style: labelCaps(forText: 'ไทย')),
                  const Spacer(),
                  AnimatedNumber(
                    key: ValueKey('s${day.date}'),
                    value: steps.toDouble(),
                    style: numberStyle(20),
                    grouped: true,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TickGauge(ratio: goal == 0 ? 0 : steps / goal, labels: ['0', formatInt(goal ~/ 2), formatInt(goal)]),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(summary.title, style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(
                summary.body,
                style: context.text.bodySmall?.copyWith(
                  color: context.hh.soft,
                  fontWeight: FontWeight.w300,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: () => ref.read(tabProvider.notifier).go(TabNotifier.coach),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text('HUNTER COACH ›', style: labelCaps(color: context.hh.cyan)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// ปุ่มเริ่มกิจกรรม (≤ 2 แตะจากหน้า Health — PRD §2) / แถบกำลังบันทึกเมื่อมีการบันทึกค้างอยู่
class _RecordCta extends ConsumerWidget {
  const _RecordCta();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(recordProvider);
    if (r.active || r.phase.name == 'review') {
      final paused = r.phase.name == 'paused';
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: GlassCard(
          tint: (paused ? context.hh.amber : context.hh.green).withValues(alpha: 0.15),
          onTap: () => RecordScreen.open(context),
          child: Row(
            children: [
              Icon(
                paused ? Icons.pause_circle_rounded : Icons.fiber_manual_record_rounded,
                color: paused ? context.hh.amber : const Color(0xFFFF4D6D),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  r.phase.name == 'review'
                      ? 'รอบันทึก: ${r.sport.label}'
                      : '${paused ? 'พัก' : 'กำลังบันทึก'}: ${r.sport.label}',
                  style: context.text.titleSmall,
                ),
              ),
              Text(fmtDuration(r.activeS), style: numberStyle(18)),
              if (r.hr != null) ...[
                const SizedBox(width: 10),
                Text('♥ ${r.hr!.round()}', style: numberStyle(14, color: const Color(0xFFFF4D6D))),
              ],
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: GameButton(
        label: 'เริ่มภารกิจ',
        leading: const Icon(Icons.directions_run_rounded),
        onPressed: () => RecordScreen.open(context),
      ),
    );
  }
}

/// ทางเข้า "เส้นทางของฉัน" — วิ่งแข่งกับเงา / ท้าเพื่อน
class _RoutesTeaser extends ConsumerWidget {
  const _RoutesTeaser();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routes = ref.watch(routesProvider).value ?? const [];
    final dares = routes.where((r) => r.fromFriend && r.myBestS == null).length;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: GlassCard(
        onTap: () => RoutesScreen.open(context),
        child: Row(
          children: [
            Icon(Icons.route_rounded, color: context.hh.green, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('เส้นทางของฉัน', style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  Text(
                    routes.isEmpty
                        ? 'วิ่งแข่งกับเงาตัวเอง · ท้าเพื่อน'
                        : '${routes.length} เส้นทาง${dares > 0 ? ' · คำท้ารอคุณ $dares' : ''}',
                    style: context.text.bodySmall?.copyWith(color: dares > 0 ? context.hh.gold : context.hh.muted),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: context.hh.muted),
          ],
        ),
      ),
    );
  }
}

/// การ์ดการนอนเมื่อคืนบนหน้าหลัก → หน้าการนอนแบบเต็ม
class _SleepTeaser extends ConsumerWidget {
  const _SleepTeaser();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nights = ref.watch(sleepNightsProvider).value ?? const [];
    final a = nights.isEmpty ? null : nights.last;
    final fresh = a != null && DateTime.now().difference(a.session.date).inDays <= 1;
    const purple = Color(0xFF9D8FFF);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: GlassCard(
        onTap: () => SleepScreen.open(context),
        child: Row(
          children: [
            const Icon(Icons.bedtime_rounded, color: purple),
            const SizedBox(width: 12),
            Expanded(
              child: fresh
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'การนอนเมื่อคืน · ${a.label}',
                          style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'หลับ ${a.asleepMinutes ~/ 60} ชม. ${a.asleepMinutes % 60} น. · หลับลึก ${a.minutes(SleepStage.deep)} น. '
                          '(${(a.pct(SleepStage.deep) * 100).round()}%)',
                          style: context.text.bodySmall?.copyWith(color: context.hh.soft),
                        ),
                      ],
                    )
                  : Text(
                      'ยังไม่มีข้อมูลการนอนเมื่อคืน — ใส่สายรัดนอนคืนนี้',
                      style: context.text.bodySmall?.copyWith(color: context.hh.soft),
                    ),
            ),
            if (fresh) ...[Text('${a.score}', style: numberStyle(24, color: purple)), const SizedBox(width: 4)],
            Icon(Icons.chevron_right_rounded, color: context.hh.muted),
          ],
        ),
      ),
    );
  }
}
