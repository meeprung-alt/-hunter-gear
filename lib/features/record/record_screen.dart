import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../assistant/assistant_service.dart';
import '../../core/game/game_fx.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/game/game_rules.dart';
import '../../data/game/progress.dart';
import '../../data/route/route_models.dart';
import '../../data/workout/workout_logic.dart';
import '../../data/workout/workout_models.dart';
import '../../providers.dart';
import '../event/event_controller.dart';
import '../event/event_live.dart';
import '../event/event_result_screen.dart';
import '../game/game_widgets.dart';
import '../route/route_map.dart';
import '../route/routes_screen.dart';
import 'record_controller.dart';
import 'workout_history_screen.dart';

IconData sportIcon(SportType s) => switch (s) {
  SportType.walk => Icons.directions_walk_rounded,
  SportType.run => Icons.directions_run_rounded,
  SportType.hike => Icons.hiking_rounded,
  SportType.ride => Icons.directions_bike_rounded,
  SportType.treadmill => Icons.run_circle_outlined,
  SportType.workout => Icons.sports_gymnastics_rounded,
  SportType.strength => Icons.fitness_center_rounded,
};

/// รางวัลของกิจกรรมที่จบแล้ว (XP, เหรียญ) — ตัวเลขตัวอย่างจาก [GameRules]
(int xp, int coins) workoutReward(Workout w) {
  final m = Mission.fromCode(w.mission);
  final stars = w.stars ?? 0;
  final missionS = w.routeId != null
      ? (w.routeDone ? w.movingS : 0)
      : m.progressS(zoneSeconds: w.zoneSeconds, activeS: w.movingS);
  return (GameRules.workoutXp(activeS: w.movingS, missionS: missionS, stars: stars), GameRules.workoutCoins(stars));
}

/// นับถอยหลัง 3-2-1-GO (พูด + สายรัดสั่นตอน GO) แล้วเริ่มบันทึก
Future<void> startWithCountdown(BuildContext context, WidgetRef ref) async {
  final s = ref.read(recordProvider);
  final cfg = ref.read(assistantProvider).value ?? const AssistantConfig();
  final device = ref.read(deviceServiceProvider);
  const words = ['ลุย', 'หนึ่ง', 'สอง', 'สาม'];
  final ok = await showCountdown(
    context,
    title: s.route != null ? 'เส้นทาง: ${s.route!.name}' : '${s.mission.label} · ${s.sport.label}',
    hint: s.speakOnZone ? 'เสียงนับ “สาม สอง หนึ่ง ลุย!” · เริ่มบันทึกทันทีที่ขึ้น GO' : 'เริ่มบันทึกทันทีที่ขึ้น GO',
    onTick: (n) {
      if (s.speakOnZone) AssistantPlatform.speak(words[n], cfg).catchError((_) {});
      if (n == 0 && s.vibrateOnZone) device.vibrate(seconds: 1).catchError((_) => false);
    },
  );
  if (ok) await ref.read(recordProvider.notifier).start();
}

/// H03–H05: เลือกกีฬา → บันทึกสด (HR zone + GPS) → สรุปและบันทึก
class RecordScreen extends ConsumerWidget {
  const RecordScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const Scaffold(body: GradientBackground(child: RecordScreen()))),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(recordProvider);
    return SafeArea(
      bottom: false,
      child: PopScope(
        // ระหว่างบันทึก ปุ่มย้อนกลับไม่หยุดการบันทึก (ทำงานต่อเบื้องหลัง)
        canPop: true,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: switch (s.phase) {
              RecordPhase.idle || RecordPhase.preparing => const _Setup(),
              RecordPhase.recording || RecordPhase.paused => const _Live(),
              RecordPhase.review => const _Review(),
            },
          ),
        ),
      ),
    );
  }
}

// ================================================================== Setup (H03)

