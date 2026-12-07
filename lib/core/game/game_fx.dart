import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// เอฟเฟกต์แบบเกมที่เรียกได้จากทุกที่ (controller หรือหน้าจอ) — แสดงผลโดย [GameFxLayer] ที่ครอบทั้งแอป
///
/// - `shake`  จอสั่น + สั่นเครื่อง (haptic)
/// - `flash`  จอแวบเป็นสี
/// - `toast`  ป้ายเลื่อนลงจากด้านบน (เช่น ZONE 3, +XP, LEVEL UP)
class GameFx {
  GameFx._();

  static final _events = StreamController<_FxEvent>.broadcast();

  static void shake({double strength = 1}) {
    HapticFeedback.heavyImpact();
    _events.add(_FxEvent.shake(strength));
  }

  static void flash(Color color) => _events.add(_FxEvent.flash(color));

  /// จอสั่น + แวบสี พร้อมกัน (ใช้ตอนเข้าโซนใหม่ / นับถอยหลัง / ชนะ)
  static void hit(Color color, {double strength = 1}) {
    shake(strength: strength);
    flash(color);
  }

  static void toast(String title, {String? subtitle, Color color = HH.green, IconData? icon, String? trailing}) =>
      _events.add(_FxEvent.toast(_Toast(title, subtitle, color, icon, trailing)));
}

class _FxEvent {
  _FxEvent.shake(this.strength) : color = null, toast = null;
  _FxEvent.flash(this.color) : strength = 0, toast = null;
  _FxEvent.toast(this.toast) : strength = 0, color = null;
  final double strength;
  final Color? color;
  final _Toast? toast;
}

class _Toast {
  _Toast(this.title, this.subtitle, this.color, this.icon, this.trailing);
  final String title;
  final String? subtitle;
  final Color color;
  final IconData? icon;
  final String? trailing;
}

/// ครอบทั้งแอป (MaterialApp.builder) — รับคำสั่งจาก [GameFx]
class GameFxLayer extends StatefulWidget {
  const GameFxLayer({super.key, required this.child});
  final Widget child;

  @override
  State<GameFxLayer> createState() => _GameFxLayerState();
}

class _GameFxLayerState extends State<GameFxLayer> with TickerProviderStateMixin {
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  late final _flash = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  StreamSubscription<_FxEvent>? _sub;
  double _strength = 1;
  Color _flashColor = HH.green;
  _Toast? _toast;
  int _toastKey = 0;
  Timer? _toastTimer;

  @override
  void initState() {
    super.initState();
    _sub = GameFx._events.stream.listen(_on);
  }

  void _on(_FxEvent e) {
    if (!mounted) return;
    final calm = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (e.toast != null) {
      _toastTimer?.cancel();
      setState(() {
        _toast = e.toast;
        _toastKey++;
      });
      _toastTimer = Timer(const Duration(milliseconds: 2400), () {
        if (mounted) setState(() => _toast = null);
      });
    } else if (e.color != null) {
      if (calm) return;
      _flashColor = e.color!;
      _flash.forward(from: 0);
    } else {
      if (calm) return;
      _strength = e.strength;
      _shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _toastTimer?.cancel();
    _shake.dispose();
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        AnimatedBuilder(
          animation: _shake,
          child: widget.child,
          builder: (_, child) {
            final t = _shake.value;
            if (t == 0 || t == 1) return child!;
            // สั่นแบบหน่วงลง: แกว่ง 5 รอบ แอมพลิจูดลดลงตามเวลา
            final decay = (1 - t) * 9 * _strength;
            final dx = math.sin(t * math.pi * 10) * decay;
            final dy = math.cos(t * math.pi * 8) * decay * 0.4;
            return Transform.translate(offset: Offset(dx, dy), child: child);
          },
        ),
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _flash,
            builder: (_, __) {
              final v = _flash.value;
              if (v == 0 || v == 1) return const SizedBox.shrink();
              return ColoredBox(
                color: _flashColor.withValues(alpha: 0.55 * (1 - v)),
                child: const SizedBox.expand(),
              );
            },
          ),
        ),
        if (_toast != null)
          Positioned(
            top: top + 10,
            left: 12,
            right: 12,
            child: IgnorePointer(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: _ToastView(key: ValueKey(_toastKey), t: _toast!),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ToastView extends StatelessWidget {
  const _ToastView({super.key, required this.t});
  final _Toast t;

  @override
  Widget build(BuildContext context) {
    final dark = t.color.computeLuminance() > 0.35;
    final fg = dark ? const Color(0xFF062B14) : Colors.white;
    return DarkZone(child: _body(fg));
  }

  Widget _body(Color fg) {
    return Material(
      type: MaterialType.transparency,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: t.color,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 20, offset: Offset(0, 6))],
        ),
        child: Row(
          children: [
            if (t.icon != null) ...[Icon(t.icon, color: fg, size: 26), const SizedBox(width: 10)],
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    style: numberStyle(22, color: fg, weight: FontWeight.w800),
                  ),
                  if (t.subtitle != null)
                    Text(
                      t.subtitle!,
                      style: kanit(14, color: fg, weight: FontWeight.w600),
                    ),
                ],
              ),
            ),
            if (t.trailing != null) ...[const SizedBox(width: 10), Text(t.trailing!, style: kanit(12, color: fg))],
          ],
        ),
      ).animate().slideY(begin: -1.2, end: 0, duration: 350.ms, curve: Curves.easeOutBack).fadeIn(duration: 200.ms),
    );
  }
}

