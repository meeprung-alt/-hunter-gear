import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/health_models.dart';
import '../../providers.dart';
import '../settings/profile_form.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pages = PageController();
  var _page = 0;
  var _profile = const UserProfile();

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_page == 0) {
      _pages.nextPage(duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
    } else {
      ref.read(settingsProvider.notifier).saveProfile(_profile);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: PageView(
                  controller: _pages,
                  physics: const NeverScrollableScrollPhysics(),
                  onPageChanged: (i) => setState(() => _page = i),
                  children: [
                    _Welcome(),
                    ListView(
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                      children: [
                        Text(
                          'เล่าเกี่ยวกับตัวคุณหน่อย',
                          style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'ใช้ตั้งค่านาฬิกาให้คำนวณแคลอรี่/ระยะทางแม่นขึ้น และให้ AI แนะนำได้ตรงตัวคุณ',
                          style: context.text.bodySmall?.copyWith(color: c.muted),
                        ),
                        const SizedBox(height: 20),
                        GlassCard(
                          child: ProfileForm(initial: _profile, onChanged: (p) => _profile = p),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Row(
                  children: [
                    for (var i = 0; i < 2; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        width: i == _page ? 24 : 8,
                        height: 8,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: i == _page ? c.accent : c.cardBorder,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    const Spacer(),
                    FilledButton(
                      onPressed: _next,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(_page == 0 ? 'เริ่มต้น' : 'เข้าสู่แอป'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget feature(IconData icon, List<Color> colors, String title, String body) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          GradientIcon(icon: icon, colors: colors, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                Text(body, style: context.text.bodySmall?.copyWith(color: c.muted)),
              ],
            ),
          ),
        ],
      ),
    );

    final items = [
      const SizedBox(height: 32),
      Center(
        child: ScoreRing(
          value: 0.82,
          colors: c.accentGradient,
          size: 170,
          stroke: 16,
          child: Icon(Icons.bolt_rounded, size: 64, color: c.accent),
        ),
      ),
      const SizedBox(height: 32),
      Text('HUNTER HEALTH', style: numberStyle(34, weight: FontWeight.w900)),
      const SizedBox(height: 6),
      Text('สุขภาพของคุณ อ่านง่าย พร้อมโค้ช AI ส่วนตัว', style: context.text.titleMedium?.copyWith(color: c.muted)),
      const SizedBox(height: 32),
      feature(
        Icons.watch_rounded,
        MetricType.spo2.gradient,
        'เชื่อมสายรัด HBand',
        'HR, SpO2, ความดัน, HRV, การนอน, ก้าวเดิน',
      ),
      feature(Icons.insights_rounded, MetricType.steps.gradient, 'Hunter Score', 'คะแนนรวมจากก้าว การนอน และหัวใจ'),
      feature(
        Icons.auto_awesome,
        [context.hh.cyan, context.hh.cyan],
        'AI Health Coach',
        'วิเคราะห์ข้อมูลจริงของคุณ ถาม-ตอบได้ทุกเรื่อง',
      ),
    ];
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      children: [
        for (var i = 0; i < items.length; i++)
          items[i].animate().fadeIn(delay: (80 * i).ms, duration: 500.ms).slideY(begin: 0.1, end: 0),
      ],
    );
  }
}
