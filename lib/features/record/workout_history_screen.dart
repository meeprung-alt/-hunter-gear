import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/workout/workout_logic.dart';
import '../../data/workout/workout_models.dart';
import '../../providers.dart';
import '../route/route_map.dart';
import '../route/routes_screen.dart';
import '../route/share_card.dart';
import 'record_controller.dart';
import 'record_screen.dart';

const _thMonths = ['ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'];

String _when(DateTime utc) {
  final t = utc.toLocal();
  return '${t.day} ${_thMonths[t.month - 1]} · ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

// ================================================================== H07 history

class WorkoutHistoryScreen extends ConsumerWidget {
  const WorkoutHistoryScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: GradientBackground(child: WorkoutHistoryScreen())),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(workoutsProvider);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 40),
        children: [
          ScreenHeader(
            title: 'ประวัติกิจกรรม',
            subtitle: 'ส่วนตัว · เก็บในเครื่อง',
            leading: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.chevron_left_rounded, size: 28),
            ),
            trailing: TextButton.icon(
              onPressed: () => showManualLog(context),
              icon: const Icon(Icons.edit_note_rounded, size: 18),
              label: const Text('บันทึกเอง'),
            ),
          ),
          ...list.when(
            loading: () => [const Center(child: CircularProgressIndicator())],
            error: (e, _) => [Text('โหลดไม่ได้: $e', style: const TextStyle(color: Colors.redAccent))],
            data: (items) => items.isEmpty
                ? [
                    const SizedBox(height: 60),
                    Icon(Icons.directions_run_rounded, size: 56, color: context.hh.muted),
                    const SizedBox(height: 10),
                    Text(
                      'ยังไม่มีกิจกรรม\nกด "เริ่มกิจกรรม" ที่หน้า Health หรือ "บันทึกเอง" ด้านบน',
                      textAlign: TextAlign.center,
                      style: context.text.bodyMedium?.copyWith(color: context.hh.soft),
                    ),
                  ]
                : [_WeekSummary(items: items), const SectionTitle('ล่าสุด'), for (final w in items) _WorkoutTile(w: w)],
          ),
        ].animate(interval: 30.ms).fadeIn(duration: 250.ms),
      ),
    );
  }
}

class _WeekSummary extends StatelessWidget {
  const _WeekSummary({required this.items});
  final List<Workout> items;

  @override
  Widget build(BuildContext context) {
    final since = DateTime.now().toUtc().subtract(const Duration(days: 7));
    final week = items.where((w) => w.startedAt.isAfter(since)).toList();
    final minutes = week.fold<int>(0, (a, w) => a + w.movingS) ~/ 60;
    final km = week.fold<double>(0, (a, w) => a + (w.distanceM ?? 0)) / 1000;
    return GlassCard(
      child: Row(
        children: [
          Expanded(
            child: _Big(value: '${week.length}', label: 'ครั้ง / 7 วัน'),
          ),
          Expanded(
            child: _Big(value: '$minutes', label: 'นาทีเคลื่อนที่'),
          ),
          Expanded(
            child: _Big(value: km.toStringAsFixed(1), label: 'กม.'),
          ),
        ],
      ),
    );
  }
}

class _Big extends StatelessWidget {
  const _Big({required this.value, required this.label});
  final String value, label;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(value, style: numberStyle(26, color: context.hh.green)),
      Text(label, style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
    ],
  );
}

