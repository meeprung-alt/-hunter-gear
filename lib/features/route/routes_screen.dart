import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/game/game_fx.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/route/route_logic.dart';
import '../../data/route/route_models.dart';
import '../../data/workout/workout_logic.dart';
import '../../data/workout/workout_models.dart';
import '../../providers.dart';
import '../health/health_common.dart';
import '../record/record_controller.dart';
import '../record/record_screen.dart';
import 'route_map.dart';
import 'share_card.dart';

/// เส้นทางของฉัน: เส้นทางที่บันทึกไว้ + เส้นทางที่เพื่อนท้ามา → วิ่งแข่งกับเงา / ท้าเพื่อน (เฟส A, ADR-006)
class RoutesScreen extends ConsumerWidget {
  const RoutesScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: GradientBackground(child: RoutesScreen())),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routes = ref.watch(routesProvider);
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 40),
            children: [
              ScreenHeader(
                title: 'เส้นทางของฉัน',
                subtitle: 'วิ่งแข่งกับเงา · ท้าเพื่อน',
                leading: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.chevron_left_rounded, size: 28),
                ),
              ),
              ...routes.when(
                loading: () => [const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))],
                error: (e, _) => [Text('โหลดเส้นทางไม่สำเร็จ: $e')],
                data: (list) => [
                  if (list.isEmpty) const _Empty(),
                  for (final (i, r) in list.indexed)
                    _RouteCard(r: r).animate(delay: (i * 60).ms).fadeIn(duration: 300.ms).slideY(begin: 0.05, end: 0),
                ],
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: () => _createFromWorkout(context, ref),
                icon: const Icon(Icons.add_road_rounded),
                label: const Text('สร้างเส้นทางจากกิจกรรมที่วิ่งแล้ว'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: () => _import(context, ref),
                icon: const Icon(Icons.file_open_rounded),
                label: const Text('นำเข้าเส้นทางจากเพื่อน (.gpx)'),
              ),
              const SizedBox(height: 12),
              Text(
                'เส้นทางเก็บในเครื่องนี้เท่านั้น · เวลาแชร์ ระบบตัด 200 ม. แรกและท้ายออก ไม่ให้รู้ตำแหน่งบ้าน '
                'และไม่ส่งหัวใจ/ข้อมูลสุขภาพ · สถิติเป็นของส่วนตัว ยังไม่ใช้แข่งในลีก',
                textAlign: TextAlign.center,
                style: context.text.labelSmall?.copyWith(color: context.hh.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => GlassCard(
    child: Column(
      children: [
        Icon(Icons.route_rounded, size: 44, color: context.hh.green),
        const SizedBox(height: 8),
        Text('ยังไม่มีเส้นทาง', style: context.text.titleMedium),
        const SizedBox(height: 6),
        Text(
          'ออกไปเดิน/วิ่งกลางแจ้งด้วยปุ่ม "เริ่มภารกิจ" ก่อน แล้วกลับมากด "สร้างเส้นทางจากกิจกรรม" '
          'หรือนำเข้าไฟล์ที่เพื่อนส่งมาท้า',
          textAlign: TextAlign.center,
          style: context.text.bodySmall?.copyWith(color: context.hh.soft),
        ),
      ],
    ),
  );
}

class _RouteCard extends ConsumerWidget {
  const _RouteCard({required this.r});
  final RouteDef r;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = r.ghost;
    final friendGhost = g != null && g.name != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          color: context.hh.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: r.fromFriend ? context.hh.gold.withValues(alpha: 0.6) : context.hh.line),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RouteMap(
              route: r.points,
              height: 170,
              interactive: false,
              onExpand: () => RouteMapScreen.open(
                context,
                title: r.name,
                subtitle: '${r.sport.label} · ${(r.distanceM / 1000).toStringAsFixed(2)} กม.',
                route: r.points,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(sportIcon(r.sport), color: context.hh.soft, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(r.name, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ),
                PopupMenuButton<String>(
                  icon: Icon(Icons.more_vert_rounded, color: context.hh.muted),
                  onSelected: (v) => v == 'rename' ? _rename(context, ref, r) : _delete(context, ref, r),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'rename', child: Text('เปลี่ยนชื่อ')),
                    PopupMenuItem(value: 'delete', child: Text('ลบเส้นทาง')),
                  ],
                ),
              ],
            ),
            if (r.fromFriend)
              Text(
                '${r.fromName} ท้าคุณ!',
                style: context.text.bodySmall?.copyWith(color: context.hh.gold, fontWeight: FontWeight.w700),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _Cell(
                    value: (r.distanceM / 1000).toStringAsFixed(2),
                    label: 'กม.${r.isLoop ? ' · วนรอบ' : ''}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _Cell(
                    value: g == null ? '—' : fmtClock(g.totalS),
                    label: g == null ? 'ยังไม่มีเงา' : 'เงา: ${g.label}',
                    color: friendGhost ? (context.hh.dark ? const Color(0xFFC9C1FF) : const Color(0xFF6A5AE0)) : context.hh.gold,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _Cell(
                    value: r.myBestS == null ? '—' : fmtClock(r.myBestS!),
                    label: 'สถิติคุณ · ${r.attempts} ครั้ง',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            GameButton(
              label: g == null ? 'วิ่งเส้นทางนี้' : 'วิ่งเส้นทางนี้ · แข่งกับเงา',
              leading: const Icon(Icons.flag_rounded),
              onPressed: () => _run(context, ref, r),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      foregroundColor: context.hh.gold,
                      side: BorderSide(color: context.hh.gold),
                    ),
                    onPressed: () => _share(context, ref, r),
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const Text('ท้าเพื่อน'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      foregroundColor: context.hh.dark ? const Color(0xFF7FA7FF) : const Color(0xFF1877F2),
                      side: BorderSide(color: context.hh.dark ? const Color(0xFF7FA7FF) : const Color(0xFF1877F2)),
                    ),
                    onPressed: () => showShareCard(context, ShareCardData.fromRoute(r)),
                    icon: const Icon(Icons.ios_share_rounded, size: 18),
                    label: const Text('แชร์ลง Facebook', overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
            ),
            if (r.fromFriend && r.myBestS != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                onPressed: () => _sendResult(r),
                icon: const Icon(Icons.send_rounded, size: 18),
                label: Text('ส่งผลให้ ${r.fromName}', overflow: TextOverflow.ellipsis),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.value, required this.label, this.color});
  final String value, label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
    decoration: BoxDecoration(color: context.hh.card2, borderRadius: BorderRadius.circular(12)),
    child: Column(
      children: [
        Text(
          value,
          style: numberStyle(20, color: color ?? context.hh.fg, weight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.labelSmall?.copyWith(color: context.hh.muted),
        ),
      ],
    ),
  );
}

// ================================================================== actions

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

Future<void> _run(BuildContext context, WidgetRef ref, RouteDef r) async {
  final rec = ref.read(recordProvider);
  if (rec.busy) {
    _snack(context, 'มีกิจกรรมที่กำลังบันทึกอยู่ — จบกิจกรรมนั้นก่อน');
    await RecordScreen.open(context);
    return;
  }
  if (!r.sport.usesGps) {
    _snack(context, 'เส้นทางต้องใช้ GPS');
    return;
  }
  ref.read(recordProvider.notifier).followRoute(r);
  await RecordScreen.open(context);
}

/// ชื่อผู้ท้า: ชื่อในโปรไฟล์ หรือ "เพื่อน Hunter"
String _myName(WidgetRef ref) {
  final n = ref.read(profileProvider).name.trim();
  return n.isEmpty ? 'เพื่อน Hunter' : n;
}

Future<void> _share(BuildContext context, WidgetRef ref, RouteDef r) async {
  // แชร์เงาของเราเท่านั้น (เงาเพื่อนไม่ส่งต่อ)
  final mine = r.ghost?.name == null ? r.ghost : null;
  if (r.distanceM < 600) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('เส้นทางสั้นกว่า 600 ม.'),
        content: const Text(
          'ตัดช่วงต้น/ท้ายเพื่อซ่อนตำแหน่งบ้านไม่ได้ — จุดเริ่มและจุดจบจริงจะถูกส่งไปด้วย แชร์ต่อไหม?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('แชร์')),
        ],
      ),
    );
    if (ok != true) return;
  }
  final (pts, ghost) = trimForShare(r.points, mine);
  final from = _myName(ref);
  final xml = toGpx(name: r.name, pts: pts, ghost: ghost, from: from, sport: r.sport);
  final km = (pts.last.d / 1000).toStringAsFixed(2);
  final safe = r.name.replaceAll(RegExp(r'[^\w฀-๿-]+'), '_');
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(utf8.encode(xml), mimeType: 'application/gpx+xml', name: '$safe.gpx')],
      fileNameOverrides: ['$safe.gpx'],
      text:
          '$from ท้าคุณวิ่ง "${r.name}" $km กม.'
          '${ghost == null ? '' : ' เวลาที่ต้องเอาชนะ ${fmtClock(ghost.totalS)}'}'
          ' — เปิดแอป Hunter Health › เส้นทาง › นำเข้าเส้นทางจากเพื่อน แล้วเลือกไฟล์นี้',
    ),
  );
}

