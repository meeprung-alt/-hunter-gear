import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/route/route_models.dart';
import '../../data/workout/workout_logic.dart';
import '../../data/workout/workout_models.dart';
import 'route_map.dart';

/// ข้อมูลบนการ์ดแชร์ (รูปสัดส่วน 4:5 — เหมาะกับโพสต์ Facebook / LINE / IG)
class ShareCardData {
  const ShareCardData({
    required this.title,
    required this.subtitle,
    required this.distanceKm,
    required this.stats,
    required this.points,
    this.badge,
    this.badgeStars = 0,
    this.caption = '',
    this.trimmed = false,
  });

  final String title, subtitle;
  final String distanceKm;
  final List<(String, String)> stats;

  /// ลายเส้น (ตัดต้น/ท้ายแล้วถ้า [trimmed])
  final List<RoutePt> points;
  final String? badge;

  /// ดาวต่อท้ายป้าย (วาดเป็นไอคอน — ฟอนต์ไทยไม่มีตัว ★)
  final int badgeStars;

  /// ข้อความแนบ (Facebook ไม่รับข้อความจากแอปอื่น — ข้อมูลสำคัญจึงอยู่ในรูป)
  final String caption;
  final bool trimmed;

  /// การ์ดจากกิจกรรมที่บันทึกแล้ว — ตัด 200 ม. แรก/ท้ายออก (ไม่ให้รู้ตำแหน่งบ้าน)
  factory ShareCardData.fromWorkout(Workout w, {String? routeName}) {
    final all = withDistances([for (final p in w.track) (p.lat, p.lon)]);
    final (pts, _) = trimForShare(all, null);
    final trimmed = pts.length != all.length || (all.isNotEmpty && pts.last.d != all.last.d);
    final km = w.distanceM == null ? '—' : (w.distanceM! / 1000).toStringAsFixed(2);
    final stars = w.stars ?? 0;
    final badge = w.routeId != null && w.routeDone
        ? (stars == 3 ? 'ทำลายสถิติ!' : 'ถึงเส้นชัย')
        : (stars > 0 ? 'ภารกิจสำเร็จ' : null);
    final d = w.startedAt.toLocal();
    return ShareCardData(
      title: routeName != null ? 'เส้นทาง: $routeName' : w.displayTitle,
      subtitle: '${w.sport.label} · ${d.day}/${d.month}/${d.year + 543}',
      distanceKm: km,
      stats: [
        ('เวลา', fmtDuration(w.movingS)),
        if (w.distanceM != null) ('เพซ /กม.', fmtPace(w.paceSPerKm)),
        if (w.avgHr != null) ('หัวใจเฉลี่ย', '${w.avgHr}'),
        if (w.kcalEstimate != null) ('kcal ~', '${w.kcalEstimate!.round()}'),
      ],
      points: pts,
      badge: badge,
      badgeStars: stars,
      trimmed: trimmed,
      caption:
          '${w.sport.label} $km กม. ใน ${fmtDuration(w.movingS)}${routeName != null ? ' · เส้นทาง $routeName' : ''} 🏃 #HunterHealth #GOHUNTER',
    );
  }

  /// การ์ดของเส้นทาง (สถิติดีสุด)
  factory ShareCardData.fromRoute(RouteDef r) {
    final (pts, _) = trimForShare(r.points, null);
    final km = (r.distanceM / 1000).toStringAsFixed(2);
    return ShareCardData(
      title: r.name,
      subtitle: '${r.sport.label} · วิ่งแล้ว ${r.attempts} ครั้ง',
      distanceKm: km,
      stats: [
        ('สถิติดีสุด', r.myBestS == null ? '—' : fmtClock(r.myBestS!)),
        if (r.myBestS != null) ('เพซ /กม.', fmtPace(r.myBestS! / (r.distanceM / 1000))),
        ('ครั้งที่วิ่ง', '${r.attempts}'),
      ],
      points: pts,
      badge: r.myBestS == null ? null : 'ใครกล้ามาท้า?',
      trimmed: pts.length != r.points.length,
      caption:
          'เส้นทาง ${r.name} $km กม.${r.myBestS == null ? '' : ' สถิติ ${fmtClock(r.myBestS!)}'} 🏃 #HunterHealth #GOHUNTER',
    );
  }
}

/// การ์ดที่จะกลายเป็นรูป (ขนาดตรรกะ 360×450 → ส่งออก 1080×1350)
class ShareCard extends StatelessWidget {
  const ShareCard({super.key, required this.d, required this.showMap});
  final ShareCardData d;
  final bool showMap;

  static const size = Size(360, 450);

  @override
  Widget build(BuildContext context) => DarkZone(child: _card());

  Widget _card() => SizedBox.fromSize(
    size: size,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B0C0E), Color(0xFF0E2A1D), Color(0xFF0B0C0E)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('HUNTER HEALTH', style: labelCaps(size: 11, color: HH.green)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    d.subtitle,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: kanit(11, color: HH.soft, weight: FontWeight.w500),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 205,
              child: d.points.length < 2
                  ? _NoRoute()
                  : showMap
                  ? RouteMap(route: d.points, height: 205, interactive: false)
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: ColoredBox(
                        color: const Color(0xFF12171B),
                        child: CustomPaint(painter: RouteLinePainter(d.points), size: Size.infinite),
                      ),
                    ),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Flexible(
                  flex: 3,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomLeft,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(d.distanceKm, style: numberStyle(58, weight: FontWeight.w900)),
                        const SizedBox(width: 6),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text('กม.', style: kanit(20, color: HH.soft)),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (d.badge != null)
                  Flexible(
                    flex: 2,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.bottomRight,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: HH.gold, borderRadius: BorderRadius.circular(10)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              d.badge!,
                              style: kanit(12, color: const Color(0xFF3A2A00), weight: FontWeight.w800),
                            ),
                            for (var i = 0; i < d.badgeStars; i++)
                              const Icon(Icons.star_rounded, size: 15, color: Color(0xFF3A2A00)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Text(
              d.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: kanit(15, weight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final (i, (label, value)) in d.stats.indexed) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xCC15171A),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(value, style: numberStyle(16, weight: FontWeight.w900)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            label,
                            style: kanit(9.5, color: HH.muted, weight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const Spacer(),
            Text(
              'วิ่งแข่งกับเงาตัวเอง · Hunter Health × GO HUNTER',
              textAlign: TextAlign.center,
              style: kanit(9.5, color: HH.muted, weight: FontWeight.w500),
            ),
          ],
        ),
      ),
    ),
  );
}