class _Setup extends ConsumerWidget {
  const _Setup();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(recordProvider);
    final n = ref.read(recordProvider.notifier);
    final connected = ref.watch(connectionProvider).value?.isConnected ?? false;
    final mock = ref.watch(useMockProvider);
    final zones = HrZones(s.hrMax);
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 40),
      children: [
        ScreenHeader(
          title: 'เริ่มกิจกรรม',
          subtitle: 'บันทึกการออกกำลัง · HR Zone จากสายรัด',
          leading: IconButton(
            onPressed: () {
              n.cancelSetup();
              ref.read(eventRunProvider.notifier).clear();
              Navigator.of(context).maybePop();
            },
            icon: const Icon(Icons.chevron_left_rounded, size: 28),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'เส้นทางของฉัน',
                onPressed: () => RoutesScreen.open(context),
                icon: const Icon(Icons.route_rounded),
              ),
              IconButton(
                tooltip: 'ประวัติกิจกรรม',
                onPressed: () => WorkoutHistoryScreen.open(context),
                icon: const Icon(Icons.history_rounded),
              ),
            ],
          ),
        ),
        const EventSetupBanner(),
        if (s.route != null) _RouteSetupCard(r: s.route!, onClear: n.clearRoute) else ...[
        const SectionTitle('เลือกกีฬา'),
        // ขนาดช่องคงที่ — จอแท็บเล็ตแนวนอนจะไม่ขยายช่องจนดันเนื้อหาอื่นตกจอ
        GridView.extent(
          maxCrossAxisExtent: 112,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.05,
          children: [
            for (final sp in SportType.values)
              _SportTile(
                sport: sp,
                selected: s.phase == RecordPhase.preparing && s.sport == sp,
                onTap: () => n.choose(sp),
              ),
          ],
        ),
        ],
        if (s.phase == RecordPhase.preparing) ...[
          const SectionTitle('ความพร้อม'),
          _ReadyRow(
            icon: Icons.favorite_rounded,
            color: connected || mock ? context.hh.green : context.hh.amber,
            title: connected || mock ? 'หัวใจจากสายรัด' : 'ยังไม่ได้เชื่อมสายรัด',
            value: s.hr == null ? (connected || mock ? 'กำลังวัด…' : 'บันทึกได้ แต่ไม่มี HR Zone') : '${s.hr!.round()} bpm',
          ),
          if (s.sport.usesGps)
            _ReadyRow(
              icon: Icons.gps_fixed_rounded,
              color: switch (s.gps) {
                GpsState.ok => context.hh.green,
                GpsState.denied || GpsState.off => Colors.redAccent,
                _ => context.hh.amber,
              },
              title: 'GPS ระยะทาง/เพซ',
              value: switch (s.gps) {
                GpsState.denied => 'ไม่ได้อนุญาตตำแหน่ง — บันทึกเฉพาะเวลา/HR',
                GpsState.off => 'GPS ปิดอยู่ — เปิดในตั้งค่าเครื่อง',
                GpsState.ok => 'พร้อม',
                _ => mock ? 'จำลอง (พรีวิว)' : 'จะเริ่มหาสัญญาณเมื่อกดเริ่ม',
              },
            )
          else
            _ReadyRow(
              icon: Icons.gps_off_rounded,
              color: context.hh.muted,
              title: 'กิจกรรมในร่ม',
              value: 'ไม่ใช้ GPS — บันทึกเวลาและหัวใจ',
            ),
          if (s.route == null) ...[
            const SectionTitle('เลือกภารกิจ'),
            for (final m in Mission.values)
              _MissionTile(m: m, selected: s.mission == m, onTap: () => n.setOptions(mission: m)),
          ],
          const SectionTitle('HR Zones'),
          GlassCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'HR สูงสุด ${s.hrMax} bpm · ค่าประมาณจาก 220 − อายุ',
                        style: context.text.bodySmall?.copyWith(color: context.hh.soft),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => n.setOptions(hrMax: s.hrMax - 1),
                      icon: const Icon(Icons.remove_circle_outline, size: 20),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => n.setOptions(hrMax: s.hrMax + 1),
                      icon: const Icon(Icons.add_circle_outline, size: 20),
                    ),
                  ],
                ),
                for (var z = 5; z >= 1; z--) _ZoneRangeRow(zone: z, zones: zones),
                const SizedBox(height: 6),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: s.vibrateOnZone,
                  onChanged: (v) => n.setOptions(vibrate: v),
                  title: const Text('สายรัดสั่น 5 วินาทีเมื่อเข้าโซนใหม่'),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: s.speakOnZone,
                  onChanged: (v) => n.setOptions(speak: v),
                  title: const Text('เสียงบอกโซน'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GameButton(
            label: s.route != null ? 'เริ่มวิ่งเส้นทาง' : 'เริ่มภารกิจ',
            leading: const Icon(Icons.play_arrow_rounded),
            onPressed: () => startWithCountdown(context, ref),
          ),
          const SizedBox(height: 10),
          Text(
            'การติดตามตำแหน่งไม่ใช่ระบบฉุกเฉิน และอาจหยุดได้ถ้าระบบปิดแอป · ข้อมูลเป็นส่วนตัว (เห็นเฉพาะคุณ)',
            style: context.text.labelSmall?.copyWith(color: context.hh.muted),
            textAlign: TextAlign.center,
          ),
        ],
      ].animate(interval: 30.ms).fadeIn(duration: 250.ms),
    );
  }
}

