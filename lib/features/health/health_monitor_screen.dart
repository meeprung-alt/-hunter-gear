import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/device/device_service.dart';
import '../../data/health_summary.dart';
import '../../data/metric_status.dart';
import '../../data/models/health_models.dart';
import '../../providers.dart';
import '../device/device_screen.dart';
import '../measure/measure_screen.dart';
import '../metric_detail/metric_detail_screen.dart';
import '../sleep/sleep_screen.dart';
import 'health_common.dart';

/// จอที่ 2: Health Monitor — ค่าจากสายรัดแต่ละตัว
/// SpO₂ / Stress (และค่าเสริมอื่น) แสดงเฉพาะเมื่อสายรัดส่งค่ามาจริง
class HealthMonitorScreen extends ConsumerWidget {
  const HealthMonitorScreen({super.key, this.pushed = false});

  /// เปิดซ้อนเป็นหน้า (มีปุ่มย้อนกลับ) — แท็บล่างช่องนี้เป็น "งานวิ่ง" แล้ว
  final bool pushed;

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: GradientBackground(child: HealthMonitorScreen(pushed: true))),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dash = ref.watch(dashboardProvider);
    final conn = ref.watch(connectionProvider).value ?? const DeviceConnection();
    final battery = ref.watch(batteryProvider).value;
    final useMock = ref.watch(useMockProvider);
    final profile = ref.watch(profileProvider);

    final subtitle = conn.isConnected
        ? '${conn.name ?? 'สายรัด'}${battery == null ? '' : ' · $battery%'}'
        : useMock
        ? 'โหมดเดโม · ข้อมูลจำลอง'
        : 'ยังไม่ได้เชื่อมสายรัด · แตะเพื่อเชื่อม';

    void open(MetricType t) => t == MetricType.sleep
        ? SleepScreen.open(context)
        : Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MetricDetailScreen(type: t)));

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 110),
        children: [
          ScreenHeader(
            title: 'Health Monitor',
            subtitle: subtitle,
            leading: pushed
                ? IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.chevron_left_rounded, size: 28),
                  )
                : null,
            onSubtitleTap: conn.isConnected ? null : () => DeviceScreen.open(context),
          ),
          const SizedBox(height: 4),
          ...dash.when(
            loading: () => [const SizedBox(height: 300, child: Center(child: CircularProgressIndicator()))],
            error: (e, _) => [Text('โหลดข้อมูลไม่สำเร็จ: $e')],
            data: (d) => [_Tiles(day: d.today, prev: d.days, goal: profile.stepGoal, open: open, latest: d.latest)],
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MeasureScreen())),
            icon: const Icon(Icons.sensors_rounded, size: 20),
            label: const Text('วัดค่าตอนนี้'),
          ),
          const HealthDisclaimer(),
        ],
      ),
    );
  }
}

class _Tiles extends ConsumerWidget {
  const _Tiles({required this.day, required this.prev, required this.goal, required this.open, this.latest = const {}});
  final DaySummary day;
  final Map<MetricType, HealthSample> latest;
  final List<DaySummary> prev;
  final int goal;
  final void Function(MetricType) open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hr = ref.watch(todayHrProvider).value ?? const <HealthSample>[];
    final live = ref.watch(liveVitalsProvider);
    final liveHr = live.fresh ? live.hr : null;
    final latestHr = liveHr ?? (hr.isEmpty ? null : hr.last.value);
    final sleep = day.sleep;

    String hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    /// การ์ดค่าล่าสุด — "122/87 mmHg · 22:50 สูง" แบบเดียวกับแอปของสายรัด
    Widget? latestTile(MetricType t, String label, {int digits = 0, String? unit}) {
      final s = latest[t];
      if (s == null) return null;
      final st = statusOf(t, s.value, value2: s.value2);
      final value = t == MetricType.bloodPressure
          ? '${s.value.toStringAsFixed(0)}/${s.value2?.toStringAsFixed(0) ?? '-'}'
          : s.value.toStringAsFixed(digits);
      final isToday = dayKey(s.time) == dayKey(DateTime.now());
      return _Tile(
        label: label,
        dot: t.color,
        value: value,
        unit: unit ?? t.unit,
        tag: StatusTag(
          '${isToday ? '' : 'เมื่อวาน '}${hm(s.time)}${st == null ? '' : ' ${st.label}'}',
          warn: st?.warn ?? false,
        ),
        onTap: () => open(t),
      );
    }

