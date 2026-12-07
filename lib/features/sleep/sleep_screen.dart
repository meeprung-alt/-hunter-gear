import 'dart:math';

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/ai_coach_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/health_models.dart';
import '../../data/sleep_analysis.dart';
import '../../providers.dart';
import '../assistant/assistant_screen.dart';
import '../health/health_common.dart';

/// สีของแต่ละช่วงการนอน
extension SleepStageX on SleepStage {
  Color get color => switch (this) {
    SleepStage.deep => const Color(0xFF6C5CFF),
    SleepStage.light => const Color(0xFF8FB8FF),
    SleepStage.rem => const Color(0xFF39D6FF),
    SleepStage.awake => HH.amber,
  };

  String get label => switch (this) {
    SleepStage.deep => 'หลับลึก',
    SleepStage.light => 'หลับตื้น',
    SleepStage.rem => 'REM (ฝัน)',
    SleepStage.awake => 'ตื่น',
  };
}

String _hm(DateTime? t) =>
    t == null ? '--:--' : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
String _dur(int m) => m >= 60 ? '${m ~/ 60} ชม. ${m % 60} น.' : '$m น.';

/// หน้าการนอนแบบเต็ม — เน้นหลับลึกและคุณภาพการนอน
class SleepScreen extends ConsumerStatefulWidget {
  const SleepScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: GradientBackground(child: SleepScreen())),
    ),
  );

  @override
  ConsumerState<SleepScreen> createState() => _SleepScreenState();
}

class _SleepScreenState extends ConsumerState<SleepScreen> {
  /// 0 = คืนล่าสุด
  var _back = 0;

  @override
  Widget build(BuildContext context) {
    final nights = ref.watch(sleepNightsProvider);
    return SafeArea(
      bottom: false,
      child: nights.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('โหลดข้อมูลการนอนไม่สำเร็จ: $e')),
        data: (list) {
          final i = list.length - 1 - _back;
          final a = list.isEmpty || i < 0 ? null : list[i];
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 40),
            children: [
              ScreenHeader(
                title: 'การนอนหลับ',
                subtitle: a == null ? 'ยังไม่มีข้อมูล' : 'คืนก่อน ${thaiShortDate(a.session.date)}',
                leading: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.chevron_left_rounded, size: 28),
                ),
              ),
              const _PreciseSleepBanner(),
              if (a == null)
                const _EmptySleep()
              else ...[
                if (list.length > 1)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: _back < list.length - 1 ? () => setState(() => _back++) : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                        color: context.hh.muted,
                      ),
                      Text(
                        _back == 0 ? 'คืนล่าสุด · ${thaiShortDate(a.session.date)}' : thaiShortDate(a.session.date),
                        style: labelCaps(size: 11, forText: 'ไทย'),
                      ),
                      IconButton(
                        onPressed: _back > 0 ? () => setState(() => _back--) : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                        color: context.hh.muted,
                      ),
                    ],
                  ),
                _RecoveryEnergy(score: a.score),
                const SizedBox(height: 10),
                _ScoreCard(a: a),
                const SizedBox(height: 10),
                _HypnogramCard(a: a),
                const SizedBox(height: 10),
                _StagesCard(a: a),
                const SizedBox(height: 10),
                _DeepFocusCard(a: a),
                if (a.session.scores.isNotEmpty) ...[const SizedBox(height: 10), _BandScoresCard(s: a.session)],
                const SizedBox(height: 10),
                _TrendCard(nights: list),
                const SizedBox(height: 10),
                _ConsistencyCard(nights: list),
                const SizedBox(height: 10),
                const _AssistantEntry(),
                const SectionTitle('เคล็ดลับให้หลับลึกขึ้น'),
                for (final t in a.tips) _TipTile(t),
                const SizedBox(height: 10),
                const _AiSleepCard(),
                const HealthDisclaimer(),
              ],
            ].animate(interval: 40.ms).fadeIn(duration: 350.ms),
          );
        },
      ),
    );
  }
}