class _NoRoute extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: const Color(0xFF12171B), borderRadius: BorderRadius.circular(16)),
    alignment: Alignment.center,
    child: const Icon(Icons.directions_run_rounded, size: 72, color: HH.green),
  );
}

/// วาดลายเส้นเส้นทางอย่างเดียว (ไม่มีแผนที่) — เรืองแสง + เส้นหลัก + จุดเริ่ม/จบ
class RouteLinePainter extends CustomPainter {
  RouteLinePainter(this.pts);
  final List<RoutePt> pts;

  @override
  void paint(Canvas canvas, Size size) {
    if (pts.length < 2) return;
    var minLat = pts.first.lat, maxLat = minLat, minLon = pts.first.lon, maxLon = minLon;
    for (final p in pts) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLon = math.min(minLon, p.lon);
      maxLon = math.max(maxLon, p.lon);
    }
    final kx = math.cos(((minLat + maxLat) / 2) * math.pi / 180);
    final w = math.max((maxLon - minLon) * kx, 1e-9), h = math.max(maxLat - minLat, 1e-9);
    const pad = 22.0;
    final scale = math.min((size.width - pad * 2) / w, (size.height - pad * 2) / h);
    final ox = (size.width - w * scale) / 2, oy = (size.height - h * scale) / 2;
    Offset at(RoutePt p) => Offset(ox + (p.lon - minLon) * kx * scale, oy + (maxLat - p.lat) * scale);
    final path = Path()..moveTo(at(pts.first).dx, at(pts.first).dy);
    for (final p in pts.skip(1)) {
      path.lineTo(at(p).dx, at(p).dy);
    }
    Paint line(double width, Color c, {double blur = 0}) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = c
      ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;
    canvas
      ..drawPath(path, line(14, RouteMap.lineColor.withValues(alpha: 0.4), blur: 6))
      ..drawPath(path, line(9, const Color(0xE6000000)))
      ..drawPath(path, line(5.5, RouteMap.lineColor));
    canvas
      ..drawCircle(at(pts.first), 7, Paint()..color = HH.gold)
      ..drawCircle(at(pts.last), 7, Paint()..color = Colors.white)
      ..drawCircle(at(pts.last), 4, Paint()..color = const Color(0xFF0B0C0E));
  }

  @override
  bool shouldRepaint(RouteLinePainter old) => old.pts != pts;
}

/// หน้าตัวอย่างก่อนแชร์: เลือกแสดง/ซ่อนแผนที่ → แชร์เป็นรูป (Facebook, LINE, ฯลฯ)
Future<void> showShareCard(BuildContext context, ShareCardData d) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: HH.card,
  showDragHandle: true,
  builder: (_) => _ShareSheet(d: d),
);

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.d});
  final ShareCardData d;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final _key = GlobalKey();
  // เส้นทางสั้น (ตัดต้น-ท้ายไม่ได้) → เริ่มแบบไม่แสดงแผนที่ เพื่อไม่เผยตำแหน่ง
  late bool _map = widget.d.trimmed;
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      // รอให้ภาพแผนที่โหลดเสร็จ/วาดเฟรมล่าสุดก่อนถ่าย
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final boundary = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await boundary.toImage(pixelRatio: 3);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      if (png == null) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(png.buffer.asUint8List(), mimeType: 'image/png', name: 'hunter_run.png')],
          fileNameOverrides: const ['hunter_run.png'],
          text: widget.d.caption,
        ),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('แชร์ไม่สำเร็จ: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('แชร์ลง Facebook / LINE', style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.55),
                child: FittedBox(
                  child: RepaintBoundary(
                    key: _key,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: ShareCard(d: d, showMap: _map),
                    ),
                  ),
                ),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _map,
              onChanged: d.points.length < 2 ? null : (v) => setState(() => _map = v),
              title: const Text('แสดงแผนที่จริงใต้ลายเส้น'),
              subtitle: Text(
                d.trimmed
                    ? 'ตัด 200 ม. แรกและท้ายออกแล้ว ไม่ให้รู้ตำแหน่งบ้าน'
                    : 'เส้นทางสั้น ตัดต้น-ท้ายไม่ได้ — แนะนำให้ปิดแผนที่',
                style: context.text.bodySmall?.copyWith(color: d.trimmed ? HH.muted : HH.amber),
              ),
            ),
            const SizedBox(height: 6),
            GameButton(
              label: _busy ? 'กำลังสร้างรูป…' : 'แชร์รูปนี้',
              leading: const Icon(Icons.ios_share_rounded),
              onPressed: _busy ? null : _share,
            ),
            const SizedBox(height: 6),
            Text(
              'เลือก Facebook ในหน้าถัดไป · รูปไม่มีข้อมูลหัวใจรายนาที และไม่บอกจุดเริ่มต้นจริง',
              textAlign: TextAlign.center,
              style: context.text.labelSmall?.copyWith(color: HH.muted),
            ),
          ],
        ),
      ),
    );
  }
}