/// การ์ดเส้นทางที่เลือกไว้ (ก่อนเริ่ม)
class _RouteSetupCard extends StatelessWidget {
  const _RouteSetupCard({required this.r, required this.onClear});
  final RouteDef r;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final g = r.ghost;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RouteMap(route: r.points, height: 180, interactive: false),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.flag_rounded, color: context.hh.gold),
                const SizedBox(width: 8),
                Expanded(child: Text(r.name, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
                TextButton(onPressed: onClear, child: const Text('ไม่ใช้เส้นทาง')),
              ],
            ),
            Text(
              '${r.sport.label} · ${(r.distanceM / 1000).toStringAsFixed(2)} กม.'
              '${g == null ? ' · ยังไม่มีเงา (รอบนี้จะเป็นเงาแรก)' : ' · แข่งกับเงา ${g.label} ${fmtClock(g.totalS)}'}',
              style: context.text.bodySmall?.copyWith(color: context.hh.soft),
            ),
            const SizedBox(height: 4),
            Text(
              'ไปที่จุดเริ่ม (จุดสีทอง) แล้วกดเริ่ม — ระบบเริ่มนับเมื่อเข้าเส้นทาง',
              style: context.text.labelSmall?.copyWith(color: context.hh.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _MissionTile extends StatelessWidget {
  const _MissionTile({required this.m, required this.selected, required this.onTap});
  final Mission m;
  final bool selected;
  final VoidCallback onTap;

  static const _colors = [HH.muted, HH.green, HH.cyan, HH.amber];

  @override
  Widget build(BuildContext context) {
    final c = _colors[m.level];
    final maxXp = GameRules.workoutXp(activeS: m.targetS, missionS: m.targetS, stars: 3);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? c : context.hh.line, width: selected ? 2 : 1),
        ),
        child: GlassCard(
          radius: 17,
          onTap: onTap,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.label, style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(m.desc, style: context.text.bodySmall?.copyWith(color: context.hh.soft)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        for (var i = 1; i <= 3; i++)
                          Icon(Icons.star_rounded, size: 16, color: i <= m.level ? c : context.hh.tick),
                        const SizedBox(width: 6),
                        Text(
                          const ['ไม่มีเป้า', 'ง่าย', 'ปานกลาง', 'ยาก'][m.level],
                          style: context.text.labelSmall?.copyWith(color: c),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Text('สูงสุด\n+$maxXp XP', textAlign: TextAlign.end, style: numberStyle(13, color: context.hh.gold)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SportTile extends StatelessWidget {
  const _SportTile({required this.sport, required this.selected, required this.onTap});
  final SportType sport;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GlassCard(
    padding: const EdgeInsets.all(6),
    tint: selected ? context.hh.green.withValues(alpha: 0.18) : null,
    onTap: onTap,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(sportIcon(sport), color: selected ? context.hh.green : context.hh.soft, size: 28),
        const SizedBox(height: 4),
        Text(
          sport.label,
          textAlign: TextAlign.center,
          maxLines: 2,
          style: context.text.labelSmall?.copyWith(color: selected ? context.hh.green : context.hh.fg),
        ),
      ],
    ),
  );
}

class _ReadyRow extends StatelessWidget {
  const _ReadyRow({required this.icon, required this.color, required this.title, required this.value});
  final IconData icon;
  final Color color;
  final String title, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: GlassCard(
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: context.text.bodyMedium)),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: context.text.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    ),
  );
}

class _ZoneRangeRow extends StatelessWidget {
  const _ZoneRangeRow({required this.zone, required this.zones});
  final int zone;
  final HrZones zones;

  @override
  Widget build(BuildContext context) {
    final (lo, hi) = zones.range(zone);
    final c = HrZones.colors[zone - 1];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 34,
            padding: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(color: c.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(6)),
            child: Text('Z$zone', textAlign: TextAlign.center, style: numberStyle(13, color: c)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(HrZones.names[zone - 1], style: context.text.bodySmall)),
          Text('$lo–$hi bpm', style: numberStyle(13, color: context.hh.soft, weight: FontWeight.w500)),
        ],
      ),
    );
  }
}

