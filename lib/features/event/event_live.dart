import 'dart:async';

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/game/game_fx.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/event/event_logic.dart';
import '../../data/event/event_models.dart';
import '../../data/workout/workout_models.dart';
import '../../providers.dart';
import '../record/record_controller.dart';
import 'event_controller.dart';
import 'events_screen.dart';

/// ป้ายบนหน้าเตรียมตัว: กำลังจะวิ่งงานไหน
class EventSetupBanner extends ConsumerWidget {
  const EventSetupBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = ref.watch(eventRunProvider);
    if (run == null) return const SizedBox.shrink();
    final e = run.event;
    final c = eventColor(context, e.kind);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            Icon(eventIcon(e.kind), color: c),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('งานวิ่ง · ${e.kind.label}', style: labelCaps(color: c)),
                  Text(e.title, style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                  Text(
                    e.hasRoute
                        ? 'ไปที่จุดเริ่มของเส้นทาง แล้วกด GO · ${e.checkpoints.length} จุดเช็คอิน'
                        : 'วิ่งให้ครบ ${e.km} กม. แล้วกดจบกิจกรรมเพื่อส่งผล · ${run.division.label}',
                    style: context.text.labelSmall?.copyWith(color: context.hh.soft),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'ไม่วิ่งงานนี้',
              onPressed: () => ref.read(eventRunProvider.notifier).clear(),
              icon: Icon(Icons.close_rounded, color: context.hh.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// การ์ดระหว่างวิ่งในงาน: ความคืบหน้า, จุดเช็คอินถัดไป, อันดับสด (จำลอง)
/// และคอยถามคำถามเมื่อถึงจุดเช็คอิน (หยุดเวลาวิ่งระหว่างตอบ)
class EventLiveCard extends ConsumerStatefulWidget {
  const EventLiveCard({super.key});

  @override
  ConsumerState<EventLiveCard> createState() => _EventLiveCardState();
}

class _EventLiveCardState extends ConsumerState<EventLiveCard> {
  bool _asking = false;

  void _onRecord(RecordState s) {
    final run = ref.read(eventRunProvider);
    if (run == null || _asking || s.phase != RecordPhase.recording) return;
    final e = run.event;
    if (e.hasRoute) {
      final i = run.nextCp;
      if (i != null && s.routeStarted && s.routeProgressM >= e.checkpoints[i].atM) unawaited(_ask(i));
    } else if (!run.reachedTarget && s.distanceM >= e.distanceM) {
      ref.read(eventRunProvider.notifier).markReached();
      _buzz();
      GameFx.hit(HH.gold);
      GameFx.toast(
        'ครบ ${e.km} กม.!',
        subtitle: 'กดพัก → จบกิจกรรม เพื่อส่งผลงาน',
        color: HH.gold,
        icon: Icons.sports_score_rounded,
      );
    }
  }

  void _buzz() {
    if (ref.read(recordProvider).vibrateOnZone) {
      ref.read(deviceServiceProvider).vibrate(seconds: 1).catchError((_) => false);
    }
  }

  Future<void> _ask(int i) async {
    _asking = true;
    final run = ref.read(eventRunProvider)!;
    final cp = run.event.checkpoints[i];
    final rec = ref.read(recordProvider.notifier);
    rec.pause();
    _buzz();
    GameFx.hit(HH.gold, strength: 0.6);
    final ok = await showCheckpointQuiz(context, cp, total: run.event.checkpoints.length, index: i);
    ref.read(eventRunProvider.notifier).answer(i, ok);
    GameFx.toast(
      ok ? 'ถูกต้อง! +20 Hunt' : 'ยังไม่ถูก — ไปต่อ!',
      subtitle: '${cp.name} · เวลาวิ่งเดินต่อแล้ว',
      color: ok ? HH.green : HH.amber,
      icon: ok ? Icons.check_circle_rounded : Icons.directions_run_rounded,
    );
    rec.resume();
    _asking = false;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(recordProvider, (_, s) => _onRecord(s));
    final run = ref.watch(eventRunProvider);
    final s = ref.watch(recordProvider);
    if (run == null) return const SizedBox.shrink();
    final e = run.event;
    final c = eventColor(context, e.kind);
    final done = e.hasRoute ? s.routeProgressM : s.distanceM;
    final ratio = (done / e.distanceM).clamp(0.0, 1.0);
    final next = run.nextCp;
    final pace = s.distanceM > 200 ? s.movingS / (s.distanceM / 1000) : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.hh.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: c.withValues(alpha: 0.7), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFFFF3B3B), shape: BoxShape.circle))
                    .animate(onPlay: (a) => a.repeat(reverse: true))
                    .fade(begin: 1, end: 0.2, duration: 700.ms),
                const SizedBox(width: 6),
                Text('LIVE · ${e.kind.label.toUpperCase()}', style: labelCaps(color: c)),
                const Spacer(),
                Text(run.division.label, style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
              ],
            ),
            const SizedBox(height: 2),
            Text(e.title, style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Row(
              children: [
                Text((done / 1000).toStringAsFixed(2), style: numberStyle(26, weight: FontWeight.w800)),
                Text(' / ${(e.distanceM / 1000).toStringAsFixed(1)} กม.', style: context.text.bodySmall?.copyWith(color: context.hh.muted)),
                const Spacer(),
                if (pace != null) ...[
                  Text(fmtPaceS(pace), style: numberStyle(18)),
                  Text(' /กม.', style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
                ],
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: ratio, minHeight: 10, color: c, backgroundColor: context.hh.line),
            ),
            if (e.checkpoints.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final (i, cp) in e.checkpoints.indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    _CpChip(cp: cp, answered: run.answers[i]),
                  ],
                  const Spacer(),
                  Text(
                    next == null
                        ? 'เช็คอินครบแล้ว'
                        : !s.routeStarted
                        ? 'ไปที่จุดเริ่มก่อน'
                        : '${e.checkpoints[next].name} อีก ${(e.checkpoints[next].atM - s.routeProgressM).clamp(0, 99999).round()} ม.',
                    style: context.text.labelSmall?.copyWith(color: context.hh.soft),
                  ),
                ],
              ),
            ],
            if (pace != null) ...[
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'อันดับสด '),
                    TextSpan(
                      text: '#${formatInt(demoRank(pace, e.runners))}',
                      style: numberStyle(14, color: context.hh.green, weight: FontWeight.w800),
                    ),
                    TextSpan(text: ' / ${formatInt(e.runners)} · ข้อมูลจำลองจากเพซ'),
                  ],
                ),
                style: context.text.labelSmall?.copyWith(color: context.hh.muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CpChip extends StatelessWidget {
  const _CpChip({required this.cp, required this.answered});
  final EventCheckpoint cp;
  final bool? answered;

  @override
  Widget build(BuildContext context) {
    final color = answered == null ? context.hh.muted : (answered! ? context.hh.green : context.hh.amber);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: answered == null ? null : color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (answered != null) ...[
            Icon(answered! ? Icons.check_rounded : Icons.close_rounded, size: 13, color: color),
            const SizedBox(width: 2),
          ],
          Text(cp.name, style: numberStyle(11.5, color: color, weight: FontWeight.w800)),
        ],
      ),
    );
  }
}

