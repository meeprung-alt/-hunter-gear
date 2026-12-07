import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/game/game_fx.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/event/event_logic.dart';
import '../../data/event/event_models.dart';
import '../../data/route/route_models.dart';
import '../../data/workout/workout_models.dart';
import '../league/league_screen.dart';
import '../record/record_controller.dart';
import '../record/record_screen.dart';
import '../route/route_map.dart';
import 'event_controller.dart';
import 'event_result_screen.dart';

/// ป้ายบอกว่าเป็นข้อมูลจำลอง (อันดับ / จำนวนนักวิ่ง / งาน) จนกว่าระบบงานวิ่งจริงจะเปิด
class EventDemoBanner extends StatelessWidget {
  const EventDemoBanner({super.key, this.text = 'ข้อมูลจำลอง · รอเปิดระบบงานวิ่งจริง'});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: context.hh.amber.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: context.hh.amber.withValues(alpha: 0.6)),
    ),
    child: Row(
      children: [
        Icon(Icons.science_outlined, color: context.hh.amber, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: context.text.bodyMedium?.copyWith(color: context.hh.amber, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

IconData eventIcon(EventKind k) => switch (k) {
  EventKind.virtual => Icons.public_rounded,
  EventKind.city => Icons.location_city_rounded,
  EventKind.huntRace => Icons.fitness_center_rounded,
  EventKind.race => Icons.emoji_events_rounded,
};

/// ลายบนเหรียญประจำจังหวัด
IconData motifIcon(String? m) => switch (m) {
  'elephant' => Icons.pets_rounded,
  'oldtown' => Icons.account_balance_rounded,
  'dugong' => Icons.water_rounded,
  'cliff' => Icons.landscape_rounded,
  'stupa' => Icons.temple_buddhist_rounded,
  _ => Icons.emoji_events_rounded,
};

/// สีของงาน (สีประจำจังหวัด หรือสีตามประเภท)
Color eventTint(BuildContext context, RunEvent e) =>
    e.colorValue != null ? Color(e.colorValue!) : eventColor(context, e.kind);

/// สีระยะตามโปสเตอร์: 21.1 แดง · 10 น้ำเงิน · 5 เขียว
Color distanceColor(double m) => m > 15000 ? const Color(0xFFD92B2B) : (m > 7000 ? const Color(0xFF1F5FD1) : const Color(0xFF2E9A3E));

const _thMonths = ['ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'];
String thDate(DateTime d) => '${d.day} ${_thMonths[d.month - 1]} ${d.year + 543}';

Future<void> openGoHunterWeb(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('เปิดเว็บไม่ได้ — เข้า $url ในเบราว์เซอร์')));
  }
}

/// เหรียญประจำจังหวัดของงาน (สีจังหวัด + ลาย)
Widget eventMedal(RunEvent e, {double size = 72, bool dim = false}) => e.kind == EventKind.race
    ? MedalBadge(text: '', icon: motifIcon(e.motif), ring: Color(e.colorValue ?? 0xFFB8860B), size: size, dim: dim)
    : MedalBadge(text: e.kind == EventKind.huntRace ? '4×1K' : '${e.km}K', size: size, dim: dim);

Color eventColor(BuildContext context, EventKind k) => switch (k) {
  EventKind.virtual => context.hh.cyan,
  EventKind.city => RouteMap.lineColor,
  EventKind.huntRace => context.hh.gold,
  EventKind.race => context.hh.green,
};

/// แท็บ "งานวิ่ง" — GO HUNTER Run
class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  EventKind? _filter;

  @override
  Widget build(BuildContext context) {
    final events = ref.watch(eventsProvider);
    final entries = ref.watch(eventEntriesProvider).value ?? const {};
    final results = ref.watch(eventResultsProvider).value ?? const <EventResult>[];
    final pbs = ref.watch(personalBestsProvider).value ?? const <double, int>{};
    final shown = events.where((e) => _filter == null || e.kind == _filter).toList();
    final mine = [...results]..sort((a, b) => b.finishedAt.compareTo(a.finishedAt));

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 110),
            children: [
              ScreenHeader(
                title: 'GO HUNTER Run',
                subtitle: 'งานวิ่ง · บันทึกสถิติ · แข่งกันทั้งโลก',
                trailing: IconButton(
                  tooltip: 'Go World Health League',
                  onPressed: () => LeagueScreen.open(context),
                  icon: const Icon(Icons.leaderboard_rounded),
                ),
                below: [const SizedBox(height: 4), _ChampionCard(results: results)],
              ),
              const EventDemoBanner(text: 'อันดับ / จำนวนนักวิ่ง เป็นข้อมูลจำลอง · ชำระค่าสมัครที่ gohuntergame.com'),
              const SizedBox(height: 12),
              if (_filter == null || _filter == EventKind.race) ...[
                _SeriesBanner(
                  events: events.where((e) => e.kind == EventKind.race).toList(),
                  results: results,
                  entries: entries,
                ),
                const SizedBox(height: 12),
              ],
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final k in <EventKind?>[null, ...EventKind.values]) ...[
                      ChoiceChip(
                        showCheckmark: false,
                        avatar: k == null ? null : Icon(eventIcon(k), size: 16),
                        label: Text(k?.label ?? 'ทั้งหมด'),
                        selected: _filter == k,
                        onSelected: (_) => setState(() => _filter = k),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SectionTitle('เปิดรับสมัครแล้ว'),
              for (final e in shown) ...[
                EventCard(
                  e: e,
                  entry: entries[e.id],
                  best: _best(results, e.id),
                  onTap: () => EventDetailScreen.open(context, e.id),
                ),
                const SizedBox(height: 10),
              ],
              if (mine.isNotEmpty) ...[
                const SectionTitle('ผลงานของฉัน'),
                for (final r in mine.take(5)) ...[
                  _ResultRow(r: r, e: eventById(events, r.eventId)),
                  const SizedBox(height: 8),
                ],
              ],
              SectionTitle(
                'สถิติส่วนตัว (PB)',
                trailing: Text('หาเองจากทุกการวิ่ง', style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
              ),
              _PbRow(pbs: pbs),
              const SizedBox(height: 14),
              Text(
                'อันดับโลก การสมัครจริง และการชำระเงิน ต้องมีเซิร์ฟเวอร์กลางของ GO HUNTER\n'
                'ตอนนี้ผลงานและ PB เก็บในเครื่องนี้ · ตรวจผลเบื้องต้นด้วยสายรัด + GPS',
                textAlign: TextAlign.center,
                style: context.text.labelSmall?.copyWith(color: context.hh.muted),
              ),
            ].animate(interval: 30.ms).fadeIn(duration: 280.ms).slideY(begin: 0.04, end: 0),
          ),
        ),
      ),
    );
  }

  static EventResult? _best(List<EventResult> rs, String id) {
    EventResult? b;
    for (final r in rs) {
      if (r.eventId == id && (b == null || r.timeS < b.timeS)) b = r;
    }
    return b;
  }
}

