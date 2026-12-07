import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/game/game_fx.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/device/device_service.dart';
import '../../data/models/health_models.dart';
import '../../data/game/game_rules.dart';
import '../../data/game/progress.dart';
import '../../providers.dart';
import '../game/game_widgets.dart';

class MeasureScreen extends ConsumerStatefulWidget {
  const MeasureScreen({super.key, this.initial = MetricType.heartRate});
  final MetricType initial;

  @override
  ConsumerState<MeasureScreen> createState() => _MeasureScreenState();
}

class _MeasureScreenState extends ConsumerState<MeasureScreen> {
  late MetricType _type = widget.initial;
  StreamSubscription<LiveReading>? _sub;
  Timer? _ticker;
  LiveReading? _reading;
  bool _running = false;
  String? _error;
  DateTime? _startedAt;

  /// ค่าที่วัดต่อเนื่อง (HR) จะหยุดเองหลังเวลานี้แล้วใช้ค่าล่าสุด
  static const _maxDuration = Duration(seconds: 60);
  static const _continuousDuration = Duration(seconds: 35);

  /// ความดันใช้เวลาวัดประมาณ 50–55 วินาที (ตามเอกสาร SDK)
  Duration get _limit => switch (_type) {
    MetricType.heartRate => _continuousDuration,
    MetricType.bloodPressure => const Duration(seconds: 80),
    _ => _maxDuration,
  };

  /// สถานะล่าสุดจากสายรัด (WEAR/BUSY/…) — ใช้แสดงคำแนะนำ และบอกสาเหตุถ้าหมดเวลาโดยไม่ได้ค่า
  String? _status;

  DeviceService? _device;
  LiveVitalsNotifier? _live;
  bool _livePaused = false;

  @override
  void initState() {
    super.initState();
    _live = ref.read(liveVitalsProvider.notifier);
  }

  void _resumeLive() {
    if (_livePaused) {
      _livePaused = false;
      _live?.resume();
    }
  }

  @override
  void dispose() {
    // ห้ามใช้ ref ใน dispose — ใช้ service ที่เก็บไว้แทน
    _ticker?.cancel();
    _sub?.cancel();
    if (_running) _device?.stopMeasure(_type).catchError((_) {});
    _resumeLive();
    super.dispose();
  }

  /// นับถอยหลัง 3-2-1 แบบเกม (ให้ผู้ใช้นิ่งก่อนวัด) แล้วเริ่มวัด
  Future<void> _startWithCountdown() async {
    if (!ref.read(deviceServiceProvider).current.isConnected && !ref.read(useMockProvider)) {
      setState(() => _error = 'เชื่อมสายรัดก่อนเริ่มวัด');
      return;
    }
    final ok = await showCountdown(
      context,
      title: 'วัด${_type.label}',
      hint: 'วางแขนนิ่ง ๆ ระดับหัวใจ แล้วหายใจปกติ',
      goLabel: 'วัด!',
    );
    if (ok && mounted) await _start();
  }