// ================================================================== นับถอยหลัง 3-2-1-GO

/// นับถอยหลังเต็มจอก่อนเริ่มกิจกรรม/วัดค่า — คืน `true` เมื่อนับจบ, `false` ถ้าผู้ใช้กดยกเลิก
///
/// [onTick] ถูกเรียกทุกจังหวะ (3, 2, 1, แล้ว 0 = GO) — ใช้พูด/สั่นสายรัด
Future<bool> showCountdown(
  BuildContext context, {
  required String title,
  String? hint,
  String goLabel = 'GO!',
  void Function(int n)? onTick,
}) async {
  final ok = await Navigator.of(context).push<bool>(
    PageRouteBuilder<bool>(
      opaque: false,
      barrierDismissible: false,
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, __, ___) => DarkZone(
        child: _Countdown(title: title, hint: hint, goLabel: goLabel, onTick: onTick),
      ),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ),
  );
  return ok ?? false;
}

class _Countdown extends StatefulWidget {
  const _Countdown({required this.title, this.hint, required this.goLabel, this.onTick});
  final String title;
  final String? hint;
  final String goLabel;
  final void Function(int n)? onTick;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  static const _colors = [HH.gold, HH.amber, HH.cyan, HH.green]; // index = n (0 = GO)
  int _n = 3;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _beat();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_n == 0) {
        t.cancel();
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      setState(() => _n--);
      _beat();
    });
  }

  void _beat() {
    GameFx.hit(_colors[_n], strength: _n == 0 ? 1.4 : 0.8);
    SystemSound.play(SystemSoundType.click);
    widget.onTick?.call(_n);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _colors[_n];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(false);
      },
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(colors: [Color(0xF210301F), Color(0xF8060708)], radius: 0.9),
          ),
          child: SafeArea(
            child: Column(
              children: [
                const Spacer(),
                Text(
                  widget.title,
                  style: labelCaps(size: 16, color: HH.soft, forText: widget.title),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: 260,
                  height: 260,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: c, width: 4),
                            ),
                          )
                          .animate(key: ValueKey('r$_n'))
                          .scaleXY(begin: 0.55, end: 1.6, duration: 900.ms, curve: Curves.easeOut)
                          .fadeOut(duration: 900.ms),
                      Text(
                            _n == 0 ? widget.goLabel : '$_n',
                            style: numberStyle(_n == 0 ? 110 : 170, color: c, weight: FontWeight.w800),
                          )
                          .animate(key: ValueKey('n$_n'))
                          .scaleXY(begin: 2.6, end: 1, duration: 520.ms, curve: Curves.elasticOut)
                          .fadeIn(duration: 160.ms),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                if (widget.hint != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: Text(
                      widget.hint!,
                      textAlign: TextAlign.center,
                      style: context.text.bodySmall?.copyWith(color: HH.muted),
                    ),
                  ),
                const Spacer(),
                TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('ยกเลิก')),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ================================================================== จอชนะ (ภารกิจสำเร็จ)

/// จอ "ภารกิจสำเร็จ!" — ดาวเด้งทีละดวง, XP/เหรียญวิ่งขึ้น, ปุ่มรับรางวัล
Future<void> showVictory(
  BuildContext context, {
  required String title,
  required int stars,
  required int xp,
  required int coins,
  List<(String, String)> stats = const [],
  String? note,
  String button = 'รับรางวัล',
}) => Navigator.of(context).push<void>(
  PageRouteBuilder<void>(
    opaque: false,
    transitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (_, __, ___) => DarkZone(
      child: _Victory(title: title, stars: stars, xp: xp, coins: coins, stats: stats, note: note, button: button),
    ),
    transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
  ),
);

