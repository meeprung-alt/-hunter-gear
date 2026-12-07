import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// เหรียญ Hunter (ขอบทอง พื้นน้ำเงิน สายฟ้านีออนแดง-ฟ้า)
/// ใช้รูปจริงจาก assets/images/hunter_coin.png ถ้ามี — ถ้าไม่มีจะวาดด้วยโค้ดให้หน้าตาใกล้เคียงกัน
class HunterCoin extends StatelessWidget {
  const HunterCoin({super.key, this.size = 24});
  final double size;

  static const asset = 'assets/images/hunter_coin.png';

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Image.asset(
      asset,
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => CustomPaint(size: Size.square(size), painter: const _CoinPainter()),
    ),
  );
}

class _CoinPainter extends CustomPainter {
  const _CoinPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final outer = Rect.fromCircle(center: c, radius: r);

    // เงาใต้เหรียญ
    canvas.drawCircle(
      c.translate(0, r * 0.06),
      r * 0.96,
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.08),
    );

    // ขอบทอง (ไล่เฉดบน→ล่าง ให้ดูนูน)
    canvas.drawCircle(
      c,
      r * 0.96,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFF3A0), Color(0xFFFFC92E), Color(0xFFF0A000), Color(0xFFB86A00)],
          stops: [0.0, 0.35, 0.7, 1.0],
        ).createShader(outer),
    );
    // ร่องขอบด้านใน
    canvas.drawCircle(
      c,
      r * 0.78,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFB86A00), Color(0xFFFFD84D), Color(0xFFFFF1A8)],
        ).createShader(outer),
    );

    // พื้นน้ำเงินตรงกลาง
    final inner = Rect.fromCircle(center: c, radius: r * 0.70);
    canvas.drawCircle(
      c,
      r * 0.70,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          radius: 1.0,
          colors: [Color(0xFF3D7BFF), Color(0xFF1740C8), Color(0xFF0A1F7A)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(inner),
    );

    // สายฟ้า
    Offset p(double x, double y) => Offset(c.dx + x * r, c.dy + y * r);
    final bolt = Path()
      ..moveTo(p(0.22, -0.52).dx, p(0.22, -0.52).dy)
      ..lineTo(p(-0.30, 0.06).dx, p(-0.30, 0.06).dy)
      ..lineTo(p(0.02, 0.06).dx, p(0.02, 0.06).dy)
      ..lineTo(p(-0.20, 0.52).dx, p(-0.20, 0.52).dy)
      ..lineTo(p(0.32, -0.08).dx, p(0.32, -0.08).dy)
      ..lineTo(p(0.00, -0.08).dx, p(0.00, -0.08).dy)
      ..close();
    final boltShader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFFF3B3B), Color(0xFFFF3B3B), Color(0xFF2EE6FF), Color(0xFF2EE6FF)],
      stops: [0.0, 0.42, 0.58, 1.0],
    ).createShader(inner);
    final stroke = max(1.0, r * 0.07);
    // แสงเรืองนีออน
    canvas.drawPath(
      bolt,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 2.4
        ..strokeJoin = StrokeJoin.round
        ..shader = boltShader
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.09),
    );
    canvas.drawPath(
      bolt,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeJoin = StrokeJoin.round
        ..shader = boltShader,
    );
    // แกนกลางสีขาวของหลอดนีออน
    canvas.drawPath(
      bolt,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 0.35
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xE6FFFFFF),
    );

    // ไฮไลต์มันวาวด้านบนซ้าย
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r * 0.87),
      pi * 1.05,
      pi * 0.45,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.06
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xAAFFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant _CoinPainter old) => false;
}

/// ป้ายยอดเหรียญ: [เหรียญ] 1,240 — ตัวเลขนับขึ้นเมื่อได้เหรียญเพิ่ม
class CoinBalance extends StatelessWidget {
  const CoinBalance({super.key, required this.coins, this.size = 22});
  final int coins;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(4, 4, size * 0.55, 4),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size),
      gradient: const LinearGradient(colors: [Color(0x33FFC92E), Color(0x1A2E6BFF)]),
      border: Border.all(color: const Color(0x66FFC92E)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        HunterCoin(size: size),
        SizedBox(width: size * 0.3),
        TweenAnimationBuilder<double>(
          tween: Tween(end: coins.toDouble()),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, v, _) => Text(
            _group(v.round()),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: const Color(0xFFFFD84D),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    ),
  );

  static String _group(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }
}