Future<void> _sendResult(RouteDef r) async {
  final g = r.ghost;
  final me = r.myBestS!;
  final friendTime = g != null && g.name != null ? g.totalS : null;
  final verdict = friendTime == null || me < friendTime ? 'ชนะเงาของคุณแล้ว!' : 'ยังช้ากว่าคุณอยู่ เดี๋ยวมาใหม่!';
  await SharePlus.instance.share(ShareParams(text: 'วิ่ง "${r.name}" ได้ ${fmtClock(me)} $verdict 🏃 (Hunter Health)'));
}

Future<void> _rename(BuildContext context, WidgetRef ref, RouteDef r) async {
  final name = await _askName(context, r.name);
  if (name == null) return;
  final store = await ref.read(workoutStoreProvider.future);
  await store.saveRoute(r.copyWith(name: name));
  ref.invalidate(routesProvider);
}

Future<void> _delete(BuildContext context, WidgetRef ref, RouteDef r) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('ลบ "${r.name}"?'),
      content: const Text('กิจกรรมที่เคยวิ่งไว้ยังอยู่ ลบเฉพาะเส้นทางและเงา'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ลบ')),
      ],
    ),
  );
  if (ok != true) return;
  final store = await ref.read(workoutStoreProvider.future);
  await store.deleteRoute(r.id);
  ref.invalidate(routesProvider);
}

