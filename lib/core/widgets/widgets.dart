import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:material_ui/material_ui.dart';

import '../../data/models/health_models.dart';
import '../game/game_fx.dart';
import '../theme/app_theme.dart';

/// พื้นหลังของทุกจอ: เนื้อหาพื้นขาวนวล + แถบมืดใต้แถบสถานะ (ต่อกับหัวจอมืด [HeadBand])
class GradientBackground extends StatelessWidget {
  const GradientBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return ColoredBox(
      color: context.hh.bg,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: top + 10,
            child: const ColoredBox(color: HH.screen),
          ),
          child,
        ],
      ),
    );
  }
}

/// หัวจอมืดแบบเกม (ธีม "หัวมืด ตัวขาว"): กว้างเต็มจอแม้อยู่ใน ListView ที่มี padding ซ้ายขวา
/// ท้ายแถบมีขอบโค้งของแผ่นเนื้อหาสีขาวซ้อนขึ้นมา
class HeadBand extends StatelessWidget {
  const HeadBand({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return OverflowBox(
      fit: OverflowBoxFit.deferToChild,
      minWidth: w,
      maxWidth: w,
      child: DarkZone(
        child: ColoredBox(
          color: HH.screen,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 22,
                decoration: BoxDecoration(
                  color: Pal.day.bg,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// การ์ดพื้นเรียบ มุม 16 — พื้นขาวมีเงาบาง ๆ + เส้นขอบ, พื้นมืดเป็นการ์ดเทาเข้ม
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
    this.radius = 16,
    this.tint,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;

  /// ไม่ใช้แล้วในธีมนี้ (คงไว้เพื่อให้หน้าที่เรียกเดิมไม่พัง)
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final p = context.hh;
    final br = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: br, boxShadow: p.cardShadow),
      child: Material(
        color: p.card,
        shape: RoundedRectangleBorder(
          borderRadius: br,
          side: p.dark ? BorderSide.none : BorderSide(color: p.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// จุดสีหน้าป้าย (แทนไอคอน gradient เดิม)
class GradientIcon extends StatelessWidget {
  const GradientIcon({super.key, required this.icon, required this.colors, this.size = 36});
  final IconData icon;
  final List<Color> colors;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * 0.32),
      color: colors.first.withValues(alpha: 0.12),
    ),
    child: Icon(icon, size: size * 0.55, color: colors.first),
  );
}

/// ป้ายหัวการ์ด: จุดสี + ตัวพิมพ์ใหญ่ เช่น "● HEART RATE"
class DotLabel extends StatelessWidget {
  const DotLabel(this.text, {super.key, this.color = HH.green});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(
        text.toUpperCase(),
        style: labelCaps(size: 9.5, color: context.hh.muted, forText: text),
      ),
    ],
  );
}

/// ป้ายสถานะเล็ก ๆ เช่น "อยู่ในช่วงปกติ" (เขียว) / "สูงขึ้นช่วงบ่าย" (ส้ม)
class StatusTag extends StatelessWidget {
  const StatusTag(this.text, {super.key, this.warn = false});
  final String text;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final c = warn ? context.hh.amber : context.hh.green;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: context.text.labelSmall?.copyWith(color: c, fontSize: 10.5, height: 1)),
    );
  }
}

/// ปุ่มเขียวแบบเกม (gradient + เงาแข็งด้านล่าง) — กดแล้วยุบลง + เสียงคลิก + สั่นเบา ๆ
class GameButton extends StatelessWidget {
  const GameButton({super.key, required this.label, this.onPressed, this.leading});
  final String label;

