import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';

/// ข้อมูลลีกจำลอง — **ไม่ใช่อันดับจริง** (อันดับจริงต้องมีเซิร์ฟเวอร์รวมคะแนนและตรวจกิจกรรม: ดู docs/DECISIONS.md ADR-002)
class LeagueDemo {
  const LeagueDemo(this.label, this.rank, this.up, this.of);
  final String label;
  final int rank, up, of;

  static const world = LeagueDemo('ทั้งโลก', 1245, 312, 52180);
  static const scopes = [
    world,
    LeagueDemo('ไทย', 87, 21, 4310),
    LeagueDemo('เพื่อน', 3, 1, 12),
    LeagueDemo('ครอบครัว', 1, 1, 4),
  ];

  static const lp = 1860, nextTierLp = 2000;
  static const podium = [('Tiger_Pace', 4120), ('Runa_K', 3940), ('MoveMore88', 3875)];
  static const neighbours = ['StepFox', 'SleepWell_99', null, 'NightOwl_TH', 'Kai_Runner'];

  /// ที่มาของคะแนน (น้ำหนักตาม Health Score v1 ใน PRD §6.1)
  static const parts = [
    ('การเคลื่อนไหว', 30, 620, 0.82, HH.green),
    ('การนอน', 30, 540, 0.72, HH.cyan),
    ('ทำตามแผน / ภารกิจ', 25, 480, 0.77, HH.gold),
    ('การฟื้นตัว', 15, 220, 0.59, HH.amber),
  ];
}

/// Go World Health League — หน้ารายงานการแข่งขัน (หน้าตาอย่างเดียว ยังใช้ข้อมูลจำลอง)
class LeagueScreen extends StatefulWidget {
  const LeagueScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const Scaffold(body: GradientBackground(child: LeagueScreen()))),
  );

  @override
  State<LeagueScreen> createState() => _LeagueScreenState();
}

class _LeagueScreenState extends State<LeagueScreen> {
  int _scope = 0;

  @override
  Widget build(BuildContext context) {
    final s = LeagueDemo.scopes[_scope];
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 40),
            children: [
              ScreenHeader(
                title: 'Go World Health League',
                subtitle: 'อันดับสุขภาพประจำสัปดาห์ · ซีซัน 1',
                leading: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.chevron_left_rounded, size: 28),
                ),
                below: [const SizedBox(height: 4), _RankCard(s: s)],
              ),
              const _DemoBanner(),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final (i, sc) in LeagueDemo.scopes.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        showCheckmark: false,
                        label: SizedBox(width: double.infinity, child: Text(sc.label, textAlign: TextAlign.center)),
                        selected: _scope == i,
                        onSelected: (_) => setState(() => _scope = i),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              const _Podium(),
              const SizedBox(height: 10),
              _Neighbours(rank: s.rank),
              const SizedBox(height: 12),
              const _Breakdown(),
              const SizedBox(height: 12),
              Text(
                'กติกา: นับเฉพาะกิจกรรมที่ผ่านการตรวจ (กิจกรรมที่รอตรวจไม่นับ) · Top 20% เลื่อนขั้น · ท้าย 10% ตกชั้น\n'
                'เปิดลีกจริงเมื่อมีระบบบัญชีและเซิร์ฟเวอร์ของ Go Hunter',
                textAlign: TextAlign.center,
                style: context.text.labelSmall?.copyWith(color: context.hh.muted),
              ),
            ].animate(interval: 40.ms).fadeIn(duration: 300.ms).slideY(begin: 0.05, end: 0),
          ),
        ),
      ),
    );
  }
}