/// คำถามที่จุดเช็คอิน — 4 ตัวเลือก ตอบภายใน 20 วินาที (หมดเวลา = ไม่ได้คะแนน) คืนค่า true ถ้าตอบถูก
Future<bool> showCheckpointQuiz(BuildContext context, EventCheckpoint cp, {required int index, required int total}) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => DarkZone(child: _Quiz(cp: cp, index: index, total: total)),
  );
  return ok ?? false;
}

class _Quiz extends StatefulWidget {
  const _Quiz({required this.cp, required this.index, required this.total});
  final EventCheckpoint cp;
  final int index, total;

  @override
  State<_Quiz> createState() => _QuizState();
}

class _QuizState extends State<_Quiz> {
  static const limitS = 20;
  int _left = limitS;
  int? _picked;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_picked != null) return;
      setState(() => _left--);
      if (_left <= 0) _pick(-1);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _pick(int i) {
    if (_picked != null) return;
    _t?.cancel();
    setState(() => _picked = i);
    Future<void>.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) Navigator.of(context).pop(i == widget.cp.answer);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cp = widget.cp;
    return Dialog(
      backgroundColor: context.hh.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: context.hh.gold, width: 1.5)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: context.hh.gold, borderRadius: BorderRadius.circular(10)),
                  child: Text(cp.name, style: numberStyle(14, color: const Color(0xFF3A2A00), weight: FontWeight.w800)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'เช็คอิน ${widget.index + 1}/${widget.total} · เวลาวิ่งหยุดอยู่',
                    style: context.text.labelSmall?.copyWith(color: context.hh.soft),
                  ),
                ),
                Text(
                  '$_left',
                  style: numberStyle(22, color: _left <= 5 ? context.hh.amber : context.hh.fg, weight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(cp.question, style: kanit(19, weight: FontWeight.w600)),
            const SizedBox(height: 14),
            for (final (i, ch) in cp.choices.indexed) ...[
              _Choice(
                text: ch,
                letter: 'ABCD'[i],
                state: _picked == null
                    ? null
                    : i == cp.answer
                    ? true
                    : (i == _picked ? false : null),
                onTap: _picked == null ? () => _pick(i) : null,
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 4),
            Text(
              _picked == null
                  ? 'ตอบถูกได้ +20 Hunt · ตอบผิดไม่เสียเวลา · คำถามตัวอย่าง'
                  : (_picked == cp.answer ? 'ถูกต้อง!' : (_picked == -1 ? 'หมดเวลา' : 'ยังไม่ถูก')),
              textAlign: TextAlign.center,
              style: context.text.labelSmall?.copyWith(
                color: _picked == null ? context.hh.muted : (_picked == cp.answer ? context.hh.green : context.hh.amber),
                fontWeight: _picked == null ? null : FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.text, required this.letter, required this.state, this.onTap});
  final String text, letter;

  /// null = ปกติ, true = คำตอบที่ถูก, false = เลือกผิด
  final bool? state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = state == null ? context.hh.line : (state! ? context.hh.green : context.hh.amber);
    return Material(
      color: state == null ? context.hh.card2 : color.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: color, width: 1.5)),
          child: Row(
            children: [
              Text(letter, style: numberStyle(16, color: state == null ? context.hh.soft : color, weight: FontWeight.w800)),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: context.text.bodyMedium)),
              if (state != null) Icon(state! ? Icons.check_circle_rounded : Icons.cancel_rounded, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