  Future<void> _start() async {
    final device = ref.read(deviceServiceProvider);
    _device = device;
    if (!device.current.isConnected && !ref.read(useMockProvider)) {
      setState(() => _error = 'เชื่อมสายรัดก่อนเริ่มวัด');
      return;
    }
    // พักวัดหัวใจสดของหน้าหลักก่อน ไม่งั้นสายรัดจะตอบว่าไม่ว่าง
    await ref.read(liveVitalsProvider.notifier).pause();
    _livePaused = true;
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _running = true;
      _reading = null;
      _error = null;
      _status = null;
      _startedAt = DateTime.now();
    });
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      final elapsed = DateTime.now().difference(_startedAt!);
      if (elapsed >= _limit) {
        final got = _reading?.value != null;
        if (!got) {
          setState(
            () => _error = switch (_status) {
              'WEAR' =>
                'สายรัดตรวจไม่พบการสวมใส่ตลอดการวัด — เลื่อนสายรัดขึ้นเหนือกระดูกข้อมือ 1 นิ้ว ให้เซนเซอร์ด้านหลังแนบผิว แล้วลองใหม่',
              'BUSY' => 'สายรัดกำลังวัดอัตโนมัติอยู่ รอประมาณ 1 นาทีแล้วลองใหม่',
              _ => 'ไม่ได้ค่าภายในเวลาที่กำหนด ลองอยู่นิ่ง ๆ แล้ววัดใหม่',
            },
          );
        }
        _stop(save: got);
      } else {
        setState(() {});
      }
    });
    _sub = device
        .measure(_type)
        .listen(
          (r) {
            if (!mounted) return;
            if (r.error != null) {
              setState(() => _error = _friendlyError(r.error!));
              _stop(save: false);
              return;
            }
            if (r.status != null && r.status != _status) setState(() => _status = r.status);
            setState(
              () => _reading = LiveReading(
                type: r.type,
                value: r.value ?? _reading?.value,
                value2: r.value2 ?? _reading?.value2,
                progress: r.progress,
                done: r.done,
              ),
            );
            if (r.done) _stop(save: true);
          },
          onError: (Object e) {
            if (mounted) setState(() => _error = e.toString());
            _stop(save: false);
          },
        );
  }

  Future<void> _stop({required bool save}) async {
    if (!_running) return;
    _running = false;
    _ticker?.cancel();
    await _sub?.cancel();
    _sub = null;
    try {
      await _device?.stopMeasure(_type);
    } catch (_) {}
    _resumeLive();
    final r = _reading;
    if (save && r?.value != null && mounted) {
      HapticFeedback.heavyImpact();
      final repo = await ref.read(repositoryProvider.future);
      await repo.saveMeasurement(HealthSample(type: _type, time: DateTime.now(), value: r!.value!, value2: r.value2));
      ref.invalidate(dashboardProvider);
      // ผลออก: จอสั่นเบา ๆ + XP ครั้งแรกของค่านี้ในวันนี้
      GameFx.hit(HH.green, strength: 0.6);
      final a = await ref
          .read(progressProvider.notifier)
          .award('measure-${_type.name}-${dayKey(DateTime.now())}', xp: GameRules.measureXp);
      celebrate(a, reason: 'วัด${_type.label}สำเร็จ');
    }
    if (mounted) setState(() {});
  }

  String _friendlyError(String code) => switch (code) {
    final c when c.contains('WEAR') =>
      'สายรัดตรวจไม่พบการสวมใส่ — เลื่อนสายรัดขึ้นเหนือกระดูกข้อมือ 1 นิ้ว ให้เซนเซอร์แนบผิว แล้วลองใหม่',
    final c when c.contains('BUSY') => 'สายรัดกำลังวัดค่าอื่นอยู่ รอประมาณ 1 นาทีแล้วลองใหม่',
    final c when c.contains('BATTERY') || c.contains('LOW_POWER') => 'แบตเตอรี่สายรัดต่ำเกินไป ชาร์จก่อนแล้วลองใหม่',
    final c when c.contains('CHARGING') => 'ถอดสายรัดออกจากที่ชาร์จก่อนวัด',
    _ => 'วัดไม่สำเร็จ ($code)',
  };

  /// คำแนะนำระหว่างวัดตามสถานะจากสายรัด
  String? get _statusHint => switch (_status) {
    'WEAR' => 'สายรัดยังไม่แนบผิว — ขยับให้เซนเซอร์ด้านหลังแนบข้อมือ (กำลังวัดต่อ)',
    'BUSY' => 'สายรัดกำลังวัดอัตโนมัติอยู่ รอสักครู่… (กำลังวัดต่อ)',
    _ => null,
  };

  double get _progress {
    if (!_running && _reading?.done == true) return 1;
    final p = _reading?.progress;
    if (p != null && p > 0) return p / 100;
    if (_startedAt == null || !_running) return 0;
    return (DateTime.now().difference(_startedAt!).inMilliseconds / _limit.inMilliseconds).clamp(0, 1);
  }

  String get _valueText {
    final r = _reading;
    if (r?.value == null) return '--';
    if (_type == MetricType.bloodPressure) {
      return '${r!.value!.toStringAsFixed(0)}/${r.value2?.toStringAsFixed(0) ?? '--'}';
    }
    return r!.value!.toStringAsFixed(_type == MetricType.temperature ? 1 : 0);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final measurable = MetricType.values.where((m) => m.measurable).toList();
    final finished = !_running && _reading?.value != null;
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded)),
                    Text('วัดค่าตอนนี้', style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 42,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: measurable.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final m = measurable[i];
                      final selected = m == _type;
                      return ChoiceChip(
                        selected: selected,
                        onSelected: _running
                            ? null
                            : (_) => setState(() {
                                _type = m;
                                _reading = null;
                                _error = null;
                              }),
                        avatar: Icon(m.icon, size: 18, color: selected ? Colors.white : m.color),
                        label: Text(m.label),
                        selectedColor: m.color.withValues(alpha: 0.35),
                        showCheckmark: false,
                      );
                    },
                  ),
                ),
                const Spacer(),
                _PulseOrb(
                  colors: _type.gradient,
                  active: _running,
                  progress: _progress,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_type.icon, color: Colors.white.withValues(alpha: 0.9), size: 30)
                          .animate(target: _running ? 1 : 0, onPlay: (ctl) => ctl.repeat(reverse: true))
                          .scaleXY(end: 1.18, duration: 500.ms),
                      const SizedBox(height: 8),
                      FittedBox(
                        child: Text(_valueText, style: numberStyle(56, color: Colors.white)),
                      ),
                      Text(_type.unit, style: context.text.titleSmall?.copyWith(color: Colors.white70)),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(
                    _error ??
                        (_running
                            ? (_statusHint ?? 'กำลังวัด… อยู่นิ่ง ๆ และวางแขนระดับหัวใจ')
                            : finished
                            ? 'บันทึกผลแล้ว ✓'
                            : 'สวมนาฬิกาให้กระชับ แล้วกดเริ่มวัด'),
                    key: ValueKey('$_error$_running$finished'),
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium?.copyWith(color: _error != null ? Colors.redAccent : c.muted),
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  child: _running
                      ? OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 52)),
                          onPressed: () => _stop(save: _reading?.value != null),
                          icon: const Icon(Icons.stop_rounded),
                          label: const Text('หยุด'),
                        )
                      : FilledButton.icon(
                          onPressed: _startWithCountdown,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(finished ? 'วัดอีกครั้ง' : 'เริ่มวัด'),
                        ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PulseOrb extends StatelessWidget {
  const _PulseOrb({required this.colors, required this.active, required this.progress, required this.child});
  final List<Color> colors;
  final bool active;
  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const size = 240.0;
    Widget ripple(int i) =>
        Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: colors.first.withValues(alpha: 0.5), width: 2),
              ),
            )
            .animate(onPlay: (c) => c.repeat(), delay: (i * 700).ms)
            .scaleXY(begin: 0.8, end: 1.35, duration: 2100.ms, curve: Curves.easeOut)
            .fadeOut(duration: 2100.ms);

    return SizedBox(
      width: size * 1.4,
      height: size * 1.4,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (active) ...[ripple(0), ripple(1), ripple(2)],
          ScoreRing(value: progress, colors: colors, size: size + 28, stroke: 6),
          Container(
            width: size - 20,
            height: size - 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [colors.first, colors.last], radius: 0.9),
              boxShadow: [BoxShadow(color: colors.last.withValues(alpha: 0.5), blurRadius: 40, spreadRadius: 2)],
            ),
            child: Center(child: child),
          ),
        ],
      ),
    );
  }
}
