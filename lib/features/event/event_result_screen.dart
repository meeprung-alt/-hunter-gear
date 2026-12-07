import 'dart:math' as math;

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/event/event_logic.dart';
import '../../data/event/event_models.dart';

import '../record/record_controller.dart';
import '../record/workout_history_screen.dart';
import '../route/share_card.dart';
import 'event_controller.dart';
import 'events_screen.dart';

/// ผลงานหลังเข้าเส้นชัย: เวลา, PB, ป้ายตรวจผล, อันดับ (จำลอง), คะแนน, เวลารายกิโล, แชร์
class EventResultScreen extends ConsumerWidget {
  const EventResultScreen({super.key, required this.r});
  final EventResult r;

  static Future<void> open(BuildContext context, EventResult r, {bool replace = false}) {
    final route = MaterialPageRoute<void>(
      builder: (_) => Scaffold(body: GradientBackground(child: EventResultScreen(r: r))),
    );
    return replace ? Navigator.of(context).pushReplacement(route) : Navigator.of(context).push(route);
  }

  /// จำนวนคนในแต่ละระดับ (จำลอง)
  static const fields = [('โลก', 52180), ('ไทย', 4310), ('จังหวัด', 620)];

  Future<void> _share(BuildContext context, WidgetRef ref, RunEvent e) async {
    final store = await ref.read(workoutStoreProvider.future);
    final w = await store.get(r.workoutId);
    if (w == null || !context.mounted) return;
    final base = ShareCardData.fromWorkout(w);
    await showShareCard(
      context,
      ShareCardData(
        title: e.title,
        subtitle: '${kmLabel(r.distanceM)} กม. · ${r.division.label}',
        distanceKm: (r.distanceM / 1000).toStringAsFixed(2),
        stats: [
          ('เวลา', fmtClockS(r.timeS)),
          ('เพซ /กม.', fmtPaceS(r.paceSPerKm)),
          if (r.avgHr != null) ('หัวใจเฉลี่ย', '${r.avgHr}'),
        ],
        points: base.points,
        trimmed: base.trimmed,
        badge: r.pb ? 'FINISHER · PB' : 'FINISHER',
        caption:
            'เข้าเส้นชัย ${e.title} ${kmLabel(r.distanceM)} กม. ใน ${fmtClockS(r.timeS)} 🏅 #GOHUNTER #HunterHealth',
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = eventById(ref.watch(eventsProvider), r.eventId);
    if (base == null) return const SizedBox.shrink();
    final e = base.withDistance(r.distanceM);
    final p = EventPoints.of(r);
    final place = e.kind == EventKind.city || e.kind == EventKind.race;
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 40),
            children: [
              ScreenHeader(
                title: 'ผลงาน',
                subtitle: e.title,
                leading: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.chevron_left_rounded, size: 28),
                ),
                below: [_Hero(r: r, e: e)],
              ),
              const EventDemoBanner(text: 'อันดับเป็นข้อมูลจำลอง (คำนวณจากเพซ) · รอเปิดระบบงานวิ่งจริง'),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final (i, (label, n)) in fields.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: GlassCard(
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                        child: Column(
                          children: [
                            Text('อันดับ$label', style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
                            FittedBox(
                              child: Text(
                                '#${formatInt(demoRank(r.paceSPerKm, n))}',
                                style: numberStyle(22, color: context.hh.green, weight: FontWeight.w800),
                              ),
                            ),
                            Text('จาก ${formatInt(n)}', style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              GlassCard(
                child: Column(
                  children: [
                    _PointRow(
                      icon: Icons.emoji_events_rounded,
                      color: context.hh.gold,
                      text: 'คะแนน Championship',
                      value: '+${p.championship}',
                    ),
                    if (r.quizTotal > 0)
                      _PointRow(
                        icon: Icons.quiz_rounded,
                        color: context.hh.cyan,
                        text: 'ทายถูก ${r.quizCorrect}/${r.quizTotal} · Hunt',
                        value: '+${p.hunt}',
                      ),
                    if (place)
                      _PointRow(
                        icon: Icons.approval_rounded,
                        color: RouteMapColors.red,
                        text: 'ตราประทับ Passport${e.province != null ? ' ${e.province}' : ''}',
                        value: '+1',
                      ),
                    _PointRow(icon: Icons.bolt_rounded, color: context.hh.green, text: 'XP โบนัสงานวิ่ง', value: '+${p.xp}'),
                    const SizedBox(height: 4),
                    Text(
                      'คะแนนเป็นค่าตัวอย่าง รอเจ้าของเคาะสูตรจริง',
                      style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                    ),
                  ],
                ),
              ),
              if (r.splits.isNotEmpty) ...[
                const SectionTitle('เวลารายกิโล'),
                _Splits(r: r, e: e),
              ],
              SectionTitle(
                'ตรวจผล',
                trailing: Text('ตรวจเบื้องต้นในเครื่อง', style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
              ),
              GlassCard(
                child: Column(
                  children: [
                    for (final c in r.checks)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Icon(
                              c.ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                              color: c.ok ? context.hh.green : context.hh.amber,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(c.label, style: context.text.bodySmall?.copyWith(fontWeight: FontWeight.w700))),
                            Flexible(
                              child: Text(
                                c.detail,
                                textAlign: TextAlign.right,
                                style: context.text.labelSmall?.copyWith(color: context.hh.soft),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1877F2),
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () => _share(context, ref, e),
                icon: const Icon(Icons.facebook_rounded),
                label: const Text('แชร์ลง Facebook'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(body: GradientBackground(child: WorkoutDetailScreen(id: r.workoutId))),
                  ),
                ),
                icon: const Icon(Icons.map_outlined),
                label: const Text('ดูกิจกรรมและแผนที่'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// สีแดงเส้นทาง (ใช้ซ้ำโดยไม่ต้อง import แผนที่)
class RouteMapColors {
  static const red = Color(0xFFFF3B3B);
}

class _Hero extends StatelessWidget {
  const _Hero({required this.r, required this.e});
  final EventResult r;
  final RunEvent e;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        eventMedal(e, size: 96)
            .animate()
            .scaleXY(begin: 0.4, end: 1, duration: 500.ms, curve: Curves.easeOutBack)
            .rotate(begin: -0.08, end: 0),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('FINISHER · ${kmLabel(r.distanceM)} KM', style: labelCaps(color: context.hh.gold)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(fmtClockS(r.timeS), style: numberStyle(46, weight: FontWeight.w800)),
              ),
              Text(
                'เพซ ${fmtPaceS(r.paceSPerKm)} /กม. · ${r.division.label}',
                style: context.text.bodySmall?.copyWith(color: context.hh.soft),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (r.pb)
                    _Badge(
                      text: r.prevBestS == null
                          ? 'สถิติแรกของระยะนี้'
                          : 'PB ใหม่ · เร็วขึ้น ${fmtClockS(r.prevBestS! - r.timeS)}',
                      color: context.hh.gold,
                      icon: Icons.bolt_rounded,
                    ),
                  _Badge(
                    text: r.verified ? 'ตรวจผ่าน' : 'รอตรวจ',
                    color: r.verified ? context.hh.green : context.hh.amber,
                    icon: r.verified ? Icons.verified_rounded : Icons.hourglass_top_rounded,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color, required this.icon});
  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(text, style: context.text.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

class _PointRow extends StatelessWidget {
  const _PointRow({required this.icon, required this.color, required this.text, required this.value});
  final IconData icon;
  final Color color;
  final String text, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: context.text.bodyMedium)),
        Text(value, style: numberStyle(18, color: color, weight: FontWeight.w800)),
      ],
    ),
  );
}

class _Splits extends StatelessWidget {
  const _Splits({required this.r, required this.e});
  final EventResult r;
  final RunEvent e;

  @override
  Widget build(BuildContext context) {
    // เทียบเป็นเพซต่อกิโล (กิโลสุดท้ายอาจไม่เต็ม)
    final last = r.distanceM - (r.splits.length - 1) * 1000;
    final paces = [
      for (final (i, s) in r.splits.indexed)
        i == r.splits.length - 1 && last > 0 && last < 1000 ? s / (last / 1000) : s.toDouble(),
    ];
    final fast = paces.reduce(math.min), slow = paces.reduce(math.max);
    return GlassCard(
      child: Column(
        children: [
          for (final (i, s) in r.splits.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(width: 34, child: Text('${i + 1}', style: numberStyle(14, color: context.hh.muted))),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, c) {
                        final f = slow == fast ? 1.0 : 0.45 + 0.55 * (slow - paces[i]) / (slow - fast);
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            width: c.maxWidth * f,
                            height: 16,
                            decoration: BoxDecoration(
                              color: paces[i] == fast ? context.hh.green : context.hh.green.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  for (final cp in e.checkpoints.where((cp) => cp.atM > i * 1000 && cp.atM <= (i + 1) * 1000))
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Text(cp.name, style: numberStyle(11, color: context.hh.gold, weight: FontWeight.w800)),
                    ),
                  SizedBox(
                    width: 52,
                    child: Text(
                      fmtPaceS(paces[i]),
                      textAlign: TextAlign.right,
                      style: numberStyle(14, color: paces[i] == fast ? context.hh.green : null),
                    ),
                  ),
                  SizedBox(
                    width: 56,
                    child: Text(
                      fmtClockS(s),
                      textAlign: TextAlign.right,
                      style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'แถบยาว = เร็ว · เพซ /กม. และเวลาของแต่ละกิโล',
            style: context.text.labelSmall?.copyWith(color: context.hh.muted),
          ),
        ],
      ),
    );
  }
}