    final tiles = <Widget>[
      if (sleep != null)
        _Tile(
          label: 'Sleep',
          value: hoursColon(sleep.totalMinutes),
          unit: 'ชม.',
          tag: sleep.hours < 7
              ? const StatusTag('ต่ำกว่าปกติ', warn: true)
              : sleep.hours > 9
              ? const StatusTag('มากกว่าปกติ', warn: true)
              : const StatusTag('อยู่ในช่วงปกติ'),
          onTap: () => open(MetricType.sleep),
        ),
      ?latestTile(MetricType.bloodPressure, 'Blood Pressure'),
      ?latestTile(MetricType.spo2, 'Blood Oxygen'),
      ?latestTile(MetricType.temperature, 'Temperature', digits: 1),
      ?latestTile(MetricType.glucose, 'Blood Glucose', digits: 2),
      ?latestTile(MetricType.hrv, 'HRV'),
      ?latestTile(MetricType.stress, 'Stress'),
      ?latestTile(MetricType.met, 'MET', digits: 1),
      ?latestTile(MetricType.respiration, 'Respiration'),
      if (day.kcal != null || day.steps != null)
        _Tile(
          label: 'Calories',
          value: (day.kcal ?? 0).toStringAsFixed(0),
          unit: 'kcal',
          tag: (day.steps ?? 0) >= goal ? const StatusTag('ตามเป้า') : const StatusTag('ยังไม่ถึงเป้า', warn: true),
          onTap: () => open(MetricType.steps),
        ),
    ];

    return Column(
      children: [
        GlassCard(
          onTap: () => open(MetricType.heartRate),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DotLabel('Heart Rate', color: context.hh.cyan),
              const SizedBox(height: 8),
              _Value(value: (latestHr ?? day.restingHr)?.toStringAsFixed(0) ?? '--', unit: 'ครั้ง/นาที'),
              if (liveHr != null) ...[
                const SizedBox(height: 6),
                const StatusTag('LIVE · วัดสดจากสายรัด'),
              ] else if (hr.isNotEmpty) ...[
                const SizedBox(height: 6),
                Builder(
                  builder: (_) {
                    final st = statusOf(MetricType.heartRate, hr.last.value);
                    return StatusTag('${hm(hr.last.time)} ${st?.label ?? ''}', warn: st?.warn ?? false);
                  },
                ),
              ],
              const SizedBox(height: 8),
              if (hr.length >= 2)
                Sparkline(values: [for (final s in hr) s.value], colors: [context.hh.cyan], height: 54, fill: false)
              else
                Text('ยังไม่มีข้อมูลหัวใจวันนี้', style: context.text.bodySmall?.copyWith(color: context.hh.muted)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < tiles.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: tiles[i]),
                  const SizedBox(width: 10),
                  Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox()),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Value extends StatelessWidget {
  const _Value({required this.value, required this.unit});
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: numberStyle(30)),
        ),
      ),
      const SizedBox(width: 4),
      Text(
        unit,
        style: context.text.labelMedium?.copyWith(color: context.hh.muted, fontWeight: FontWeight.w400),
      ),
    ],
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.value,
    required this.unit,
    this.tag,
    this.dot = HH.green,
    this.onTap,
  });

  final String label;
  final String value;
  final String unit;
  final Widget? tag;
  final Color dot;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GlassCard(
    onTap: onTap,
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DotLabel(label, color: dot),
        const SizedBox(height: 8),
        _Value(value: value, unit: unit),
        if (tag != null) ...[const SizedBox(height: 8), tag!],
      ],
    ),
  );
}