Future<String?> _askName(BuildContext context, String initial) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('ชื่อเส้นทาง'),
      content: TextField(controller: c, autofocus: true, maxLength: 40),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, c.text.trim().isEmpty ? initial : c.text.trim()),
          child: const Text('บันทึก'),
        ),
      ],
    ),
  );
}

/// เลือกกิจกรรม GPS ที่บันทึกไว้ → ทำเป็นเส้นทาง (เงาแรก = รอบนั้น)
Future<void> _createFromWorkout(BuildContext context, WidgetRef ref) async {
  final all = await ref.read(workoutsProvider.future);
  final usable = all.where((w) => w.track.length >= 10 && (w.distanceM ?? 0) >= 200).toList();
  if (!context.mounted) return;
  if (usable.isEmpty) {
    _snack(context, 'ยังไม่มีกิจกรรมที่มีเส้นทาง GPS (ต้องยาวอย่างน้อย 200 ม.) — ออกไปเดิน/วิ่งกลางแจ้งก่อน');
    return;
  }
  final w = await showModalBottomSheet<Workout>(
    context: context,
    backgroundColor: context.hh.card,
    showDragHandle: true,
    builder: (ctx) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
      children: [
        Text('เลือกกิจกรรม', style: ctx.text.titleMedium),
        const SizedBox(height: 8),
        for (final w in usable)
          ListTile(
            leading: Icon(sportIcon(w.sport), color: context.hh.green),
            title: Text(w.displayTitle),
            subtitle: Text(
              '${thaiShortDate(w.startedAt.toLocal())} · ${fmtKm(w.distanceM)} กม. · ${fmtDuration(w.movingS)}',
            ),
            onTap: () => Navigator.pop(ctx, w),
          ),
      ],
    ),
  );
  if (w == null || !context.mounted) return;
  await saveWorkoutAsRoute(context, ref, w);
}

/// ทำกิจกรรมที่มี GPS เป็นเส้นทาง (เงาแรก = รอบนั้น)
Future<void> saveWorkoutAsRoute(BuildContext context, WidgetRef ref, Workout w) async {
  final name = await _askName(context, w.title.isNotEmpty ? w.title : 'เส้นทาง${w.sport.label}');
  if (name == null) return;
  final (pts, ghost) = routeFromTrack(w.track);
  final r = RouteDef(
    id: 'r-${DateTime.now().millisecondsSinceEpoch}',
    name: name,
    sport: w.sport,
    points: pts,
    createdAt: DateTime.now().toUtc(),
    ghost: ghost,
    myBestS: ghost.totalS,
    attempts: 1,
  );
  final store = await ref.read(workoutStoreProvider.future);
  await store.saveRoute(r);
  ref.invalidate(routesProvider);
  GameFx.hit(HH.green, strength: 0.6);
  GameFx.toast(
    'สร้างเส้นทางแล้ว!',
    subtitle: '$name · ${(r.distanceM / 1000).toStringAsFixed(2)} กม.',
    icon: Icons.add_road_rounded,
  );
}

/// นำเข้า .gpx ที่เพื่อนส่งมา (หรือจากแอปวิ่งอื่น)
Future<void> _import(BuildContext context, WidgetRef ref) async {
  final files = await FilePicker.pickFiles(dialogTitle: 'เลือกไฟล์เส้นทาง (.gpx)');
  if (files.isEmpty) return;
  final bytes = await files.first.readAsBytes();
  final g = parseGpx(utf8.decode(bytes, allowMalformed: true));
  if (!context.mounted) return;
  if (g == null) {
    _snack(context, 'ไฟล์นี้ไม่ใช่เส้นทาง .gpx ที่อ่านได้');
    return;
  }
  final r = routeFromGpx(g, id: 'r-${DateTime.now().millisecondsSinceEpoch}');
  final store = await ref.read(workoutStoreProvider.future);
  await store.saveRoute(r);
  ref.invalidate(routesProvider);
  GameFx.hit(HH.gold, strength: 0.8);
  GameFx.toast(
    '${r.fromName} ท้าคุณ!',
    subtitle:
        '${r.name} · ${(r.distanceM / 1000).toStringAsFixed(2)} กม.'
        '${r.ghost == null ? '' : ' · ต้องเร็วกว่า ${fmtClock(r.ghost!.totalS)}'}',
    color: HH.gold,
    icon: Icons.emoji_events_rounded,
  );
}