class _DemoBanner extends StatelessWidget {
  const _DemoBanner();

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
            'ข้อมูลจำลอง · รอเปิดลีกจริง',
            style: context.text.bodyMedium?.copyWith(color: context.hh.amber, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

class _RankCard extends StatelessWidget {
  const _RankCard({required this.s});
  final LeagueDemo s;

  @override
  Widget build(BuildContext context) {
    const lp = LeagueDemo.lp, next = LeagueDemo.nextTierLp;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: context.hh.gold, width: 2),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [const Color(0xFF2A2410), context.hh.card],
          stops: [0, 0.55],
        ),
        boxShadow: const [BoxShadow(color: Color(0x33FFD21F), blurRadius: 22)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [Color(0xFFFFE36B), Color(0xFFB8860B)]),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('GOLD', style: numberStyle(13, color: const Color(0xFF3A2A00), weight: FontWeight.w800)),
                    Text('III', style: numberStyle(28, color: const Color(0xFF3A2A00), weight: FontWeight.w800)),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('อันดับของคุณ · ${s.label}', style: context.text.bodySmall?.copyWith(color: context.hh.soft)),
                    const SizedBox(height: 4),
                    Text('#${_fmt(s.rank)}', style: numberStyle(46, weight: FontWeight.w800))
                        .animate(key: ValueKey(s.label))
                        .scaleXY(begin: 1.5, end: 1, duration: 450.ms, curve: Curves.easeOutBack)
                        .fadeIn(),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '▲ ${s.up} ',
                            style: TextStyle(color: context.hh.green, fontWeight: FontWeight.w700),
                          ),
                          TextSpan(text: 'จากสัปดาห์ก่อน · จาก ${_fmt(s.of)} คน'),
                        ],
                      ),
                      style: context.text.bodySmall?.copyWith(color: context.hh.soft),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text('${_fmt(lp)} LP', style: numberStyle(15, weight: FontWeight.w800)),
              const Spacer(),
              Text(
                'อีก ${next - lp} LP เลื่อนขึ้น PLATINUM',
                style: context.text.bodySmall?.copyWith(color: context.hh.soft),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: lp / next),
              duration: const Duration(milliseconds: 1000),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => LinearProgressIndicator(
                value: v,
                minHeight: 12,
                color: context.hh.gold,
                backgroundColor: context.hh.line,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text('จบสัปดาห์ใน ${_weekLeft()}', style: context.text.labelSmall?.copyWith(color: context.hh.soft)),
        ],
      ),
    );
  }

  /// เวลาที่เหลือถึงเที่ยงคืนวันอาทิตย์ (ลีกตัดรอบรายสัปดาห์)
  static String _weekLeft() {
    final now = DateTime.now();
    final end = DateTime(now.year, now.month, now.day).add(Duration(days: 8 - now.weekday));
    final d = end.difference(now);
    return '${d.inDays} วัน ${d.inHours % 24} ชม.';
  }
}

class _Podium extends StatelessWidget {
  const _Podium();

  @override
  Widget build(BuildContext context) {
    const order = [1, 0, 2]; // ซ้าย = ที่ 2, กลาง = ที่ 1, ขวา = ที่ 3
    const heights = [80.0, 58.0, 44.0];
    const colors = [HH.gold, Color(0xFFB9C0C5), Color(0xFFC9824A)];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final i in order)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Column(
                children: [
                  Text(
                    LeagueDemo.podium[i].$1,
                    style: context.text.bodySmall?.copyWith(fontWeight: i == 0 ? FontWeight.w700 : null),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${_fmt(LeagueDemo.podium[i].$2)} LP',
                    style: numberStyle(12, color: i == 0 ? context.hh.gold : context.hh.soft, weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Container(
                        height: heights[i],
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: colors[i],
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(12), bottom: Radius.circular(4)),
                        ),
                        child: Text('${i + 1}', style: numberStyle(26, color: HH.bg, weight: FontWeight.w800)),
                      )
                      .animate(delay: (200 + (2 - i) * 120).ms)
                      .scaleY(begin: 0, end: 1, alignment: Alignment.bottomCenter, duration: 450.ms, curve: Curves.easeOutBack),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Neighbours extends StatelessWidget {
  const _Neighbours({required this.rank});
  final int rank;

  @override
  Widget build(BuildContext context) => GlassCard(
    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
    child: Column(
      children: [
        for (var d = -2; d <= 2; d++)
          if (rank + d >= 1)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                color: d == 0 ? context.hh.green.withValues(alpha: 0.14) : null,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 70,
                    child: Text(
                      '#${_fmt(rank + d)}',
                      style: numberStyle(15, color: d == 0 ? context.hh.green : context.hh.fg, weight: FontWeight.w800),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      LeagueDemo.neighbours[d + 2] ?? 'คุณ',
                      style: context.text.bodyMedium?.copyWith(fontWeight: d == 0 ? FontWeight.w700 : null),
                    ),
                  ),
                  Text(
                    '${_fmt(LeagueDemo.lp - d * 15)} LP',
                    style: numberStyle(13.5, color: context.hh.soft, weight: FontWeight.w600),
                  ),
                ],
              ),
            ),
      ],
    ),
  );
}

class _Breakdown extends StatelessWidget {
  const _Breakdown();

  @override
  Widget build(BuildContext context) => GlassCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('คะแนนสัปดาห์นี้มาจากไหน', style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        for (final (label, weight, lp, pct, color) in LeagueDemo.parts) ...[
          Row(
            children: [
              Expanded(child: Text('$label ($weight%)', style: context.text.bodySmall)),
              Text('$lp LP', style: numberStyle(13, color: color, weight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: pct),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 8, color: color, backgroundColor: context.hh.line),
            ),
          ),
          const SizedBox(height: 10),
        ],
        Text(
          'คิดจากความพยายามเทียบกับตัวเอง ไม่ใช่ใครวิ่งไกลที่สุด — มือใหม่ก็ขึ้นอันดับได้',
          style: context.text.labelSmall?.copyWith(color: context.hh.soft),
        ),
      ],
    ),
  );
}

String _fmt(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}