  /// ไอคอนหน้าข้อความ เช่น เหรียญ
  final Widget? leading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: PressDown(
        onTap: onPressed,
        radius: 14,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [HH.goTop, HH.goBottom],
            ),
          ),
          alignment: Alignment.center,
          child: IconTheme.merge(
            data: const IconThemeData(color: HH.goText),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 8)],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: context.text.titleMedium?.copyWith(
                      color: HH.goText,
                      fontWeight: FontWeight.w800,
                      height: 1,
                      shadows: const [Shadow(color: Color(0x55000000), offset: Offset(0, 1), blurRadius: 1)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// ลูกแก้วอนุภาค (พอร์ตจาก mockup.html) — วาดด้วย Ticker + CustomPainter(repaint)
/// ไม่ setState ทุกเฟรม และหยุดเองเมื่อจอถูกซ่อน (TickerMode)
class ParticleOrb extends StatefulWidget {
  const ParticleOrb({super.key, this.child, this.particles = 520, this.size = 290});
  final Widget? child;

  /// จำนวนจุด — ลดลงอัตโนมัติถ้าผู้ใช้ปิดแอนิเมชันในระบบ
  final int particles;
  final double size;

  @override
  State<ParticleOrb> createState() => _ParticleOrbState();
}

class _Particle {
  _Particle(Random r)
    : a = r.nextDouble() * pi * 2,
      r = 0.42 + sqrt(r.nextDouble()) * 0.58,
      s = 0.4 + r.nextDouble() * 1.7,
      v = (r.nextDouble() - 0.5) * 0.00016,
      p = r.nextDouble() * 6.28,
      o = 0.25 + r.nextDouble() * 0.75;
  final double a, r, s, v, p, o;
}

class _ParticleOrbState extends State<ParticleOrb> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _time = ValueNotifier<double>(0);
  late List<_Particle> _particles;

  @override
  void initState() {
    super.initState();
    _particles = _make(widget.particles);
    _ticker = createTicker((elapsed) => _time.value = elapsed.inMicroseconds / 1000.0)..start();
  }

  List<_Particle> _make(int n) {
    final r = Random(7);
    return List.generate(n, (_) => _Particle(r));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    final want = reduced ? widget.particles ~/ 3 : widget.particles;
    if (want != _particles.length) _particles = _make(want);
    if (reduced && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _OrbPainter(_particles, _time),
        child: Center(child: widget.child),
      ),
    ),
  );
}

class _OrbPainter extends CustomPainter {
  _OrbPainter(this.ps, this.time) : super(repaint: time);
  final List<_Particle> ps;
  final ValueNotifier<double> time;
  final _dot = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final c = size.center(Offset.zero);
    final R = size.width * 0.47;
    canvas.drawCircle(
      c,
      R,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF070A07), Color(0xE6143A18), Color(0xF2419C46), Color(0x0045A048)],
          stops: [0.25, 0.55, 0.92, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: R)),
    );
    for (final p in ps) {
      final a = p.a + t * p.v;
      final wob = 1 + sin(t * 0.0006 + p.p) * 0.025;
      final rr = p.r * R * 0.96 * wob;
      final tw = 0.55 + 0.45 * sin(t * 0.0016 + p.p);
      final alpha = (p.o * tw * (0.35 + p.r * 0.65)).clamp(0.0, 1.0);
      _dot.color = Color.fromRGBO(178, 242, 170, alpha);
      canvas.drawCircle(Offset(c.dx + cos(a) * rr, c.dy + sin(a) * rr), p.s * (0.5 + p.r * 0.6), _dot);
    }
  }

  @override
  bool shouldRepaint(covariant _OrbPainter old) => old.ps != ps;
}

/// มาตรวัดแบบขีด (ก้าววันนี้) — ขีดชี้ตามสัดส่วน
class TickGauge extends StatelessWidget {
  const TickGauge({super.key, required this.ratio, required this.labels});
  final double ratio;
  final List<String> labels;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 30,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: ratio.clamp(0, 1)),
          duration: const Duration(milliseconds: 1200),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => CustomPaint(size: Size.infinite, painter: _TickPainter(v, context.hh)),
        ),
      ),
      const SizedBox(height: 6),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final l in labels)
            Text(
              l,
              style: numberStyle(10, color: context.hh.muted, weight: FontWeight.w500),
            ),
        ],
      ),
    ],
  );
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.ratio, this.pal);
  final double ratio;
  final Pal pal;

  @override
  void paint(Canvas canvas, Size size) {
    final tickTop = size.height - 26;
    for (var x = 0.0; x <= size.width; x += 6) {
      // จางที่ขอบซ้าย/ขวา 8% เหมือน mask ใน mockup
      final edge = min(x, size.width - x) / (size.width * 0.08);
      final p = Paint()
        ..color = pal.tick.withValues(alpha: edge.clamp(0.0, 1.0))
        ..strokeWidth = 1;
      canvas.drawLine(Offset(x, tickTop), Offset(x, size.height), p);
    }
    final px = size.width * ratio;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(px - 1, 0, 2, size.height), const Radius.circular(2)),
      Paint()..color = pal.fg,
    );
  }

  @override
  bool shouldRepaint(covariant _TickPainter old) => old.ratio != ratio || old.pal != pal;
}