/// พลังฟื้นตัวแบบเกม: แถบพลังเติมตามคะแนนการนอน + ดาว 0–3
class _RecoveryEnergy extends StatelessWidget {
  const _RecoveryEnergy({required this.score});
  final int score;

  @override
  Widget build(BuildContext context) {
    final stars = score >= 85 ? 3 : (score >= 70 ? 2 : (score >= 50 ? 1 : 0));
    final color = score >= 70 ? context.hh.green : (score >= 50 ? context.hh.amber : const Color(0xFFFF4D6D));
    final label = switch (stars) {
      3 => 'ชาร์จเต็ม! พร้อมลุยวันนี้',
      2 => 'พลังดี — ออกกำลังได้ตามแผน',
      1 => 'พลังครึ่งถัง — วันนี้เบา ๆ ก่อน',
      _ => 'พลังต่ำ — พักฟื้นและนอนให้เร็วขึ้นคืนนี้',
    };
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.battery_charging_full_rounded, color: color, size: 26),
              const SizedBox(width: 8),
              Expanded(child: Text('พลังฟื้นตัว', style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
              for (var i = 1; i <= 3; i++)
                Icon(Icons.star_rounded, size: 22, color: i <= stars ? context.hh.gold : context.hh.tick)
                    .animate(delay: (300 + i * 180).ms)
                    .scaleXY(begin: 0, end: 1, duration: 400.ms, curve: Curves.elasticOut),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: score / 100),
              duration: const Duration(milliseconds: 1400),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(height: 22, color: context.hh.line),
                  FractionallySizedBox(
                    widthFactor: v.clamp(0, 1),
                    child: Container(
                      height: 22,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [color.withValues(alpha: 0.7), color]),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: Text('${(v * 100).round()}%', style: numberStyle(13, color: v > 0.15 ? HH.bg : context.hh.fg, weight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(label, style: context.text.bodySmall?.copyWith(color: context.hh.soft)),
        ],
      ),
    );
  }
}

/// ขอเปิดการนอนแบบละเอียดในสายรัด (สวิตช์ PPG) ถ้ายังปิดอยู่
class _PreciseSleepBanner extends ConsumerStatefulWidget {
  const _PreciseSleepBanner();

  @override
  ConsumerState<_PreciseSleepBanner> createState() => _PreciseSleepBannerState();
}

