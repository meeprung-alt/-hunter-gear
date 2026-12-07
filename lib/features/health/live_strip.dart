import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'health_monitor_screen.dart';
import '../../core/theme/app_theme.dart';
import '../../data/metric_status.dart';
import '../../data/models/health_models.dart';
import '../../providers.dart';

/// แถบค่าสดใต้ลูกแก้ว: หัวใจ LIVE + ความดัน / SpO₂ / น้ำตาล ล่าสุดพร้อมเวลา — แตะเพื่อไปหน้ารวม
class LiveStrip extends ConsumerWidget {
  const LiveStrip({super.key});

  static String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(liveVitalsProvider);
    final latest = ref.watch(dashboardProvider).value?.latest ?? const <MetricType, HealthSample>{};

    final hrSample = latest[MetricType.heartRate];
    final liveHr = live.fresh ? live.hr : null;
    final hr = liveHr ?? hrSample?.value;

    Widget item({
      required MetricType type,
      required String value,
      required String caption,
      bool warn = false,
      Widget? badge,
    }) => Expanded(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(type.icon, size: 14, color: type.color),
              const SizedBox(width: 4),
              ?badge,
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(child: Text(value, style: numberStyle(22))),
          const SizedBox(height: 4),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelSmall?.copyWith(color: warn ? context.hh.amber : context.hh.muted, fontSize: 10.5),
          ),
        ],
      ),
    );

    String captionOf(MetricType t) {
      final s = latest[t];
      if (s == null) return 'ยังไม่มีข้อมูล';
      final st = statusOf(t, s.value, value2: s.value2);
      return '${_hm(s.time)}${st == null ? '' : ' ${st.label}'}';
    }

    bool warnOf(MetricType t) {
      final s = latest[t];
      return s != null && (statusOf(t, s.value, value2: s.value2)?.warn ?? false);
    }

    final bp = latest[MetricType.bloodPressure];
    final spo2 = latest[MetricType.spo2];
    final glucose = latest[MetricType.glucose];

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: context.hh.card,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => HealthMonitorScreen.open(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: Row(
              children: [
                item(
                  type: MetricType.heartRate,
                  value: hr == null ? '--' : hr.toStringAsFixed(0),
                  caption: liveHr != null ? 'ครั้ง/นาที · สด' : captionOf(MetricType.heartRate),
                  warn: liveHr == null && warnOf(MetricType.heartRate),
                  badge: liveHr != null
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0x33FF3B5C),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(color: Color(0xFFFF3B5C), shape: BoxShape.circle),
                                  )
                                  .animate(onPlay: (c) => c.repeat(reverse: true))
                                  .fade(begin: 1, end: 0.2, duration: 600.ms),
                              const SizedBox(width: 4),
                              Text('LIVE', style: labelCaps(size: 8.5, color: const Color(0xFFFF6B81))),
                            ],
                          ),
                        )
                      : live.active
                      ? Text('กำลังวัด…', style: context.text.labelSmall?.copyWith(color: context.hh.muted, fontSize: 9.5))
                      : null,
                ),
                item(
                  type: MetricType.bloodPressure,
                  value: bp == null ? '--' : '${bp.value.toStringAsFixed(0)}/${bp.value2?.toStringAsFixed(0) ?? '-'}',
                  caption: captionOf(MetricType.bloodPressure),
                  warn: warnOf(MetricType.bloodPressure),
                ),
                item(
                  type: MetricType.spo2,
                  value: spo2 == null ? '--' : '${spo2.value.toStringAsFixed(0)}%',
                  caption: captionOf(MetricType.spo2),
                  warn: warnOf(MetricType.spo2),
                ),
                item(
                  type: MetricType.glucose,
                  value: glucose == null ? '--' : glucose.value.toStringAsFixed(2),
                  caption: captionOf(MetricType.glucose),
                  warn: warnOf(MetricType.glucose),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
