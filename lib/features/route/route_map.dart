import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../data/route/route_models.dart';
import '../../data/workout/workout_models.dart';

/// แผนที่ OpenStreetMap พร้อมเส้นทาง/เส้นที่วิ่ง/ตำแหน่งเรา/เงา (ADR-006)
///
/// - เส้นทาง [route] = แดง (ระหว่างวิ่งเป็นฟ้า), เส้นที่วิ่งจริง [track] = แดง (แยกช่วงตาม segment ไม่ลากข้ามช่องว่าง)
/// - [follow] = กล้องตามตำแหน่งเรา (ระหว่างวิ่ง) · ไม่ตั้ง = พอดีกับเส้นทางทั้งหมด
class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    this.route = const [],
    this.track = const [],
    this.me,
    this.ghost,
    this.ghostLabel,
    this.follow = false,
    this.height = 220,
    this.interactive = true,
    this.controls,
    this.onExpand,
    this.light,
    this.marks = const [],
  });

  final List<RoutePt> route;
  final List<TrackPoint> track;
  final (double, double)? me;
  final (double, double)? ghost;
  final String? ghostLabel;
  final bool follow;

  /// null = ขยายเต็มพื้นที่ที่ได้ (ใช้ในหน้าเต็มจอ)
  final double? height;
  final bool interactive;

  /// ปุ่มซูม +/−, กลับมาดูทั้งเส้น, มาตราส่วน (ค่าเริ่มต้น = ตาม [interactive])
  final bool? controls;

  /// มีค่า = แสดงปุ่มขยายเต็มจอ
  final VoidCallback? onExpand;

  /// true = แผนที่สีปกติ (อ่านชื่อถนนง่ายกว่า) · false = โทนมืด · null = ตามพื้นที่ (เนื้อหาขาว = สีปกติ)
  final bool? light;

  /// จุดเช็คอิน (lat, lon, ป้าย) เช่น CP1–CP3 ของงานวิ่ง
  final List<(double, double, String)> marks;

  /// ภาพแผนที่ OSM ละเอียดสุดที่ระดับ 19 (เห็นชื่อซอย/ถนนเล็ก) — ซูมเกินได้อีก 1 ระดับแบบขยายภาพ
  static const nativeMaxZoom = 19;
  static const maxZoom = 20.0;

  /// สีลายเส้นที่วิ่ง/ปั่น (แดงสด เห็นชัดทั้งแผนที่มืดและสีปกติ)
  static const lineColor = Color(0xFFFF3B3B);

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  final _ctl = MapController();
  bool _ready = false;
  int _zoom = 0;

  void _zoomBy(double dz) {
    if (!_ready) return;
    final cam = _ctl.camera;
    _ctl.move(cam.center, (cam.zoom + dz).clamp(3.0, RouteMap.maxZoom));
  }

  void _fitAll() {
    final all = _all;
    if (!_ready || all.isEmpty) return;
    if (all.length == 1) {
      _ctl.move(all.first, 17);
    } else {
      _ctl.fitCamera(CameraFit.coordinates(coordinates: all, padding: const EdgeInsets.all(28), maxZoom: 18));
    }
  }

  void _onMove(MapCamera cam, bool _) {
    final z = cam.zoom.round();
    if (z != _zoom && mounted) setState(() => _zoom = z);
  }

  @override
  void didUpdateWidget(RouteMap old) {
    super.didUpdateWidget(old);
    final me = widget.me;
    if (widget.follow && _ready && me != null && me != old.me) {
      _ctl.move(LatLng(me.$1, me.$2), _ctl.camera.zoom);
    }
  }

  List<LatLng> get _all => [
    for (final p in widget.route) LatLng(p.lat, p.lon),
    for (final p in widget.track) LatLng(p.lat, p.lon),
    if (widget.me != null) LatLng(widget.me!.$1, widget.me!.$2),
  ];

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final segments = <List<LatLng>>[];
    int? lastSeg;
    for (final p in widget.track) {
      if (p.segment != lastSeg) {
        segments.add([]);
        lastSeg = p.segment;
      }
      segments.last.add(LatLng(p.lat, p.lon));
    }
    final me = widget.me, ghost = widget.ghost;
    final routeLL = [for (final p in widget.route) LatLng(p.lat, p.lon)];
    final routeColor = widget.track.isEmpty ? RouteMap.lineColor : context.hh.cyan;
    final MapOptions options;
    void onReady() {
      _ready = true;
      final z = _ctl.camera.zoom.round();
      if (z != _zoom && mounted) setState(() => _zoom = z);
    }

    final interaction = InteractionOptions(
      flags: widget.interactive ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none,
    );
    if (widget.follow && me != null) {
      options = MapOptions(
        initialCenter: LatLng(me.$1, me.$2),
        initialZoom: 16.5,
        minZoom: 3,
        maxZoom: RouteMap.maxZoom,
        onMapReady: onReady,
        onPositionChanged: _onMove,
        interactionOptions: interaction,
      );
    } else if (all.length >= 2) {
      options = MapOptions(
        initialCameraFit: CameraFit.coordinates(coordinates: all, padding: const EdgeInsets.all(28), maxZoom: 18),
        minZoom: 3,
        maxZoom: RouteMap.maxZoom,
        onMapReady: onReady,
        onPositionChanged: _onMove,
        interactionOptions: interaction,
      );
    } else {
      options = MapOptions(
        initialCenter: all.isEmpty ? const LatLng(13.7563, 100.5018) : all.first,
        initialZoom: all.isEmpty ? 11 : 16,
        minZoom: 3,
        maxZoom: RouteMap.maxZoom,
        onMapReady: onReady,
        onPositionChanged: _onMove,
        interactionOptions: interaction,
      );
    }
    final controls = widget.controls ?? widget.interactive;
    final light = widget.light ?? !context.hh.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: widget.height ?? double.infinity,
        child: FlutterMap(
          mapController: _ctl,
          options: options,
          children: [
            // ภาพแผนที่จาก OSM — ใช้น้อยระหว่างต้นแบบ ระบุ user agent ตาม tile usage policy
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.huntergear.hunter_gear',
              maxNativeZoom: RouteMap.nativeMaxZoom,
              maxZoom: RouteMap.maxZoom,
              tileBuilder: light ? null : _darken,
            ),
            // ลายเส้นสว่างชัดบนแผนที่มืด: เรืองแสงด้านล่าง + เส้นหลักมีขอบดำ
            //  - เส้นทางเป้าหมาย: แดง (ดูเส้นทางอย่างเดียว) / ฟ้า (ระหว่างวิ่ง ให้ต่างจากเส้นที่วิ่งจริง)
            //  - เส้นที่วิ่งจริง: แดงสด
            PolylineLayer(
              polylines: [
                if (widget.route.length >= 2) ...[
                  Polyline(points: routeLL, strokeWidth: 16, color: routeColor.withValues(alpha: 0.22)),
                  Polyline(
                    points: routeLL,
                    strokeWidth: 6,
                    color: routeColor.withValues(alpha: widget.track.isEmpty ? 1 : 0.75),
                    borderStrokeWidth: 2.5,
                    borderColor: const Color(0xE6000000),
                  ),
                ],
                for (final s in segments)
                  if (s.length >= 2) ...[
                    Polyline(points: s, strokeWidth: 16, color: RouteMap.lineColor.withValues(alpha: 0.28)),
                    Polyline(
                      points: s,
                      strokeWidth: 6,
                      color: RouteMap.lineColor,
                      borderStrokeWidth: 2.5,
                      borderColor: const Color(0xE6000000),
                    ),
                  ],
              ],
            ),
            MarkerLayer(
              markers: [
                if (widget.route.isNotEmpty)
                  Marker(
                    point: LatLng(widget.route.first.lat, widget.route.first.lon),
                    width: 22,
                    height: 22,
                    child: const _Dot(color: HH.gold, size: 16, border: 3),
                  ),
                if (widget.route.length > 1 &&
                    haversineM(
                          widget.route.first.lat,
                          widget.route.first.lon,
                          widget.route.last.lat,
                          widget.route.last.lon,
                        ) >
                        60)
                  Marker(
                    point: LatLng(widget.route.last.lat, widget.route.last.lon),
                    width: 28,
                    height: 28,
                    child: const Icon(Icons.sports_score_rounded, color: HH.gold, size: 26),
                  ),
                for (final (lat, lon, label) in widget.marks)
                  Marker(
                    point: LatLng(lat, lon),
                    width: 40,
                    height: 24,
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: HH.gold,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF0B0C0E), width: 2),
                      ),
                      child: Text(label, style: kanit(11, color: const Color(0xFF3A2A00), weight: FontWeight.w800)),
                    ),
                  ),
                if (ghost != null)
                  Marker(
                    point: LatLng(ghost.$1, ghost.$2),
                    width: 80,
                    height: 44,
                    child: Column(
                      children: [
                        Text(
                          widget.ghostLabel ?? 'เงา',
                          style: kanit(10, color: const Color(0xFFC9C1FF), weight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const _Dot(color: Color(0x889D8FFF), size: 18, border: 2, borderColor: Color(0xFF9D8FFF)),
                      ],
                    ),
                  ),
                if (me != null)
                  Marker(
                    point: LatLng(me.$1, me.$2),
                    width: 24,
                    height: 24,
                    child: const _Dot(color: HH.green, size: 18, border: 3),
                  ),
              ],
            ),
            if (controls)
              Scalebar(
                alignment: Alignment.bottomLeft,
                padding: const EdgeInsets.fromLTRB(12, 0, 0, 22),
                textStyle: kanit(11, color: light ? Colors.black : Colors.white, weight: FontWeight.w600),
                lineColor: light ? Colors.black : Colors.white,
              ),
            SimpleAttributionLayer.singleLink(
              text: '© OpenStreetMap contributors',
              textStyle: const TextStyle(fontSize: 10),
            ),
            if (controls || widget.onExpand != null)
              Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.onExpand != null)
                        _MapBtn(icon: Icons.open_in_full_rounded, tip: 'ขยายเต็มจอ', onTap: widget.onExpand!),
                      if (controls) ...[
                        _MapBtn(icon: Icons.add_rounded, tip: 'ซูมเข้า', onTap: () => _zoomBy(1)),
                        _MapBtn(icon: Icons.remove_rounded, tip: 'ซูมออก', onTap: () => _zoomBy(-1)),
                        if (!widget.follow && _all.isNotEmpty)
                          _MapBtn(icon: Icons.fit_screen_rounded, tip: 'ดูทั้งเส้น', onTap: _fitAll),
                        if (_zoom > 0)
                          Container(
                            margin: const EdgeInsets.only(top: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xCC0B0C0E),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _zoom >= RouteMap.nativeMaxZoom ? 'ซูมสุด' : 'ซูม $_zoom',
                              style: kanit(
                                10,
                                color: _zoom >= RouteMap.nativeMaxZoom ? context.hh.gold : context.hh.soft,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// แผนที่โทนมืดให้เข้ากับธีมแอป (กลับสี + ลดความสว่าง)
  static Widget _darken(BuildContext context, Widget tile, TileImage _) => ColorFiltered(
    colorFilter: const ColorFilter.matrix([
      -0.55, -0.1, -0.1, 0, 200, //
      -0.1, -0.55, -0.1, 0, 205,
      -0.1, -0.1, -0.5, 0, 210,
      0, 0, 0, 1, 0,
    ]),
    child: tile,
  );
}

class _MapBtn extends StatelessWidget {
  const _MapBtn({required this.icon, required this.tip, required this.onTap});
  final IconData icon;
  final String tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Tooltip(
      message: tip,
      child: Material(
        color: const Color(0xE60B0C0E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: context.hh.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, color: context.hh.fg, size: 24)),
        ),
      ),
    ),
  );
}