/// กราฟเส้นเล็ก ๆ แบบไม่มีแกน
class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.values, required this.colors, this.height = 36, this.fill = true});
  final List<double> values;
  final List<Color> colors;
  final double height;
  final bool fill;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(painter: _SparkPainter(values, colors.first, fill)),
  );
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.values, this.color, this.fill);
  final List<double> values;
  final Color color;
  final bool fill;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final lo = values.reduce(min), hi = values.reduce(max);
    final span = (hi - lo).abs() < 1e-6 ? 1.0 : hi - lo;
    Offset pt(int i) =>
        Offset(size.width * i / (values.length - 1), size.height - 3 - (values[i] - lo) / span * (size.height - 6));
    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < values.length; i++) {
      final p0 = pt(i - 1), p1 = pt(i);
      final mx = (p0.dx + p1.dx) / 2;
      path.cubicTo(mx, p0.dy, mx, p1.dy, p1.dx, p1.dy);
    }
    if (fill) {
      final area = Path.from(path)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _SparkPainter old) => old.values != values || old.color != color;
}

/// วงแหวนความคืบหน้า (ใช้ในหน้าวัดค่าและแบตเตอรี่)
class ScoreRing extends StatelessWidget {
  const ScoreRing({
    super.key,
    required this.value,
    required this.colors,
    this.size = 150,
    this.stroke = 14,
    this.child,
  });

  final double value;
  final List<Color> colors;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value.clamp(0, 1)),
    duration: const Duration(milliseconds: 900),
    curve: Curves.easeOutCubic,
    builder: (context, v, _) => SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(v, colors.first, stroke, context.hh.line),
        child: Center(child: child),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color, this.stroke, this.track);
  final double value;
  final Color track;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(rect, 0, 2 * pi, false, base);
    if (value <= 0) return;
    canvas.drawArc(
      rect,
      -pi / 2,
      2 * pi * value,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.value != value || old.color != color;
}

/// ตัวเลขที่นับขึ้นแบบแอนิเมชัน
class AnimatedNumber extends StatelessWidget {
  const AnimatedNumber({super.key, required this.value, required this.style, this.decimals = 0, this.grouped = false});
  final double value;
  final TextStyle style;
  final int decimals;
  final bool grouped;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value),
    duration: const Duration(milliseconds: 1000),
    curve: Curves.easeOutCubic,
    builder: (_, v, __) => Text(grouped ? formatInt(v.round()) : v.toStringAsFixed(decimals), style: style),
  );
}

/// 6812 → "6,812"
String formatInt(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// แถบสัดส่วนช่วงการนอน (ลึก / ตื้น / ตื่น)
class SleepStageBar extends StatelessWidget {
  const SleepStageBar({super.key, required this.session, this.height = 10});
  final SleepSession session;
  final double height;

  static const deep = HH.green2;
  static const light = Color(0xFF7CEFC6);
  static const awake = HH.amber;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final total = s.totalMinutes == 0 ? 1 : s.totalMinutes;
    Widget seg(int minutes, Color color) => Expanded(
      flex: (minutes * 1000 ~/ total).clamp(1, 1000),
      child: Container(color: color),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            seg(s.deepMinutes, deep),
            seg(s.lightMinutes, light),
            if (s.awakeMinutes > 0) seg(s.awakeMinutes, awake),
          ],
        ),
      ),
    );
  }
}