class _PreciseSleepBannerState extends ConsumerState<_PreciseSleepBanner> {
  bool _busy = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(preciseSleepOnProvider);
    if (on != false) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0x226C5CFF),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x666C5CFF)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.nights_stay_rounded, color: Color(0xFF9D8FFF)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'เปิดการนอนแบบละเอียดในสายรัด',
                    style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'ตอนนี้สายรัดยังบันทึกการนอนแบบพื้นฐาน เปิดโหมดละเอียดเพื่อแยก หลับลึก / ตื้น / REM / ตื่น ทุกนาที '
              'พร้อมคะแนนการหลับลึก (ใช้แบตสายรัดเพิ่มเล็กน้อย)',
              style: context.text.bodySmall?.copyWith(color: context.hh.soft, height: 1.5),
            ),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(_error!, style: context.text.bodySmall?.copyWith(color: Colors.redAccent)),
            ],
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() {
                        _busy = true;
                        _error = null;
                      });
                      try {
                        await setBandToggle(ref, 'PPG', true);
                      } catch (e) {
                        if (mounted) setState(() => _error = 'เปิดไม่สำเร็จ: $e');
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              child: Text(_busy ? 'กำลังตั้งค่าสายรัด…' : 'เปิดเลย'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptySleep extends StatelessWidget {
  const _EmptySleep();

  @override
  Widget build(BuildContext context) => GlassCard(
    padding: const EdgeInsets.all(20),
    child: Column(
      children: [
        const Icon(Icons.bedtime_rounded, size: 48, color: Color(0xFF9D8FFF)),
        const SizedBox(height: 12),
        Text('ยังไม่มีข้อมูลการนอน', style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Text(
          'ใส่สายรัดนอนคืนนี้ (กระชับพอดี เหนือกระดูกข้อมือ) แล้วเปิดแอปตอนเช้า ข้อมูลการนอนจะซิงก์มาอัตโนมัติ',
          textAlign: TextAlign.center,
          style: context.text.bodySmall?.copyWith(color: context.hh.muted, height: 1.6),
        ),
      ],
    ),
  );
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.a});
  final SleepAnalysis a;

  @override
  Widget build(BuildContext context) {
    final s = a.session;
    final color = a.score >= 70 ? const Color(0xFF9D8FFF) : context.hh.amber;
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          ScoreRing(
            value: a.score / 100,
            colors: [color, color],
            size: 120,
            stroke: 11,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedNumber(value: a.score.toDouble(), style: numberStyle(36)),
                Text('SLEEP SCORE', style: labelCaps(size: 8.5, color: context.hh.muted)),
              ],
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.label, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Text('หลับจริง ${_dur(a.asleepMinutes)}', style: numberStyle(16, weight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  '${_hm(s.start)} → ${_hm(s.end)} · บนเตียง ${_dur(a.timeInBedMinutes)}',
                  style: context.text.bodySmall?.copyWith(color: context.hh.muted),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in a.parts.entries)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: context.hh.card2, borderRadius: BorderRadius.circular(8)),
                        child: Text(
                          '${e.key} ${e.value}',
                          style: context.text.labelSmall?.copyWith(color: e.value >= 70 ? context.hh.soft : context.hh.amber),
                        ),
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
}

/// กราฟช่วงการนอน (hypnogram): แถวบน = ตื่น, ล่างสุด = หลับลึก
class _HypnogramCard extends StatelessWidget {
  const _HypnogramCard({required this.a});
  final SleepAnalysis a;

  @override
  Widget build(BuildContext context) {
    final s = a.session;
    final rows = s.precise
        ? const [SleepStage.awake, SleepStage.rem, SleepStage.light, SleepStage.deep]
        : const [SleepStage.awake, SleepStage.light, SleepStage.deep];
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'ช่วงการนอน'.toUpperCase(),
                style: labelCaps(color: context.hh.muted, forText: 'ไทย'),
              ),
              const Spacer(),
              Text(
                s.precise ? 'ละเอียด · ทุก 1 นาที' : 'พื้นฐาน · ทุก 5 นาที',
                style: context.text.labelSmall?.copyWith(color: context.hh.muted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (a.segments.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'สายรัดไม่ได้ส่งกราฟการนอนสำหรับคืนนี้ — แสดงเฉพาะเวลารวม',
                style: context.text.bodySmall?.copyWith(color: context.hh.muted),
              ),
            )
          else
            SizedBox(
              height: 140,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 62,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final r in rows)
                          Text(r.label, style: context.text.labelSmall?.copyWith(color: r.color, fontSize: 10.5)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, t, __) => CustomPaint(painter: _HypnoPainter(a.segments, rows, t, context.hh.line)),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 62),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _hm(s.start),
                  style: numberStyle(10, color: context.hh.muted, weight: FontWeight.w500),
                ),
                if (s.start != null && s.end != null)
                  Text(
                    _hm(s.start!.add(s.end!.difference(s.start!) ~/ 2)),
                    style: numberStyle(10, color: context.hh.muted, weight: FontWeight.w500),
                  ),
                Text(
                  _hm(s.end),
                  style: numberStyle(10, color: context.hh.muted, weight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HypnoPainter extends CustomPainter {
  _HypnoPainter(this.segments, this.rows, this.progress, this.gridColor);
  final Color gridColor;
  final List<SleepSegment> segments;
  final List<SleepStage> rows;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final total = segments.last.startMinute + segments.last.minutes;
    if (total == 0) return;
    final rowH = size.height / rows.length;
    // เส้นแบ่งแถวจาง ๆ
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var r = 1; r < rows.length; r++) {
      canvas.drawLine(Offset(0, rowH * r), Offset(size.width, rowH * r), grid);
    }
    final visible = total * progress;
    for (final g in segments) {
      if (g.startMinute > visible) break;
      final row = rows.indexOf(g.stage);
      if (row < 0) continue;
      final x0 = g.startMinute / total * size.width;
      final x1 = min(g.startMinute + g.minutes, visible) / total * size.width;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTRB(x0, rowH * row + 3, max(x1, x0 + 1.2), rowH * (row + 1) - 3),
        const Radius.circular(3),
      );
      canvas.drawRRect(rect, Paint()..color = g.stage.color);
    }
  }

  @override
  bool shouldRepaint(covariant _HypnoPainter old) => old.progress != progress || old.segments != segments;
}

class _StagesCard extends StatelessWidget {
  const _StagesCard({required this.a});
  final SleepAnalysis a;

  @override
  Widget build(BuildContext context) {
    final stages = [
      (SleepStage.deep, SleepTargets.deep),
      (SleepStage.light, SleepTargets.light),
      if (a.session.precise) (SleepStage.rem, SleepTargets.rem),
    ];
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'สัดส่วนการนอน'.toUpperCase(),
            style: labelCaps(color: context.hh.muted, forText: 'ไทย'),
          ),
          const SizedBox(height: 12),
          for (final (st, target) in stages) ...[
            _StageRow(
              stage: st,
              minutes: a.minutes(st),
              pct: a.pct(st),
              target: target,
              emphasize: st == SleepStage.deep,
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: context.hh.amber, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                'ตื่นกลางดึก ${a.session.wakeCount} ครั้ง · ${_dur(a.minutes(SleepStage.awake))}',
                style: context.text.bodySmall?.copyWith(color: context.hh.soft),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StageRow extends StatelessWidget {
  const _StageRow({
    required this.stage,
    required this.minutes,
    required this.pct,
    required this.target,
    this.emphasize = false,
  });
  final SleepStage stage;
  final int minutes;
  final double pct;
  final ({double min, double max}) target;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final inRange = pct >= target.min && pct <= target.max;
    final low = pct < target.min;
    final tag = inRange
        ? const StatusTag('อยู่ในช่วงแนะนำ')
        : StatusTag(low ? 'ต่ำกว่าแนะนำ' : 'สูงกว่าแนะนำ', warn: stage == SleepStage.deep ? low : true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: stage.color, borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(width: 8),
            Text(
              stage.label,
              style: (emphasize ? context.text.titleSmall : context.text.bodyMedium)?.copyWith(
                fontWeight: emphasize ? FontWeight.w600 : null,
              ),
            ),
            const Spacer(),
            Text(_dur(minutes), style: numberStyle(emphasize ? 18 : 15)),
            const SizedBox(width: 8),
            SizedBox(
              width: 42,
              child: Text(
                '${(pct * 100).round()}%',
                textAlign: TextAlign.right,
                style: numberStyle(13, color: context.hh.muted, weight: FontWeight.w500),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // แถบ: ช่วงแนะนำเป็นพื้นจาง + ค่าปัจจุบันเป็นจุด
        LayoutBuilder(
          builder: (_, c) {
            const span = 0.7; // สเกลแถบ 0–70%
            final w = c.maxWidth;
            return SizedBox(
              height: 10,
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(color: context.hh.line, borderRadius: BorderRadius.circular(5)),
                  ),
                  Positioned(
                    left: target.min / span * w,
                    width: (target.max - target.min) / span * w,
                    top: 0,
                    bottom: 0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: stage.color.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    width: (pct / span).clamp(0.0, 1.0) * w,
                    top: 3,
                    bottom: 3,
                    child: Container(
                      decoration: BoxDecoration(color: stage.color, borderRadius: BorderRadius.circular(3)),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text(
              'แนะนำ ${(target.min * 100).round()}–${(target.max * 100).round()}%',
              style: context.text.labelSmall?.copyWith(color: context.hh.muted),
            ),
            const Spacer(),
            tag,
          ],
        ),
      ],
    );
  }
}

class _DeepFocusCard extends StatelessWidget {
  const _DeepFocusCard({required this.a});
  final SleepAnalysis a;

  @override
  Widget build(BuildContext context) {
    Widget stat(String label, String value, String note, {bool warn = false}) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: context.hh.card2, borderRadius: BorderRadius.circular(12)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
            const SizedBox(height: 6),
            Text(value, style: numberStyle(20)),
            const SizedBox(height: 4),
            Text(note, style: context.text.labelSmall?.copyWith(color: warn ? context.hh.amber : context.hh.green, fontSize: 10.5)),
          ],
        ),
      ),
    );

    final latency = a.latencyToDeep;
    final firstHalf = a.deepFirstHalfPct;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.waves_rounded, size: 18, color: SleepStage.deep.color),
              const SizedBox(width: 6),
              Text(
                'โฟกัสหลับลึก'.toUpperCase(),
                style: labelCaps(color: context.hh.muted, forText: 'ไทย'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              stat(
                'ถึงหลับลึกครั้งแรก',
                latency == null ? '--' : '$latency น.',
                latency == null
                    ? 'ไม่มีข้อมูล'
                    : latency <= 30
                    ? 'เร็วดี'
                    : 'ช้ากว่าปกติ',
                warn: (latency ?? 0) > 30,
              ),
              const SizedBox(width: 8),
              stat(
                'หลับลึกต่อเนื่องนานสุด',
                '${a.longestDeep} น.',
                a.longestDeep >= 20 ? 'ต่อเนื่องดี' : 'ขาดเป็นช่วง ๆ',
                warn: a.longestDeep < 20,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              stat(
                'หลับลึกช่วงครึ่งแรกของคืน',
                firstHalf == null ? '--' : '${(firstHalf * 100).round()}%',
                firstHalf == null
                    ? 'ไม่มีข้อมูล'
                    : firstHalf >= 0.5
                    ? 'ตามธรรมชาติ'
                    : 'ถูกเลื่อนออกไป',
                warn: (firstHalf ?? 1) < 0.5,
              ),
              const SizedBox(width: 8),
              stat('จำนวนช่วงหลับลึก', '${a.deepBlocks}', 'ประมาณจำนวนรอบการนอน'),
            ],
          ),
        ],
      ),
    );
  }
}

