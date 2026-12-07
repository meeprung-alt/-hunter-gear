import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// กรอบมือถือสำหรับพรีวิวบน PC (เวอร์ชันเว็บ) — จอกว้างเกินมือถือจะย่อแอปลงในกรอบขนาด iPhone 15 (393×852)
class PhoneFrame extends StatelessWidget {
  const PhoneFrame({super.key, required this.child});
  final Widget child;

  static const _screen = Size(393, 852);
  static const _bezel = 12.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    // จอเล็กอยู่แล้ว (เปิดบนมือถือจริงผ่านเบราว์เซอร์) → ไม่ต้องใส่กรอบ
    if (mq.size.width < 600) return child;

    final frame = Size(_screen.width + _bezel * 2, _screen.height + _bezel * 2);
    final scale = ((mq.size.height - 48) / frame.height).clamp(0.5, 1.0);

    return Material(
      color: const Color(0xFF1A1D21),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.scale(
              scale: scale,
              child: Container(
                width: frame.width,
                height: frame.height,
                padding: const EdgeInsets.all(_bezel),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(56),
                  border: Border.all(color: const Color(0xFF3A3F45), width: 2),
                  boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 40, offset: Offset(0, 20))],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(44),
                  child: MediaQuery(
                    data: mq.copyWith(
                      size: _screen,
                      padding: const EdgeInsets.only(top: 54, bottom: 34),
                      viewPadding: const EdgeInsets.only(top: 54, bottom: 34),
                      devicePixelRatio: mq.devicePixelRatio,
                    ),
                    child: Stack(
                      children: [
                        SizedBox.fromSize(size: _screen, child: child),
                        const _StatusBar(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (mq.size.width > 900)
              Padding(
                padding: const EdgeInsets.only(left: 32),
                child: SizedBox(
                  width: 260,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('HUNTER HEALTH · PREVIEW', style: labelCaps(size: 12, color: HH.green)),
                      const SizedBox(height: 12),
                      Text(
                        'พรีวิวบน PC — สายรัดเป็นข้อมูลจำลอง (เบราว์เซอร์ไม่มีบลูทูธ) '
                        'ข้อมูลเก็บในหน่วยความจำ รีเฟรชหน้าแล้วจะสร้างใหม่\n\n'
                        'AI Coach ใช้ได้จริงเมื่อใส่ Claude API key ในแท็บ "ตั้งค่า"',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: HH.muted, height: 1.6),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// แถบสถานะจำลอง (เวลา + Dynamic Island)
class _StatusBar extends StatelessWidget {
  const _StatusBar();

  @override
  Widget build(BuildContext context) {
    final now = TimeOfDay.now();
    final time = '${now.hour}:${now.minute.toString().padLeft(2, '0')}';
    return IgnorePointer(
      child: SizedBox(
        width: PhoneFrame._screen.width,
        height: 54,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 120,
              height: 34,
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(20)),
            ),
            Positioned(
              left: 34,
              top: 18,
              child: Text(time, style: numberStyle(15, weight: FontWeight.w600)),
            ),
            const Positioned(
              right: 30,
              top: 18,
              child: Row(
                children: [
                  Icon(Icons.signal_cellular_alt_rounded, size: 16, color: HH.fg),
                  SizedBox(width: 4),
                  Icon(Icons.wifi_rounded, size: 16, color: HH.fg),
                  SizedBox(width: 4),
                  Icon(Icons.battery_full_rounded, size: 18, color: HH.fg),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