// ================================================================== Live (H04)

class _Live extends ConsumerWidget {
  const _Live();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(recordProvider);
    final n = ref.read(recordProvider.notifier);
    final paused = s.phase == RecordPhase.paused;
    final zc = s.zone == 0 ? context.hh.muted : HrZones.colors[s.zone - 1];
    return Column(
      children: [
        ScreenHeader(
          title: s.sport.label,
          subtitle: paused ? 'พักอยู่' : 'กำลังบันทึก',
          leading: IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.expand_more_rounded, size: 28),
          ),
        ),
        if (s.message != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(s.message!, style: context.text.bodySmall?.copyWith(color: context.hh.amber)),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
            children: [
              Center(
                child: Text(
                  fmtDuration(s.activeS),
                  style: numberStyle(64, color: paused ? context.hh.muted : context.hh.fg),
                ).animate(target: paused ? 1 : 0).fade(end: 0.6),
              ),
              Center(
                child: Text(
                  'เวลาเคลื่อนที่ ${fmtDuration(s.movingS)} · รวม ${fmtDuration(s.elapsedS)}',
                  style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                ),
              ),
              const SizedBox(height: 14),
              // หัวใจ + โซน
              AnimatedContainer(
                duration: 400.ms,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: zc.withValues(alpha: 0.12),
                  border: Border.all(color: zc.withValues(alpha: 0.6), width: 1.5),
                ),
                child: Row(
                  children: [
                    Icon(Icons.favorite_rounded, color: zc, size: 30)
                        .animate(onPlay: (c) => c.repeat(reverse: true))
                        .scaleXY(end: 1.15, duration: 450.ms),
                    const SizedBox(width: 12),
                    Text(s.hr == null ? '—' : '${s.hr!.round()}', style: numberStyle(44, color: zc)),
                    const SizedBox(width: 4),
                    Text('bpm', style: context.text.bodySmall?.copyWith(color: context.hh.muted)),
                    const Spacer(),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(s.zone == 0 ? 'ต่ำกว่าโซน' : 'ZONE ${s.zone}', style: numberStyle(22, color: zc)),
                        Text(
                          s.zone == 0 ? 'อุ่นเครื่อง' : HrZones.names[s.zone - 1],
                          style: context.text.labelSmall?.copyWith(color: context.hh.soft),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _ZoneBar(seconds: s.zoneSeconds, current: s.zone),
              const SizedBox(height: 12),
              const EventLiveCard(),
              if (s.route != null) _RouteLiveCard(s: s) else _MissionCard(s: s),
              const SizedBox(height: 12),
              if (s.sport.usesGps) ...[_LiveMap(s: s), const SizedBox(height: 12)],
              Row(
                children: [
                  if (s.sport.usesGps) ...[
                    Expanded(child: _Stat(label: 'ระยะทาง (กม.)', value: fmtKm(s.distanceM))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Stat(
                        label: 'เพซเฉลี่ย /กม.',
                        value: fmtPace(s.distanceM > 0 ? s.movingS / (s.distanceM / 1000) : null),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(child: _Stat(label: 'HR เฉลี่ย', value: s.avgHr?.toString() ?? '—')),
                  const SizedBox(width: 8),
                  Expanded(child: _Stat(label: 'HR สูงสุด', value: s.maxHr?.toString() ?? '—')),
                ],
              ),
              if (s.sport.usesGps) ...[
                const SizedBox(height: 8),
                Text(
                  switch (s.gps) {
                    GpsState.ok => 'GPS ดี · ±${s.gpsAccuracy?.round() ?? '-'} ม. · ${s.points} จุด',
                    GpsState.weak => 'GPS อ่อน (±${s.gpsAccuracy?.round() ?? '-'} ม.) — ไม่นับจุดที่คลาดเคลื่อน',
                    GpsState.denied => 'ไม่ได้อนุญาตตำแหน่ง — ไม่มีระยะทาง',
                    GpsState.off => 'GPS ปิดอยู่',
                    _ => 'กำลังหาสัญญาณ GPS… (ออกที่โล่งจะเร็วขึ้น)',
                  },
                  style: context.text.labelSmall?.copyWith(color: s.gps == GpsState.ok ? context.hh.green : context.hh.amber),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(14, 8, 14, 16 + MediaQuery.paddingOf(context).bottom),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    backgroundColor: paused ? context.hh.green : context.hh.amber,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: paused ? n.resume : n.pause,
                  icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                  label: Text(paused ? 'เล่นต่อ' : 'พัก'),
                ),
              ),
              if (paused) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                    onPressed: n.finish,
                    icon: const Icon(Icons.stop_rounded),
                    label: const Text('จบกิจกรรม'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// แผนที่สดระหว่างบันทึก: เส้นทางเป้าหมาย + เส้นที่วิ่ง + ตัวเรา + เงา
class _LiveMap extends ConsumerWidget {
  const _LiveMap({required this.s});
  final RecordState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = ref.read(recordProvider.notifier).livePoints;
    final r = s.route;
    final me = track.isEmpty ? null : (track.last.lat, track.last.lon);
    (double, double)? ghost;
    if (r != null && r.ghost != null && s.routeStarted) {
      ghost = pointAt(r.points, r.ghost!.distanceAt(s.activeS.toDouble()));
    }
    return RouteMap(
      route: r?.points ?? const [],
      track: track,
      me: me,
      ghost: ghost,
      ghostLabel: r?.ghost == null ? null : 'เงา ${r!.ghost!.label}',
      follow: me != null,
      height: 240,
    );
  }
}

/// ความคืบหน้าตามเส้นทาง + ส่วนต่างกับเงา
class _RouteLiveCard extends StatelessWidget {
  const _RouteLiveCard({required this.s});
  final RecordState s;

  @override
  Widget build(BuildContext context) {
    final r = s.route!;
    final gap = s.routeGapS;
    final ahead = gap != null && gap < 0;
    final c = gap == null ? context.hh.soft : (gap.abs() < 3 ? context.hh.cyan : (ahead ? context.hh.green : context.hh.amber));
    final off = (s.routeOffM ?? 0) > 40;
    final String status;
    if (!s.routeStarted) {
      status = s.toStartM == null ? 'กำลังหาตำแหน่ง…' : 'ไปที่จุดเริ่ม อีก ${s.toStartM!.round()} ม.';
    } else if (off) {
      status = 'ออกนอกเส้นทาง ${s.routeOffM!.round()} ม.';
    } else {
      status = 'อยู่บนเส้นทาง';
    }
    final gapText = gap == null
        ? (r.ghost == null ? 'รอบแรก — คุณคือเงาคนแรก' : 'เงาออกตัวแล้ว…')
        : gap.abs() < 3
        ? 'สูสีกับเงา!'
        : '${ahead ? 'นำหน้า' : 'ตามหลัง'}เงา ${fmtClock(gap.abs())}';
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.hh.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: off ? context.hh.amber : c, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(ahead ? Icons.keyboard_double_arrow_up_rounded : Icons.flag_rounded, color: c, size: 28),
              const SizedBox(width: 8),
              Expanded(
                child: Text(gapText, style: context.text.titleMedium?.copyWith(color: c, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'เส้นทาง: ${r.name}',
                  style: context.text.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${(s.routeProgressM / 1000).toStringAsFixed(2)} / ${(r.distanceM / 1000).toStringAsFixed(2)} กม.',
                style: numberStyle(14, color: context.hh.soft),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: r.distanceM <= 0 ? 0 : (s.routeProgressM / r.distanceM).clamp(0, 1),
              minHeight: 12,
              color: context.hh.green,
              backgroundColor: context.hh.line,
            ),
          ),
          const SizedBox(height: 6),
          Text(status, style: context.text.labelSmall?.copyWith(color: off || !s.routeStarted ? context.hh.amber : context.hh.green)),
        ],
      ),
    );
  }
}

/// ความคืบหน้าภารกิจ + คอมโบ + XP สะสม (ระหว่างเล่น)
class _MissionCard extends StatelessWidget {
  const _MissionCard({required this.s});
  final RecordState s;

  @override
  Widget build(BuildContext context) {
    final m = s.mission;
    final inTarget = s.zone > 0 && m.inTarget(s.zone);
    final done = s.missionS >= m.targetS;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'ภารกิจ: ${m.label}',
                  style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                done ? 'สำเร็จ!' : '${fmtDuration(s.missionS)} / ${fmtDuration(m.targetS)}',
                style: numberStyle(14, color: done ? context.hh.gold : context.hh.soft),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: s.missionProgress),
              duration: const Duration(milliseconds: 500),
              builder: (_, v, __) => LinearProgressIndicator(
                value: v,
                minHeight: 12,
                color: done ? context.hh.gold : context.hh.cyan,
                backgroundColor: context.hh.line,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.bolt_rounded, size: 18, color: inTarget ? context.hh.green : context.hh.muted),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  m == Mission.free
                      ? 'ฟรีสไตล์ — ได้ดาวตามเวลาที่ออกกำลัง'
                      : inTarget
                      ? 'อยู่ในโซนเป้าหมาย'
                      : 'โซนเป้าหมาย Z${m.minZone}${m.maxZone > m.minZone ? '–Z${m.maxZone}' : ''}',
                  style: context.text.labelSmall?.copyWith(color: inTarget ? context.hh.green : context.hh.muted),
                ),
              ),
              if (s.combo > 0)
                Text('COMBO x${s.combo}', style: numberStyle(15, color: context.hh.green, weight: FontWeight.w800))
                    .animate(key: ValueKey(s.combo))
                    .scaleXY(begin: 1.6, end: 1, duration: 400.ms, curve: Curves.elasticOut),
              const SizedBox(width: 12),
              Text('+${s.liveXp} XP', style: numberStyle(15, color: context.hh.gold, weight: FontWeight.w800)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) => GlassCard(
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
    child: Column(
      children: [
        Text(value, style: numberStyle(22)),
        const SizedBox(height: 2),
        Text(label, style: context.text.labelSmall?.copyWith(color: context.hh.muted), textAlign: TextAlign.center),
      ],
    ),
  );
}

/// แถบสัดส่วนเวลาในแต่ละโซน
class _ZoneBar extends StatelessWidget {
  const _ZoneBar({required this.seconds, this.current = 0});
  final List<int> seconds;
  final int current;

  @override
  Widget build(BuildContext context) {
    final total = seconds.fold<int>(0, (a, b) => a + b);
    return Column(
      children: [
        for (var z = 5; z >= 1; z--)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    'Z$z',
                    style: numberStyle(12, color: z == current ? HrZones.colors[z - 1] : context.hh.muted),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : seconds[z - 1] / total,
                      minHeight: 8,
                      backgroundColor: context.hh.line,
                      color: HrZones.colors[z - 1],
                    ),
                  ),
                ),
                SizedBox(
                  width: 56,
                  child: Text(
                    fmtDuration(seconds[z - 1]),
                    textAlign: TextAlign.end,
                    style: numberStyle(12, color: context.hh.soft, weight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ================================================================== Review (H05)

class _Review extends ConsumerStatefulWidget {
  const _Review();

  @override
  ConsumerState<_Review> createState() => _ReviewState();
}

class _ReviewState extends ConsumerState<_Review> {
  final _title = TextEditingController();
  final _notes = TextEditingController();
  int? _rpe;
  bool _saving = false;

  /// แสดงจอชนะครั้งเดียวต่อกิจกรรม (กลับมาหน้านี้อีกไม่แสดงซ้ำ)
  static final _celebrated = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _victory());
  }

  Future<void> _victory() async {
    final d = ref.read(recordProvider).draft;
    if (d == null || !mounted || !_celebrated.add(d.id)) return;
    final stars = d.stars ?? 0;
    final (xp, coins) = workoutReward(d);
    final m = Mission.fromCode(d.mission);
    final st = ref.read(recordProvider);
    final route = st.route;
    String? routeNote;
    var title = stars == 3 ? 'ภารกิจสำเร็จ!' : (stars > 0 ? 'จบภารกิจ!' : 'สั้นไปนิด');
    final ev = ref.read(eventRunProvider);
    if (ev != null) {
      final e = ev.event;
      final reached = e.hasRoute ? d.routeDone : (d.distanceM ?? 0) >= e.distanceM * 0.98;
      title = reached ? 'เข้าเส้นชัย!' : 'ยังไม่ครบระยะงาน';
      routeNote = reached
          ? 'กดบันทึกเพื่อส่งผลงาน ${e.title}'
          : 'วิ่งได้ ${fmtKm(e.hasRoute ? st.routeProgressM : d.distanceM)} จาก ${e.km} กม. — บันทึกเป็นกิจกรรมทั่วไป';
    } else if (route != null) {
      final g = route.ghost;
      final t = st.routeTimeS;
      if (!d.routeDone) {
        title = 'ยังไม่ถึงเส้นชัย';
        routeNote = 'วิ่งไป ${(st.routeProgressM / 1000).toStringAsFixed(2)} จาก ${(route.distanceM / 1000).toStringAsFixed(2)} กม.';
      } else if (g == null) {
        title = 'เส้นชัย! เงาแรกของคุณ';
        routeNote = 'ครั้งหน้าจะได้แข่งกับรอบนี้ (${fmtClock(t ?? 0)})';
      } else {
        title = stars == 3 ? (g.name != null ? 'ชนะ ${g.name}!' : 'ทำลายสถิติ!') : 'ถึงเส้นชัย!';
        routeNote = 'คุณ ${fmtClock(t ?? 0)} · เงา ${g.label} ${fmtClock(g.totalS)}';
      }
    }
    if (!mounted) return;
    await showVictory(
      context,
      title: title,
      stars: stars,
      xp: xp,
      coins: coins,
      stats: [
        ('เวลา', fmtDuration(d.movingS)),
        ('HR สูงสุด', d.maxHr?.toString() ?? '—'),
        if (d.distanceM != null) ('กม.', fmtKm(d.distanceM)) else ('HR เฉลี่ย', d.avgHr?.toString() ?? '—'),
      ],
      note: routeNote ??
          (stars == 0
          ? 'ออกกำลังอย่างน้อย 1 นาทีเพื่อรับดาวและ XP'
          : stars < 3
          ? 'ดาวดวงที่ 3: ${m.desc}'
          : null),
      button: 'ต่อไป: บันทึกและรับรางวัล',
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _confirmDiscard() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ทิ้งกิจกรรมนี้?'),
        content: const Text('ข้อมูลการบันทึกครั้งนี้จะถูกลบ และกู้คืนไม่ได้'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ทิ้ง')),
        ],
      ),
    );
    if (ok == true) {
      ref.read(eventRunProvider.notifier).clear();
      await ref.read(recordProvider.notifier).discard();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(recordProvider).draft;
    if (d == null) return const SizedBox.shrink();
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 40),
      children: [
        ScreenHeader(title: 'สรุปกิจกรรม', subtitle: d.sport.label),
        WorkoutSummaryCard(w: d),
        const SectionTitle('รายละเอียด'),
        TextField(
          controller: _title,
          decoration: InputDecoration(labelText: 'ชื่อกิจกรรม', hintText: d.sport.label),
        ),
        const SizedBox(height: 8),
        TextField(controller: _notes, maxLines: 2, decoration: const InputDecoration(labelText: 'บันทึกเพิ่มเติม')),
        const SizedBox(height: 12),
        Text('เหนื่อยแค่ไหน (0 = สบาย, 10 = สุดแรง)', style: context.text.bodySmall?.copyWith(color: context.hh.soft)),
        Wrap(
          spacing: 6,
          children: [
            for (var i = 0; i <= 10; i++)
              ChoiceChip(
                label: Text('$i'),
                selected: _rpe == i,
                onSelected: (_) => setState(() => _rpe = i),
              ),
          ],
        ),
        const SizedBox(height: 16),
        GameButton(
          label: _saving ? 'กำลังบันทึก…' : 'บันทึก · รับ +${workoutReward(d).$1} XP',
          leading: const Icon(Icons.check_rounded),
          onPressed: _saving
              ? null
              : () async {
                  setState(() => _saving = true);
                  final nav = Navigator.of(context);
                  final messenger = ScaffoldMessenger.of(context);
                  // เก็บข้อมูลงานวิ่งไว้ก่อน (บันทึกเสร็จ สถานะการบันทึกจะถูกล้าง)
                  final ev = ref.read(eventRunProvider);
                  final routeTimeS = ref.read(recordProvider).routeTimeS;
                  final w = await ref
                      .read(recordProvider.notifier)
                      .save(title: _title.text.trim(), notes: _notes.text.trim(), rpe: _rpe);
                  if (w != null) {
                    final (xp, coins) = workoutReward(w);
                    final a = await ref
                        .read(progressProvider.notifier)
                        .award('workout-${w.id}', xp: xp, coins: coins);
                    celebrate(a, reason: 'บันทึก${w.sport.label}แล้ว');
                    ref.read(eventRunProvider.notifier).clear();
                    if (ev != null) {
                      final r = await submitEventResult(ref, ev, w, routeDone: w.routeDone, routeTimeS: routeTimeS);
                      if (r != null) {
                        celebrate(await awardEvent(ref, r), reason: 'เข้าเส้นชัย ${ev.event.title}');
                        await nav.pushReplacement(
                          MaterialPageRoute<void>(
                            builder: (_) => Scaffold(body: GradientBackground(child: EventResultScreen(r: r))),
                          ),
                        );
                        return;
                      }
                      messenger.showSnackBar(
                        SnackBar(content: Text('ยังไม่ครบระยะ ${ev.event.title} — บันทึกเป็นกิจกรรมทั่วไป')),
                      );
                    }
                    await nav.pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(body: GradientBackground(child: WorkoutDetailScreen(id: w.id))),
                      ),
                    );
                  }
                },
        ),
        TextButton(onPressed: _confirmDiscard, child: const Text('ทิ้งกิจกรรมนี้')),
        Text(
          'บันทึกเป็นส่วนตัว · ยังไม่ผ่านการตรวจสอบสำหรับการแข่งขัน',
          textAlign: TextAlign.center,
          style: context.text.labelSmall?.copyWith(color: context.hh.muted),
        ),
      ],
    );
  }
}

/// การ์ดสรุป ใช้ทั้งหน้า review และหน้ารายละเอียด
class WorkoutSummaryCard extends StatelessWidget {
  const WorkoutSummaryCard({super.key, required this.w});
  final Workout w;

  @override
  Widget build(BuildContext context) {
    final cells = <(String, String)>[
      ('เวลาเคลื่อนที่', fmtDuration(w.movingS)),
      if (w.distanceM != null) ('ระยะทาง กม.', fmtKm(w.distanceM)),
      if (w.distanceM != null) ('เพซ /กม.', fmtPace(w.paceSPerKm)),
      ('HR เฉลี่ย', w.avgHr?.toString() ?? '—'),
      ('HR สูงสุด', w.maxHr?.toString() ?? '—'),
      ('แคลอรี่ (ประมาณ)', w.kcalEstimate == null ? '—' : w.kcalEstimate!.round().toString()),
    ];
    final hasZones = w.zoneSeconds.any((z) => z > 0);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            runSpacing: 10,
            children: [
              for (final (label, value) in cells)
                SizedBox(
                  width: 110,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value, style: numberStyle(22)),
                      Text(label, style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
                    ],
                  ),
                ),
            ],
          ),
          if (hasZones) ...[
            const SizedBox(height: 12),
            Text('เวลาในแต่ละโซน', style: context.text.bodySmall?.copyWith(color: context.hh.soft)),
            const SizedBox(height: 4),
            _ZoneBar(seconds: w.zoneSeconds),
          ],
          const SizedBox(height: 8),
          Text(
            'ที่มา: ${w.sources.isEmpty ? 'จับเวลาในแอป' : w.sources.map((s) => s.label).join(' · ')}'
            '${w.hrMax != null ? ' · HRmax ${w.hrMax}' : ''}'
            '${w.gpsCoverage != null ? ' · GPS ใช้ได้ ${(w.gpsCoverage! * 100).round()}%' : ''}',
            style: context.text.labelSmall?.copyWith(color: context.hh.muted),
          ),
        ],
      ),
    );
  }
}