/// GO HUNTER RUN SERIES 2570 — เหรียญ 5 จังหวัด + ตารางรายการ
class _SeriesBanner extends StatelessWidget {
  const _SeriesBanner({required this.events, required this.results, required this.entries});
  final List<RunEvent> events;
  final List<EventResult> results;
  final Map<String, EventEntry> entries;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) return const SizedBox.shrink();
    final got = events.where((e) => results.any((r) => r.eventId == e.id)).length;
    return DarkZone(
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0D3A8C), Color(0xFF07163F)],
          ),
          border: Border.all(color: const Color(0xFFFFC93C), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: 'GO ', style: numberStyle(22, color: const Color(0xFFFF3B3B), weight: FontWeight.w900)),
                            TextSpan(text: 'HUNTER', style: numberStyle(22, color: Colors.white, weight: FontWeight.w900)),
                          ],
                        ),
                      ),
                      Text('RUN SERIES 2570', style: numberStyle(15, color: const Color(0xFFFFC93C), weight: FontWeight.w800)),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('วิ่งสะสมเหรียญจังหวัด', style: kanit(13, color: Colors.white, weight: FontWeight.w600)),
                    Text('สะสมแล้ว $got/${events.length}', style: numberStyle(13, color: const Color(0xFFFFC93C))),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final e in events)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => EventDetailScreen.open(context, e.id),
                      child: Column(
                        children: [
                          eventMedal(e, size: 52, dim: !results.any((r) => r.eventId == e.id)),
                          const SizedBox(height: 4),
                          FittedBox(child: Text(e.province ?? '', style: kanit(11.5, color: Colors.white, weight: FontWeight.w600))),
                          Container(
                            margin: const EdgeInsets.only(top: 3),
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(color: Color(e.colorValue ?? 0xFF444444), borderRadius: BorderRadius.circular(6)),
                            child: FittedBox(
                              child: Text(
                                entries.containsKey(e.id) ? 'สมัครแล้ว' : thDate(e.opensAt).replaceFirst(' 25', ' '),
                                style: kanit(10, color: Colors.white, weight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFE02424),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: () => EventDetailScreen.open(context, events.first.id),
                    child: const Text('สมัครได้แล้ววันนี้  ›'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: () => openGoHunterWeb(context, events.first.url ?? 'https://www.gohuntergame.com'),
                    icon: const Icon(Icons.language_rounded, size: 18),
                    label: const FittedBox(child: Text('gohuntergame.com')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// การ์ด Championship ในหัวจอมืด — อันดับเป็นข้อมูลจำลอง คะแนนรวมจากผลงานในเครื่อง
class _ChampionCard extends StatelessWidget {
  const _ChampionCard({required this.results});
  final List<EventResult> results;

  @override
  Widget build(BuildContext context) {
    var run = 0, hunt = 0;
    final seen = <String>{};
    for (final r in results) {
      // นับคะแนนครั้งที่ดีที่สุดของแต่ละงาน
      if (!seen.add(r.eventId)) continue;
      final best = results.where((x) => x.eventId == r.eventId).reduce((a, b) => a.timeS <= b.timeS ? a : b);
      final p = EventPoints.of(best);
      run += p.championship;
      hunt += p.hunt;
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.hh.gold, width: 1.5),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [const Color(0xFF2A2410), context.hh.card],
          stops: const [0, 0.6],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [Color(0xFFFFE36B), Color(0xFFB8860B)]),
            ),
            child: const Icon(Icons.emoji_events_rounded, color: Color(0xFF3A2A00), size: 34),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('HUNTER CHAMPIONSHIP', style: labelCaps(color: context.hh.gold)),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '#${formatInt(EventDemo.seasonRank)}', style: numberStyle(30, weight: FontWeight.w800)),
                      TextSpan(
                        text: '  อันดับโลก (จำลอง)',
                        style: context.text.bodySmall?.copyWith(color: context.hh.soft),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'คะแนนของฉัน ${formatInt(run + hunt)} · วิ่ง $run · Hunt $hunt · เกม รอเชื่อม',
                  style: context.text.bodySmall?.copyWith(color: context.hh.soft),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// การ์ดงานวิ่ง 1 งาน
class EventCard extends StatelessWidget {
  const EventCard({super.key, required this.e, this.entry, this.best, this.onTap});
  final RunEvent e;
  final EventEntry? entry;
  final EventResult? best;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = eventTint(context, e);
    final status = e.soon
        ? ('เร็ว ๆ นี้', context.hh.muted)
        : best != null
        ? ('เข้าเส้นชัยแล้ว · ${fmtClockS(best!.timeS)}', context.hh.green)
        : entry != null
        ? (
            'สมัครแล้ว · ${entry!.distanceM != null ? '${kmLabel(entry!.distanceM!)} กม. · ' : ''}${entry!.division.label}',
            context.hh.green,
          )
        : ('เปิดรับสมัครแล้ว', c);
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.withValues(alpha: 0.5)),
            ),
            child: e.kind == EventKind.race
                ? Center(child: eventMedal(e, size: 62))
                : e.hasRoute
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: CustomPaint(painter: _MiniRoutePainter(e.route, c)),
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(eventIcon(e.kind), color: c, size: 24),
                      Text(e.kind == EventKind.huntRace ? '4×1K' : '${e.km}K', style: numberStyle(18, color: c)),
                    ],
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text((e.series ?? e.kind.label).toUpperCase(), style: labelCaps(color: c))),
                    if (e.sample) ...[
                      const SizedBox(width: 6),
                      Text('· งานตัวอย่าง', style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
                    ],
                  ],
                ),
                Text(e.title, style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                Text(
                  e.kind == EventKind.race
                      ? '${thDate(e.opensAt)} · ${e.province} (${e.venue})'
                      : e.place,
                  style: context.text.bodySmall?.copyWith(color: context.hh.soft),
                ),
                if (e.distances.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      for (final m in e.distances) ...[
                        _Tag('${kmLabel(m)} km', distanceColor(m)),
                        const SizedBox(width: 4),
                      ],
                      if (e.packages.isNotEmpty)
                        Text(
                          ' เริ่ม ฿${formatInt(e.packages.first.priceBaht)}',
                          style: context.text.labelSmall?.copyWith(fontWeight: FontWeight.w700),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: status.$2.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        status.$1,
                        style: context.text.labelSmall?.copyWith(color: status.$2, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Spacer(),
                    if (e.runners > 0)
                      Text(
                        '${formatInt(e.runners)} คน',
                        style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                      ),
                  ],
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

/// ลายเส้นย่อของเส้นทางงาน (ไม่ต้องโหลดแผนที่)
class _MiniRoutePainter extends CustomPainter {
  _MiniRoutePainter(this.pts, this.color);
  final List<RoutePt> pts;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (pts.length < 2) return;
    var (minLat, maxLat, minLon, maxLon) = (pts.first.lat, pts.first.lat, pts.first.lon, pts.first.lon);
    for (final p in pts) {
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lon < minLon) minLon = p.lon;
      if (p.lon > maxLon) maxLon = p.lon;
    }
    const pad = 14.0;
    final w = size.width - pad * 2, h = size.height - pad * 2;
    final sx = (maxLon - minLon) == 0 ? 1.0 : w / (maxLon - minLon);
    final sy = (maxLat - minLat) == 0 ? 1.0 : h / (maxLat - minLat);
    final s = sx < sy ? sx : sy;
    final ox = pad + (w - (maxLon - minLon) * s) / 2, oy = pad + (h - (maxLat - minLat) * s) / 2;
    Offset at(RoutePt p) => Offset(ox + (p.lon - minLon) * s, oy + (maxLat - p.lat) * s);
    final path = Path()..moveTo(at(pts.first).dx, at(pts.first).dy);
    for (final p in pts.skip(1)) {
      path.lineTo(at(p).dx, at(p).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(at(pts.first), 4.5, Paint()..color = HH.gold);
  }

  @override
  bool shouldRepaint(_MiniRoutePainter old) => old.pts != pts || old.color != color;
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.r, required this.e});
  final EventResult r;
  final RunEvent? e;

  @override
  Widget build(BuildContext context) {
    final d = r.finishedAt.toLocal();
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: e == null ? null : () => EventResultScreen.open(context, r),
      child: Row(
        children: [
          e == null ? const MedalBadge(text: '★', size: 44) : eventMedal(e!.withDistance(r.distanceM), size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e?.title ?? r.eventId, style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(
                  '${d.day}/${d.month}/${d.year + 543} · ${kmLabel(r.distanceM)} กม. · ${r.division.label}'
                  '${r.verified ? ' · ตรวจผ่าน' : ' · รอตรวจ'}',
                  style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                ),
              ],
            ),
          ),
          if (r.pb) ...[_Tag('PB', context.hh.gold), const SizedBox(width: 8)],
          Text(fmtClockS(r.timeS), style: numberStyle(18)),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
    child: Text(text, style: numberStyle(11, color: Colors.white, weight: FontWeight.w800)),
  );
}

class _PbRow extends StatelessWidget {
  const _PbRow({required this.pbs});
  final Map<double, int> pbs;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, (m, label)) in pbDistances.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: Column(
              children: [
                Text(label, style: labelCaps(color: context.hh.green)),
                const SizedBox(height: 4),
                FittedBox(
                  child: Text(
                    pbs[m] == null ? '—' : fmtClockS(pbs[m]!),
                    style: numberStyle(20, color: pbs[m] == null ? context.hh.muted : null),
                  ),
                ),
                Text(
                  pbs[m] == null ? 'ยังไม่มี' : '${fmtPaceS(pbs[m]! / (m / 1000))} /กม.',
                  style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                ),
              ],
            ),
          ),
        ),
      ],
    ],
  );
}