/// markdown แบบง่าย: ### หัวข้อ, - bullet, **ตัวหนา** (ตัวตรงเสมอ — ไม่ใช้ตัวเอียง)
class SimpleMarkdown extends StatelessWidget {
  const SimpleMarkdown(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  static List<InlineSpan> inline(String s, TextStyle base) {
    final spans = <InlineSpan>[];
    final re = RegExp(r'\*\*(.+?)\*\*|(?<![\w])_(.+?)_(?![\w])');
    var last = 0;
    for (final m in re.allMatches(s)) {
      if (m.start > last) spans.add(TextSpan(text: s.substring(last, m.start)));
      if (m.group(1) != null) {
        spans.add(
          TextSpan(
            text: m.group(1),
            style: base.copyWith(fontWeight: FontWeight.w600),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: m.group(2),
            style: base.copyWith(color: (base.color ?? HH.muted).withValues(alpha: 0.65)),
          ),
        );
      }
      last = m.end;
    }
    if (last < s.length) spans.add(TextSpan(text: s.substring(last)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final base = style ?? context.text.bodyMedium!;
    final children = <Widget>[];
    for (final raw in text.split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        children.add(const SizedBox(height: 6));
      } else if (line.startsWith('#')) {
        final t = line.replaceFirst(RegExp(r'^#+\s*'), '');
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: Text.rich(
              TextSpan(children: inline(t, base)),
              style: base.copyWith(fontWeight: FontWeight.w600, fontSize: (base.fontSize ?? 14) + 1),
            ),
          ),
        );
      } else if (RegExp(r'^\s*([-*•]|\d+\.)\s+').hasMatch(line)) {
        final m = RegExp(r'^\s*([-*•]|\d+\.)\s+').firstMatch(line)!;
        final marker = m.group(1)!;
        final body = line.substring(m.end);
        children.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 2, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 18,
                  child: Text(
                    RegExp(r'\d').hasMatch(marker) ? marker : '•',
                    style: base.copyWith(color: context.hh.green, fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  child: Text.rich(TextSpan(children: inline(body, base)), style: base),
                ),
              ],
            ),
          ),
        );
      } else {
        children.add(Text.rich(TextSpan(children: inline(line, base)), style: base));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }
}

/// หัวจอแบบภาพร่าง: ป้ายตัวพิมพ์ใหญ่กลางจอ + บรรทัดรองเล็ก ๆ
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onSubtitleTap,
    this.below = const [],
    this.sideWidth = 44,
  });
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onSubtitleTap;

  /// วิดเจ็ตเด่นที่อยู่ในหัวจอมืดต่อจากชื่อ (เช่น เลเวล/ลูกแก้วคะแนน)
  final List<Widget> below;

  /// ความกว้างช่องซ้าย/ขวา (เท่ากันเพื่อให้ชื่ออยู่กลาง) — กว้างขึ้นเมื่อมีปุ่มหลายอัน
  final double sideWidth;

  @override
  Widget build(BuildContext context) => HeadBand(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 6, 0, 6),
        child: SizedBox(
          height: 58,
          // แบบเดียวกับ AppBar: ปุ่มซ้าย/ขวากว้างตามจริง ชื่ออยู่กลางและไม่ทับปุ่ม
          child: NavigationToolbar(
            leading: leading == null
                ? SizedBox(width: sideWidth)
                : ConstrainedBox(
                    constraints: BoxConstraints(minWidth: sideWidth),
                    child: Align(alignment: Alignment.centerLeft, widthFactor: 1, child: leading),
                  ),
            trailing: trailing == null
                ? SizedBox(width: sideWidth)
                : ConstrainedBox(
                    constraints: BoxConstraints(minWidth: sideWidth),
                    child: Align(alignment: Alignment.centerRight, widthFactor: 1, child: trailing),
                  ),
            middleSpacing: 8,
            middle: Builder(
              builder: (context) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title.toUpperCase(),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: labelCaps(forText: title, color: context.hh.fg),
                  ),
                  if (subtitle != null)
                    GestureDetector(
                      onTap: onSubtitleTap,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          subtitle!,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.labelSmall?.copyWith(
                            color: context.hh.muted,
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      ...below,
    ],
  );
}

/// หัวข้อ section
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title.toUpperCase(),
            style: labelCaps(color: context.hh.muted, forText: title),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    ),
  );
}

/// ข้อความท้ายจอที่ต้องมีตามข้อกำหนด
class HealthDisclaimer extends StatelessWidget {
  const HealthDisclaimer({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(
      'ข้อมูลเพื่อการออกกำลังกายทั่วไป ไม่ใช่การวินิจฉัยทางการแพทย์',
      textAlign: TextAlign.center,
      style: context.text.labelSmall?.copyWith(color: context.hh.muted, fontWeight: FontWeight.w300),
    ),
  );
}