class _BandScoresCard extends StatelessWidget {
  const _BandScoresCard({required this.s});
  final SleepSession s;

  static const _names = {
    'deep': 'หลับลึก',
    'fallAsleep': 'การเข้าสู่หลับลึก',
    'efficiency': 'ประสิทธิภาพ',
    'getUp': 'การตื่นกลางดึก',
    'duration': 'ระยะเวลา',
    'insomnia': 'การนอนไม่หลับ',
  };

  @override
  Widget build(BuildContext context) => GlassCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'คะแนนจากสายรัด'.toUpperCase(),
          style: labelCaps(color: context.hh.muted, forText: 'ไทย'),
        ),
        const SizedBox(height: 10),
        for (final e in s.scores.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                SizedBox(width: 130, child: Text(_names[e.key] ?? e.key, style: context.text.bodySmall)),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: (e.value / 100).clamp(0.0, 1.0),
                      minHeight: 6,
                      color: SleepStage.deep.color,
                      backgroundColor: context.hh.line,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 28,
                  child: Text('${e.value}', textAlign: TextAlign.right, style: numberStyle(13)),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// แนวโน้ม 7 คืน: แท่งซ้อน หลับลึก/ตื้น/REM
class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.nights});
  final List<SleepAnalysis> nights;

  @override
  Widget build(BuildContext context) {
    final last = nights.length > 7 ? nights.sublist(nights.length - 7) : nights;
    final maxMin = last.map((a) => a.asleepMinutes).fold(8 * 60, max).toDouble();
    final avgDeep = last.isEmpty
        ? 0
        : last.map((a) => a.minutes(SleepStage.deep)).reduce((x, y) => x + y) ~/ last.length;
    const weekday = ['จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส', 'อา'];
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '7 คืนล่าสุด'.toUpperCase(),
                style: labelCaps(color: context.hh.muted, forText: 'ไทย'),
              ),
              const Spacer(),
              Text('หลับลึกเฉลี่ย ${_dur(avgDeep)}', style: context.text.labelSmall?.copyWith(color: context.hh.soft)),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 130,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final a in last)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          (a.asleepMinutes / 60).toStringAsFixed(1),
                          style: numberStyle(10, color: context.hh.muted, weight: FontWeight.w500),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          width: 18,
                          height: 96 * a.asleepMinutes / maxMin,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(5)),
                          child: Column(
                            children: [
                              for (final st in const [SleepStage.rem, SleepStage.light, SleepStage.deep])
                                if (a.minutes(st) > 0)
                                  Expanded(
                                    flex: a.minutes(st),
                                    child: Container(color: st.color),
                                  ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          weekday[a.session.date.weekday - 1],
                          style: context.text.labelSmall?.copyWith(color: context.hh.muted, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            children: [
              for (final st in const [SleepStage.deep, SleepStage.light, SleepStage.rem])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 8, height: 8, color: st.color),
                    const SizedBox(width: 4),
                    Text(st.label, style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConsistencyCard extends ConsumerWidget {
  const _ConsistencyCard({required this.nights});
  final List<SleepAnalysis> nights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = [for (final a in nights) a.session];
    final last7 = sessions.length > 7 ? sessions.sublist(sessions.length - 7) : sessions;
    final spread = SleepAnalyzer.bedtimeSpread(last7);
    final avg = SleepAnalyzer.averageBedtime(last7);
    final goal = ref.watch(profileProvider).sleepGoalHours;
    final suggested = SleepAnalyzer.suggestedBedtime(last7, goal);
    String clock(double m) {
      var v = m.round();
      if (v < 0) v += 24 * 60;
      return '${(v ~/ 60).toString().padLeft(2, '0')}:${(v % 60).toString().padLeft(2, '0')}';
    }

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ความสม่ำเสมอ'.toUpperCase(),
            style: labelCaps(color: context.hh.muted, forText: 'ไทย'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('เข้านอนเฉลี่ย', style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
                    const SizedBox(height: 4),
                    Text(avg == null ? '--' : clock(avg), style: numberStyle(20)),
                    if (spread != null)
                      Text(
                        'คลาด ±${spread.round()} นาที',
                        style: context.text.labelSmall?.copyWith(color: spread <= 30 ? context.hh.green : context.hh.amber),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('แนะนำเข้านอน', style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
                    const SizedBox(height: 4),
                    Text(_hm(suggested), style: numberStyle(20, color: const Color(0xFF9D8FFF))),
                    Text(
                      'เพื่อนอนครบ ${goal.toStringAsFixed(0)} ชม.',
                      style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TipTile extends StatelessWidget {
  const _TipTile(this.tip);
  final SleepTip tip;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: GlassCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            tip.good ? Icons.check_circle_rounded : Icons.tips_and_updates_rounded,
            size: 20,
            color: tip.good ? context.hh.green : const Color(0xFF9D8FFF),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tip.title, style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(tip.detail, style: context.text.bodySmall?.copyWith(color: context.hh.soft, height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _AiSleepCard extends ConsumerWidget {
  const _AiSleepCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sleepReportProvider);
    final hasKey = ref.watch(settingsProvider).value?.hasApiKey ?? false;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(colors: [Color(0x336C5CFF), Color(0x2239D6FF)]),
        border: Border.all(color: const Color(0x556C5CFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome, color: context.hh.cyan, size: 20),
              const SizedBox(width: 8),
              Text(
                'AI โค้ชการนอน'.toUpperCase(),
                style: labelCaps(color: context.hh.cyan, forText: 'ไทย'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          state.when(
            loading: () => Text(
              'Claude กำลังวิเคราะห์การนอน 7 คืนล่าสุด…',
              style: context.text.bodySmall?.copyWith(color: context.hh.soft),
            ),
            error: (e, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$e', style: context.text.bodySmall?.copyWith(color: Colors.redAccent)),
                TextButton(
                  onPressed: () => ref.read(sleepReportProvider.notifier).generate(),
                  child: const Text('ลองใหม่'),
                ),
              ],
            ),
            data: (r) => r == null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        hasKey
                            ? 'ให้ AI วิเคราะห์การหลับลึกของคุณ เทียบกับกิจกรรมและความเครียดในแต่ละวัน แล้ววางแผนคืนนี้ให้หลับลึกขึ้น'
                            : 'ใส่ Claude API key ในหน้าตั้งค่าเพื่อใช้ AI โค้ชการนอน',
                        style: context.text.bodySmall?.copyWith(color: context.hh.soft, height: 1.5),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: hasKey ? () => ref.read(sleepReportProvider.notifier).generate() : null,
                        icon: const Icon(Icons.auto_awesome, size: 18),
                        label: const Text('วิเคราะห์การนอนของฉัน'),
                      ),
                    ],
                  )
                : _ReportBody(r: r),
          ),
        ],
      ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  const _ReportBody({required this.r});
  final SleepReport r;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(r.headline, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      Text(r.summary, style: context.text.bodySmall?.copyWith(color: context.hh.soft, height: 1.55)),
      const SizedBox(height: 12),
      Text('การหลับลึก', style: context.text.labelLarge?.copyWith(color: const Color(0xFF9D8FFF))),
      const SizedBox(height: 4),
      Text(r.deepSleep, style: context.text.bodySmall?.copyWith(height: 1.55)),
      const SizedBox(height: 12),
      Text('แผนคืนนี้', style: context.text.labelLarge?.copyWith(color: context.hh.cyan)),
      const SizedBox(height: 6),
      for (final (time, action) in r.tonightPlan)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 92,
                child: Text(time, style: numberStyle(12, color: context.hh.cyan)),
              ),
              Expanded(child: Text(action, style: context.text.bodySmall?.copyWith(height: 1.45))),
            ],
          ),
        ),
      if (r.habits.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('นิสัยระยะยาว', style: context.text.labelLarge?.copyWith(color: context.hh.green)),
        const SizedBox(height: 4),
        for (final h in r.habits) Text('• $h', style: context.text.bodySmall?.copyWith(color: context.hh.soft, height: 1.55)),
      ],
      if (r.warnings.isNotEmpty) ...[
        const SizedBox(height: 10),
        for (final w in r.warnings) Text('⚠ $w', style: context.text.bodySmall?.copyWith(color: context.hh.amber, height: 1.5)),
      ],
    ],
  );
}

/// ทางเข้าผู้ช่วยนอน-ตื่น (เสียงเตือนเข้านอน/ปลุก)
class _AssistantEntry extends ConsumerWidget {
  const _AssistantEntry();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(assistantProvider).value;
    String hm(int h, int m) => '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    return GlassCard(
      onTap: () => AssistantScreen.open(context),
      child: Row(
        children: [
          const Icon(Icons.record_voice_over_rounded, color: Color(0xFF9D8FFF)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ผู้ช่วยนอน-ตื่น', style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  c != null && c.enabled
                      ? 'เปิดอยู่ · นอน ${hm(c.bedHour, c.bedMinute)} · ตื่น ${hm(c.wakeHour, c.wakeMinute)}'
                      : 'ให้เสียงผู้หญิงไทยเตือนเข้านอนและปลุกตอนเช้า',
                  style: context.text.bodySmall?.copyWith(color: c != null && c.enabled ? context.hh.green : context.hh.soft),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: context.hh.muted),
        ],
      ),
    );
  }
}