/// เหรียญกลม (Finisher)
class MedalBadge extends StatelessWidget {
  const MedalBadge({super.key, required this.text, this.size = 72, this.dim = false, this.icon, this.ring});
  final String text;
  final double size;
  final bool dim;

  /// ลายกลางเหรียญ (แทนตัวอักษร)
  final IconData? icon;

  /// ขอบเหรียญสีประจำจังหวัด
  final Color? ring;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        colors: dim
            ? const [Color(0xFFD9DEDA), Color(0xFF9AA39D)]
            : const [Color(0xFFFFE36B), Color(0xFFB8860B)],
      ),
      border: Border.all(
        color: ring == null ? const Color(0x66FFFFFF) : (dim ? ring!.withValues(alpha: 0.35) : ring!),
        width: ring == null ? size / 24 : size / 11,
      ),
      boxShadow: dim ? null : const [BoxShadow(color: Color(0x55FFD21F), blurRadius: 14)],
    ),
    child: Padding(
      padding: EdgeInsets.all(size / 7),
      child: FittedBox(
        child: icon != null
            ? Icon(icon, color: dim ? const Color(0xFF6E7670) : const Color(0xFF4A3500))
            : Text(text, style: numberStyle(size / 3, color: const Color(0xFF3A2A00), weight: FontWeight.w800)),
      ),
    ),
  );
}