class _WorkoutTile extends StatelessWidget {
  const _WorkoutTile({required this.w});
  final Workout w;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: GlassCard(
      onTap: () => WorkoutDetailScreen.open(context, w.id),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: context.hh.green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
            child: Icon(sportIcon(w.sport), color: context.hh.green),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(w.displayTitle, style: context.text.titleSmall),
                Text(
                  '${_when(w.startedAt)}${w.isManual ? ' · บันทึกเอง' : ''}',
                  style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(fmtDuration(w.movingS), style: numberStyle(16)),
              Text(
                w.distanceM != null ? '${fmtKm(w.distanceM)} กม.' : (w.avgHr != null ? '♥ ${w.avgHr}' : ''),
                style: context.text.labelSmall?.copyWith(color: context.hh.soft),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

// ================================================================== H06 detail

final _workoutProvider = FutureProvider.autoDispose.family<Workout?, String>((ref, id) async {
  final store = await ref.watch(workoutStoreProvider.future);
  ref.watch(workoutsProvider); // รีเฟรชเมื่อแก้/ลบ
  return store.get(id);
});

class WorkoutDetailScreen extends ConsumerWidget {
  const WorkoutDetailScreen({super.key, required this.id});
  final String id;

  static Future<void> open(BuildContext context, String id) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: GradientBackground(child: WorkoutDetailScreen(id: id)),
      ),
    ),
  );

  Future<void> _delete(BuildContext context, WidgetRef ref, Workout w) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ลบกิจกรรมนี้?'),
        content: Text('${w.displayTitle} · ${_when(w.startedAt)}\nลบแล้วกู้คืนไม่ได้'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ลบ')),
        ],
      ),
    );
    if (ok != true) return;
    final store = await ref.read(workoutStoreProvider.future);
    await store.delete(w.id);
    ref.invalidate(workoutsProvider);
    if (context.mounted) Navigator.of(context).maybePop();
  }

  Future<void> _shareCard(BuildContext context, WidgetRef ref, Workout w) async {
    String? routeName;
    if (w.routeId != null) {
      final store = await ref.read(workoutStoreProvider.future);
      routeName = (await store.route(w.routeId!))?.name;
    }
    if (context.mounted) await showShareCard(context, ShareCardData.fromWorkout(w, routeName: routeName));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = ref.watch(_workoutProvider(id)).value;
    return SafeArea(
      bottom: false,
      child: w == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 40),
              children: [
                ScreenHeader(
                  title: w.displayTitle,
                  subtitle: '${w.sport.label} · ${_when(w.startedAt)}',
                  leading: IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.chevron_left_rounded, size: 28),
                  ),
                  trailing: IconButton(
                    tooltip: 'ลบ',
                    onPressed: () => _delete(context, ref, w),
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                ),
                WorkoutSummaryCard(w: w),
                const SizedBox(height: 10),
                GameButton(
                  label:
                      'แชร์ลง Facebook · ${(w.distanceM ?? 0) > 0 ? '${((w.distanceM ?? 0) / 1000).toStringAsFixed(2)} กม.' : 'รูปสรุป'}',
                  leading: const Icon(Icons.ios_share_rounded),
                  onPressed: () => _shareCard(context, ref, w),
                ),
                if (w.track.length >= 2) ...[
                  const SectionTitle('เส้นทาง (เห็นเฉพาะคุณ)'),
                  RouteMap(
                    track: w.track,
                    height: 300,
                    onExpand: () => RouteMapScreen.open(
                      context,
                      title: w.displayTitle,
                      subtitle: '${w.sport.label} · ${((w.distanceM ?? 0) / 1000).toStringAsFixed(2)} กม.',
                      track: w.track,
                    ),
                  ),
                  if ((w.distanceM ?? 0) >= 200 && w.track.length >= 10) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                      onPressed: () => saveWorkoutAsRoute(context, ref, w),
                      icon: const Icon(Icons.add_road_rounded),
                      label: const Text('บันทึกเป็นเส้นทาง · แข่งกับเงา'),
                    ),
                  ],
                ],
                if (w.hrSeries.length >= 3) ...[
                  const SectionTitle('อัตราการเต้นหัวใจ'),
                  GlassCard(
                    child: SizedBox(height: 170, child: _HrChart(w: w)),
                  ),
                ],
                if (w.notes.isNotEmpty || w.rpe != null) ...[
                  const SectionTitle('บันทึก'),
                  GlassCard(
                    child: Text(
                      [if (w.rpe != null) 'ความเหนื่อย ${w.rpe}/10', if (w.notes.isNotEmpty) w.notes].join('\n'),
                      style: context.text.bodyMedium,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Text(
                  'สถานะ: บันทึกส่วนตัว (ยังไม่ตรวจสอบ) · ปรับปรุงครั้งที่ ${w.revision}',
                  style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                ),
              ],
            ),
    );
  }
}

class _HrChart extends StatelessWidget {
  const _HrChart({required this.w});
  final Workout w;