class _Victory extends StatefulWidget {
  const _Victory({
    required this.title,
    required this.stars,
    required this.xp,
    required this.coins,
    required this.stats,
    required this.note,
    required this.button,
  });
  final String title;
  final int stars, xp, coins;
  final List<(String, String)> stats;
  final String? note;
  final String button;

  @override
  State<_Victory> createState() => _VictoryState();
}

class _VictoryState extends State<_Victory> {
  final _timers = <Timer>[];

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < widget.stars; i++) {
      _timers.add(Timer(Duration(milliseconds: 350 + i * 250), () => GameFx.shake(strength: 0.5 + i * 0.25)));
    }
    _timers.add(Timer(Duration(milliseconds: 400 + widget.stars * 250), () => GameFx.flash(HH.gold)));
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(center: Alignment(0, -0.4), radius: 1, colors: [Color(0xF23A3210), Color(0xF80B0C0E)]),
      ),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    style: kanit(34, color: HH.gold, weight: FontWeight.w800),
                  ).animate().scaleXY(begin: 1.8, end: 1, duration: 500.ms, curve: Curves.elasticOut).fadeIn(),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Padding(
                          padding: EdgeInsets.only(bottom: i == 1 ? 14 : 0, left: 4, right: 4),
                          child:
                              Icon(
                                    Icons.star_rounded,
                                    size: i == 1 ? 84 : 66,
                                    color: i < widget.stars ? HH.gold : HH.tick,
                                  )
                                  .animate(delay: (350 + i * 250).ms)
                                  .scaleXY(begin: 0, end: 1, duration: 450.ms, curve: Curves.elasticOut),
                        ),
                    ],
                  ),
                  if (widget.stats.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                      decoration: BoxDecoration(color: HH.card, borderRadius: BorderRadius.circular(18)),
                      child: Row(
                        children: [
                          for (final (label, value) in widget.stats)
                            Expanded(
                              child: Column(
                                children: [
                                  Text(value, style: numberStyle(22)),
                                  Text(label, style: context.text.labelSmall?.copyWith(color: HH.muted)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _Reward(value: widget.xp, label: 'XP', color: HH.green),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _Reward(value: widget.coins, label: 'เหรียญ', color: HH.gold),
                      ),
                    ],
                  ),
                  if (widget.note != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      widget.note!,
                      textAlign: TextAlign.center,
                      style: context.text.bodySmall?.copyWith(color: HH.soft),
                    ),
                  ],
                  const SizedBox(height: 20),
                  GoldButton(label: widget.button, onPressed: () => Navigator.of(context).pop()),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Reward extends StatelessWidget {
  const _Reward({required this.value, required this.label, required this.color});
  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14),
    decoration: BoxDecoration(color: HH.card, borderRadius: BorderRadius.circular(16)),
    child: Column(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value.toDouble()),
          duration: const Duration(milliseconds: 1100),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => Text(
            '+${v.round()}',
            style: numberStyle(32, color: color, weight: FontWeight.w800),
          ),
        ),
        Text(label, style: context.text.labelSmall?.copyWith(color: HH.muted)),
      ],
    ),
  );
}

/// ปุ่มสีทอง (รับรางวัล) — กดแล้วยุบลงแบบปุ่มเกม
class GoldButton extends StatelessWidget {
  const GoldButton({super.key, required this.label, this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => PressDown(
    onTap: onPressed,
    shadow: const Color(0xFFB8860B),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE36B), HH.gold],
        ),
      ),
      child: Text(
        label,
        style: kanit(20, color: const Color(0xFF3A2A00), weight: FontWeight.w800),
      ),
    ),
  );
}

/// ห่อปุ่มให้ "ยุบลง" ตอนกด เหมือนปุ่มเกม (เงาแข็งด้านล่างหายไปขณะกด) + สั่นเบา ๆ
class PressDown extends StatefulWidget {
  const PressDown({super.key, required this.child, this.onTap, this.shadow = HH.goShadow, this.radius = 16});
  final Widget child;
  final VoidCallback? onTap;
  final Color shadow;
  final double radius;

  @override
  State<PressDown> createState() => _PressDownState();
}

class _PressDownState extends State<PressDown> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    const depth = 4.0;
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        onTapDown: enabled ? (_) => _set(true) : null,
        onTapCancel: () => _set(false),
        onTapUp: enabled ? (_) => _set(false) : null,
        onTap: enabled
            ? () {
                HapticFeedback.lightImpact();
                SystemSound.play(SystemSoundType.click);
                widget.onTap!();
              }
            : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 70),
          margin: EdgeInsets.only(top: _down ? depth : 0, bottom: _down ? 0 : depth),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: [BoxShadow(color: widget.shadow, offset: Offset(0, _down ? 0 : depth))],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