String fmtClockS(int s) {
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, ss = s % 60;
  return h > 0
      ? '$h:${m.toString().padLeft(2, '0')}:${ss.toString().padLeft(2, '0')}'
      : '$m:${ss.toString().padLeft(2, '0')}';
}

// ================================================================== รายละเอียดงาน

class EventDetailScreen extends ConsumerStatefulWidget {
  const EventDetailScreen({super.key, required this.id});
  final String id;

  static Future<void> open(BuildContext context, String id) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => Scaffold(body: GradientBackground(child: EventDetailScreen(id: id)))),
  );

  @override
  ConsumerState<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends ConsumerState<EventDetailScreen> {
  Division? _division;
  double? _distance;
  int _package = 0;
  bool _busy = false;

  Future<void> _register(RunEvent e) async {
    setState(() => _busy = true);
    final pkg = e.packages.isEmpty ? null : e.packages[_package];
    await ref
        .read(eventEntriesProvider.notifier)
        .register(
          e.id,
          _division ?? Division.open,
          distanceM: e.distances.isEmpty ? null : (_distance ?? e.distanceOptions.first),
          packagePrice: pkg?.priceBaht,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    GameFx.hit(HH.green, strength: 0.5);
    GameFx.toast(
      'สมัครแล้ว!',
      subtitle: '${e.title} · ${(_division ?? Division.open).label}',
      icon: Icons.how_to_reg_rounded,
    );
    if (pkg != null && e.url != null) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('บันทึกการสมัครในแอปแล้ว'),
          content: Text(
            '${pkg.name} ฿${formatInt(pkg.priceBaht)}\n${pkg.items.join(' + ')}\n\n'
            'ชำระค่าสมัครและกรอกที่อยู่จัดส่งที่ www.gohuntergame.com',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ไว้ทีหลัง')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ไปชำระเงิน')),
          ],
        ),
      );
      if (go == true && mounted) await openGoHunterWeb(context, e.url!);
    }
  }

  Future<void> _start(RunEvent e, EventEntry entry) async {
    final rec = ref.read(recordProvider);
    if (rec.busy) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('มีกิจกรรมที่กำลังบันทึกอยู่ — จบกิจกรรมนั้นก่อน')),
      );
      await RecordScreen.open(context);
      return;
    }
    final n = ref.read(recordProvider.notifier);
    n.cancelSetup();
    ref.read(eventRunProvider.notifier).begin(e.withDistance(entry.distanceM ?? e.distanceM), entry.division);
    if (e.hasRoute) {
      n.followRoute(e.toRoute());
    } else {
      n.choose(SportType.run);
    }
    await RecordScreen.open(context);
  }

  @override
  Widget build(BuildContext context) {
    final e = eventById(ref.watch(eventsProvider), widget.id);
    if (e == null) return const SizedBox.shrink();
    final entry = ref.watch(eventEntriesProvider).value?[e.id];
    final results = (ref.watch(eventResultsProvider).value ?? const <EventResult>[])
        .where((r) => r.eventId == e.id)
        .toList()
      ..sort((a, b) => a.timeS.compareTo(b.timeS));
    final c = eventTint(context, e);
    final now = DateTime.now();
    final open = e.openAt(now);
    final close = e.closesAt.subtract(const Duration(days: 1));
    final race = e.kind == EventKind.race;
    final dist = entry?.distanceM ?? _distance ?? e.distanceOptions.first;
    final daysLeft = DateTime(e.opensAt.year, e.opensAt.month, e.opensAt.day)
        .difference(DateTime(now.year, now.month, now.day))
        .inDays;

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 40),
            children: [
              ScreenHeader(
                title: race ? 'GO HUNTER RUN SERIES' : e.kind.label,
                subtitle: e.kind.desc,
                leading: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.chevron_left_rounded, size: 28),
                ),
                below: [
                  if (race)
                    Padding(padding: const EdgeInsets.only(bottom: 8), child: _SeriesHero(e: e))
                  else
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.title, style: kanit(24, weight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(
                            '${e.kind == EventKind.huntRace ? '4 × 1 กม. + 4 สถานี' : '${(e.distanceM / 1000).toStringAsFixed(1)} กม.'}'
                            ' · ${e.place}',
                            style: context.text.bodySmall?.copyWith(color: context.hh.soft),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            e.soon
                                ? 'เปิดเร็ว ๆ นี้'
                                : 'ส่งผลได้ ${e.opensAt.day}/${e.opensAt.month} – ${close.day}/${close.month}/${close.year + 543}'
                                      '${e.runners > 0 ? ' · สมัครแล้ว ${formatInt(e.runners)} คน (จำลอง)' : ''}',
                            style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (e.sample) ...[const EventDemoBanner(text: 'งานตัวอย่าง · ข้อมูลจำลอง'), const SizedBox(height: 12)],
              if (e.hasRoute) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: RouteMap(
                    route: e.route,
                    height: 240,
                    marks: [
                      for (final cp in e.checkpoints)
                        (pointAt(e.route, cp.atM).$1, pointAt(e.route, cp.atM).$2, cp.name),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'เส้นทางตัวอย่าง · จุดเริ่มสีทอง · CP = จุดเช็คอินตอบคำถาม',
                  style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                ),
                const SizedBox(height: 10),
              ],
              if (race)
                _RaceKit(e: e, finished: results.isNotEmpty)
              else
                GlassCard(
                  child: Row(
                    children: [
                      eventMedal(e, size: 76, dim: results.isEmpty),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.medal.toUpperCase(), style: labelCaps(color: context.hh.gold)),
                            Text('เหรียญ Finisher', style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                            Text(
                              'เหรียญดิจิทัลเข้าคอลเลกชันในเกม'
                              '${e.kind == EventKind.city ? ' + ตราประทับ Passport' : ''}'
                              '${e.priceBaht != null ? '\nเหรียญจริงส่งถึงบ้าน (แบบมีค่าสมัคร)' : ''}',
                              style: context.text.bodySmall?.copyWith(color: context.hh.soft),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              if (results.isNotEmpty) ...[
                const SectionTitle('ผลงานของฉันในงานนี้'),
                for (final r in results.take(3)) ...[
                  _ResultRow(r: r, e: e),
                  const SizedBox(height: 8),
                ],
              ],
              if (e.distances.isNotEmpty) ...[
                const SectionTitle('ระยะทางวิ่ง'),
                Row(
                  children: [
                    for (final (i, m) in e.distances.indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: _DistanceChip(
                          m: m,
                          selected: dist == m,
                          onTap: entry != null ? null : () => setState(() => _distance = m),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              if (e.packages.isNotEmpty && entry == null) ...[
                const SectionTitle('แพ็กเกจสมัคร'),
                for (final (i, p) in e.packages.indexed) ...[
                  _PackageCard(p: p, color: c, selected: _package == i, onTap: () => setState(() => _package = i)),
                  const SizedBox(height: 8),
                ],
              ],
              const SectionTitle('กติกา'),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final rule in e.rules)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.check_circle_rounded, size: 18, color: c),
                            const SizedBox(width: 8),
                            Expanded(child: Text(rule, style: context.text.bodySmall)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SectionTitle('ประเภท'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final d in Division.values)
                    ChoiceChip(
                      showCheckmark: false,
                      label: Text(d.label),
                      selected: (entry?.division ?? _division ?? Division.open) == d,
                      onSelected: entry != null || e.soon ? null : (_) => setState(() => _division = d),
                    ),
                ],
              ),
              if (entry == null && !e.soon)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'คู่ / ทีม Family: ตอนนี้นับผลรายคน — รวมทีมได้เมื่อเปิดระบบจริง',
                    style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                  ),
                ),
              const SizedBox(height: 18),
              if (e.soon)
                const GameButton(label: 'เร็ว ๆ นี้', leading: Icon(Icons.schedule_rounded))
              else if (entry == null) ...[
                if (e.packages.isNotEmpty)
                  GameButton(
                    label: _busy
                        ? 'กำลังสมัคร…'
                        : 'สมัคร ${kmLabel(dist)} กม. · ฿${formatInt(e.packages[_package].priceBaht)}',
                    leading: const Icon(Icons.how_to_reg_rounded),
                    onPressed: _busy ? null : () => _register(e),
                  )
                else ...[
                  GameButton(
                    label: _busy ? 'กำลังสมัคร…' : 'สมัครฟรี · เหรียญดิจิทัล',
                    leading: const Icon(Icons.how_to_reg_rounded),
                    onPressed: _busy ? null : () => _register(e),
                  ),
                  if (e.priceBaht != null) ...[
                    const SizedBox(height: 10),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('ยังไม่เปิดชำระเงิน — รอระบบงานวิ่งจริงของ GO HUNTER')),
                      ),
                      child: Text('฿${e.priceBaht} · รวมเหรียญจริง + เสื้อ (เร็ว ๆ นี้)'),
                    ),
                  ],
                ],
              ] else ...[
                GameButton(
                  label: open
                      ? (results.isEmpty ? 'เริ่มวิ่ง${race ? ' ${kmLabel(dist)} กม.' : 'งานนี้'}' : 'วิ่งอีกครั้ง · ทำลายสถิติ')
                      : (now.isBefore(e.opensAt) ? 'เริ่มวิ่งได้วันงาน · อีก $daysLeft วัน' : 'ปิดรับผลแล้ว'),
                  leading: const Icon(Icons.directions_run_rounded),
                  onPressed: open ? () => _start(e, entry) : null,
                ),
                if (entry.packagePrice != null && e.url != null) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    onPressed: () => openGoHunterWeb(context, e.url!),
                    icon: const Icon(Icons.language_rounded, size: 18),
                    label: Text('ชำระค่าสมัคร ฿${formatInt(entry.packagePrice!)} ที่ gohuntergame.com'),
                  ),
                ],
              ],
              if (entry != null && e.hasRoute)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'ต้องอยู่ที่จุดเริ่มของเส้นทางจึงเริ่มนับเวลา · ถึง CP แล้วเวลาหยุดระหว่างตอบ',
                    textAlign: TextAlign.center,
                    style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// หัวโปสเตอร์ของงานในซีรีส์ (สีประจำจังหวัด)
class _SeriesHero extends StatelessWidget {
  const _SeriesHero({required this.e});
  final RunEvent e;

  @override
  Widget build(BuildContext context) {
    final c = Color(e.colorValue ?? 0xFF0D3A8C);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(c, Colors.black, 0.15)!, const Color(0xFF0B2A6B)],
        ),
        border: Border.all(color: const Color(0xFFFFC93C), width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: 'GO ', style: numberStyle(18, color: const Color(0xFFFF3B3B), weight: FontWeight.w900)),
                      TextSpan(text: 'HUNTER', style: numberStyle(18, color: Colors.white, weight: FontWeight.w900)),
                    ],
                  ),
                ),
                Text(
                  e.title.toUpperCase(),
                  style: numberStyle(19, color: Colors.white, weight: FontWeight.w900),
                ),
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  color: const Color(0xFFFFC93C),
                  child: Text(
                    'GO HUNTER RUN SERIES',
                    style: numberStyle(11, color: const Color(0xFF0B2A6B), weight: FontWeight.w800),
                  ),
                ),
                Text('วิ่งสะสมเหรียญจังหวัด กับ GO HUNTER', style: kanit(13, color: Colors.white, weight: FontWeight.w500)),
                const SizedBox(height: 8),
                _InfoLine(icon: Icons.event_rounded, text: 'วันจัดการแข่งขัน ${thDate(e.opensAt)}'),
                _InfoLine(icon: Icons.place_rounded, text: 'สนามวิ่ง ${e.province} (${e.venue})'),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (final m in e.distances) ...[
                      _Tag('${kmLabel(m)} km', distanceColor(m)),
                      const SizedBox(width: 5),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          eventMedal(e, size: 92),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Row(
      children: [
        Icon(icon, size: 15, color: const Color(0xFFFFC93C)),
        const SizedBox(width: 5),
        Flexible(child: Text(text, style: kanit(12.5, color: Colors.white, weight: FontWeight.w500))),
      ],
    ),
  );
}