/// แผนที่เต็มจอ: ซูมดูถนนได้ละเอียด สลับแผนที่สีปกติ/มืด
class RouteMapScreen extends StatefulWidget {
  const RouteMapScreen({super.key, required this.title, this.subtitle, this.route = const [], this.track = const []});
  final String title;
  final String? subtitle;
  final List<RoutePt> route;
  final List<TrackPoint> track;

  static Future<void> open(
    BuildContext context, {
    required String title,
    String? subtitle,
    List<RoutePt> route = const [],
    List<TrackPoint> track = const [],
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => RouteMapScreen(title: title, subtitle: subtitle, route: route, track: track),
    ),
  );

  @override
  State<RouteMapScreen> createState() => _RouteMapScreenState();
}

class _RouteMapScreenState extends State<RouteMapScreen> {
  bool _light = true; // เต็มจอ = ดูถนน → เริ่มด้วยสีปกติ อ่านชื่อถนนง่าย

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.hh.bg,
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.chevron_left_rounded, size: 30),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: kanit(17)),
                      if (widget.subtitle != null)
                        Text(
                          widget.subtitle!,
                          style: kanit(12, color: context.hh.muted, weight: FontWeight.w500),
                        ),
                    ],
                  ),
                ),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: true, label: Text('สีปกติ'), icon: Icon(Icons.light_mode_rounded, size: 16)),
                    ButtonSegment(value: false, label: Text('มืด'), icon: Icon(Icons.dark_mode_rounded, size: 16)),
                  ],
                  selected: {_light},
                  onSelectionChanged: (v) => setState(() => _light = v.first),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: RouteMap(route: widget.route, track: widget.track, height: null, light: _light),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text(
              'สองนิ้วถ่าง/แตะสองครั้ง = ซูมเข้า · ซูมระดับ 16 ขึ้นไปเห็นชื่อถนน · ระดับ 19 เห็นซอย',
              textAlign: TextAlign.center,
              style: kanit(11, color: context.hh.muted, weight: FontWeight.w500),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Dot extends StatelessWidget {
  const _Dot({
    required this.color,
    required this.size,
    required this.border,
    this.borderColor = const Color(0xFF0B0C0E),
  });
  final Color color, borderColor;
  final double size, border;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: border),
      ),
    ),
  );
}