  @override
  Widget build(BuildContext context) {
    final zones = w.hrMax == null ? null : HrZones(w.hrMax!);
    final spots = [for (final (t, v) in w.hrSeries) FlSpot(t / 60, v.toDouble())];
    final minY = (spots.map((s) => s.y).reduce(math.min) - 10).clamp(30, 250).toDouble();
    final maxY = (spots.map((s) => s.y).reduce(math.max) + 10).clamp(60, 250).toDouble();
    return LineChart(
      LineChartData(
        minY: minY,
        maxY: maxY,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: 20,
              getTitlesWidget: (v, _) => Text('${v.round()}', style: numberStyle(10, color: context.hh.muted)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 20,
              interval: math.max(1, (spots.last.x / 5).roundToDouble()),
              getTitlesWidget: (v, _) => Text('${v.round()}′', style: numberStyle(10, color: context.hh.muted)),
            ),
          ),
        ),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            if (zones != null)
              for (var z = 1; z <= 5; z++)
                if (zones.range(z).$1 > minY && zones.range(z).$1 < maxY)
                  HorizontalLine(
                    y: zones.range(z).$1.toDouble(),
                    color: HrZones.colors[z - 1].withValues(alpha: 0.5),
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
          ],
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            dotData: const FlDotData(show: false),
            color: const Color(0xFFFF4D6D),
            barWidth: 2,
            belowBarData: BarAreaData(show: true, color: const Color(0x22FF4D6D)),
          ),
        ],
      ),
    );
  }
}

// ================================================================== DEV-09 manual log

Future<void> showManualLog(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: context.hh.card,
  builder: (_) => const _ManualLogSheet(),
);

class _ManualLogSheet extends ConsumerStatefulWidget {
  const _ManualLogSheet();

  @override
  ConsumerState<_ManualLogSheet> createState() => _ManualLogSheetState();
}

class _ManualLogSheetState extends ConsumerState<_ManualLogSheet> {
  SportType _sport = SportType.walk;
  int _minutes = 30;
  final _km = TextEditingController();
  DateTime _start = DateTime.now().subtract(const Duration(minutes: 30));
  int? _rpe;

  @override
  void dispose() {
    _km.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime.now().subtract(const Duration(days: 60)),
      lastDate: DateTime.now(),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_start));
    if (t == null) return;
    setState(() => _start = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _save() async {
    final km = double.tryParse(_km.text.replaceAll(',', '.'));
    final start = _start.toUtc();
    final secs = _minutes * 60;
    final profile = ref.read(profileProvider);
    final w = Workout(
      id: 'manual-${start.millisecondsSinceEpoch}',
      sport: _sport,
      startedAt: start,
      endedAt: start.add(Duration(seconds: secs)),
      timezone: 'Asia/Bangkok',
      elapsedS: secs,
      movingS: secs,
      sources: const [DataSource.manual],
      distanceM: km != null && km > 0 ? km * 1000 : null,
      kcalEstimate: kcalEstimate(_sport, profile.weightKg.toDouble(), secs),
      rpe: _rpe,
    );
    final store = await ref.read(workoutStoreProvider.future);
    await store.save(w);
    ref.invalidate(workoutsProvider);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('บันทึกกิจกรรมเอง', style: context.text.titleMedium),
        Text(
          'สำหรับกิจกรรมที่ไม่ได้บันทึกสด — เป็นบันทึกส่วนตัว ไม่ใช้แข่งขัน',
          style: context.text.labelSmall?.copyWith(color: context.hh.muted),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in SportType.values)
              ChoiceChip(
                avatar: Icon(sportIcon(s), size: 16),
                label: Text(s.label),
                selected: _sport == s,
                onSelected: (_) => setState(() => _sport = s),
              ),
          ],
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule_rounded),
          title: Text('เริ่ม ${_when(_start.toUtc())}'),
          trailing: const Icon(Icons.edit_calendar_rounded, size: 20),
          onTap: _pickTime,
        ),
        Row(
          children: [
            Text('ระยะเวลา $_minutes นาที', style: context.text.bodyMedium),
            Expanded(
              child: Slider(
                value: _minutes.toDouble(),
                min: 5,
                max: 240,
                divisions: 47,
                onChanged: (v) => setState(() => _minutes = v.round()),
              ),
            ),
          ],
        ),
        if (_sport.usesGps)
          TextField(
            controller: _km,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'ระยะทาง (กม.) — ไม่ใส่ก็ได้'),
          ),
        const SizedBox(height: 8),
        Text('เหนื่อยแค่ไหน (0–10)', style: context.text.bodySmall?.copyWith(color: context.hh.soft)),
        Wrap(
          spacing: 4,
          children: [
            for (var i = 0; i <= 10; i++)
              ChoiceChip(label: Text('$i'), selected: _rpe == i, onSelected: (_) => setState(() => _rpe = i)),
          ],
        ),
        const SizedBox(height: 12),
        GameButton(label: 'บันทึก', leading: const Icon(Icons.check_rounded), onPressed: _save),
      ],
    ),
  );
}