/// เสื้อวิ่ง + เหรียญ Finisher ประจำจังหวัด
class _RaceKit extends StatelessWidget {
  const _RaceKit({required this.e, required this.finished});
  final RunEvent e;
  final bool finished;

  @override
  Widget build(BuildContext context) {
    final c = Color(e.colorValue ?? 0xFF0D3A8C);
    Widget cell(Widget art, String th, String en) => Expanded(
      child: Column(
        children: [
          SizedBox(height: 84, child: Center(child: art)),
          const SizedBox(height: 6),
          Text(th, textAlign: TextAlign.center, style: context.text.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
          Text(en, textAlign: TextAlign.center, style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
        ],
      ),
    );
    return GlassCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cell(
            ShirtArt(color: c, size: 84),
            'เสื้อวิ่งประจำจังหวัด${e.province}',
            '(${e.provinceEn} Race Shirt)',
          ),
          cell(
            eventMedal(e, size: 78, dim: !finished),
            'เหรียญ Finisher ${e.province}',
            '(${e.provinceEn} Finisher Medal)',
          ),
        ],
      ),
    );
  }
}

class _DistanceChip extends StatelessWidget {
  const _DistanceChip({required this.m, required this.selected, this.onTap});
  final double m;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = distanceColor(m);
    return Material(
      color: selected ? c : context.hh.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: c, width: 1.5)),
          child: Text(
            '${kmLabel(m)} km',
            style: numberStyle(18, color: selected ? Colors.white : c, weight: FontWeight.w800),
          ),
        ),
      ),
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({required this.p, required this.color, required this.selected, required this.onTap});
  final EventPackage p;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  static IconData _icon(String item) => switch (item) {
    'เสื้อวิ่ง' => Icons.checkroom_rounded,
    'เหรียญ' => Icons.military_tech_rounded,
    'กระบอกน้ำ' => Icons.water_drop_rounded,
    'นาฬิกาสุขภาพ' => Icons.watch_rounded,
    _ => Icons.card_giftcard_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final accent = p.worthBaht != null ? const Color(0xFFD92B2B) : const Color(0xFF1F5FD1);
    return Material(
      color: selected ? accent.withValues(alpha: 0.08) : context.hh.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? accent : context.hh.line, width: selected ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: accent),
                  const SizedBox(width: 8),
                  Expanded(child: Text(p.name, style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w700))),
                  Text('฿${formatInt(p.priceBaht)}', style: numberStyle(22, color: accent, weight: FontWeight.w900)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final (i, it) in p.items.indexed) ...[
                    if (i > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Text('+', style: numberStyle(16, color: context.hh.muted)),
                      ),
                    Expanded(
                      child: Column(
                        children: [
                          if (it == 'เสื้อวิ่ง')
                            ShirtArt(color: color, size: 30, label: false)
                          else
                            Icon(_icon(it), size: 30, color: context.hh.fg),
                          FittedBox(child: Text(it, style: context.text.labelSmall)),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              if (p.worthBaht != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(6)),
                    child: Text(
                      'มูลค่า ${formatInt(p.worthBaht!)} บาท',
                      style: kanit(12, color: Colors.white, weight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// เสื้อวิ่งประจำจังหวัด (วาดเอง — สีจังหวัด + ตัวอักษร GO HUNTER)
class ShirtArt extends StatelessWidget {
  const ShirtArt({super.key, required this.color, this.size = 80, this.label = true});
  final Color color;
  final double size;
  final bool label;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(
      painter: _ShirtPainter(color),
      child: label
          ? Padding(
              padding: EdgeInsets.only(top: size * 0.3, left: size * 0.3, right: size * 0.3, bottom: size * 0.2),
              child: FittedBox(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('GO', style: numberStyle(14, color: const Color(0xFFFF3B3B), weight: FontWeight.w900).copyWith(height: 1)),
                    Text('HUNTER', style: numberStyle(14, color: Colors.white, weight: FontWeight.w900).copyWith(height: 1)),
                  ],
                ),
              ),
            )
          : null,
    ),
  );
}

class _ShirtPainter extends CustomPainter {
  _ShirtPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final body = Path()
      ..moveTo(w * 0.36, h * 0.08)
      ..quadraticBezierTo(w * 0.5, h * 0.2, w * 0.64, h * 0.08) // คอเสื้อ
      ..lineTo(w * 0.9, h * 0.2)
      ..lineTo(w * 1.0, h * 0.42)
      ..lineTo(w * 0.8, h * 0.5)
      ..lineTo(w * 0.78, h * 0.94)
      ..lineTo(w * 0.22, h * 0.94)
      ..lineTo(w * 0.2, h * 0.5)
      ..lineTo(w * 0.0, h * 0.42)
      ..lineTo(w * 0.1, h * 0.2)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.white, 0.18)!, Color.lerp(color, Colors.black, 0.25)!],
        ).createShader(Offset.zero & size),
    );
    // แถบสีทองพาดเฉียง
    canvas.save();
    canvas.clipPath(body);
    canvas.drawLine(
      Offset(w * 0.2, h * 0.95),
      Offset(w * 0.85, h * 0.55),
      Paint()
        ..color = const Color(0xCCFFC93C)
        ..strokeWidth = w * 0.05,
    );
    canvas.restore();
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Color.lerp(color, Colors.black, 0.45)!,
    );
  }

  @override
  bool shouldRepaint(_ShirtPainter old) => old.color != color;
}
