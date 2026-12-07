import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/game/game_fx.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/hunter_coin.dart';
import '../../core/widgets/widgets.dart';
import '../../data/game/game_rules.dart';
import '../../data/game/progress.dart';
import '../league/league_screen.dart';

/// แสดงรางวัลที่เพิ่งได้: ป้าย +XP และถ้าเลเวลขึ้น → จอสั่น + แวบทอง + LEVEL UP
void celebrate(Award a, {String? reason}) {
  if (a.none) return;
  if (a.levelUp) {
    GameFx.hit(HH.gold, strength: 1.3);
    GameFx.toast(
      'LEVEL UP!  LV ${a.levelAfter}',
      subtitle: reason ?? '+${a.xp} XP${a.coins > 0 ? ' · +${a.coins} เหรียญ' : ''}',
      color: HH.gold,
      icon: Icons.keyboard_double_arrow_up_rounded,
    );
    return;
  }
  GameFx.shake(strength: 0.4);
  GameFx.toast(
    '+${a.xp} XP',
    subtitle: reason,
    color: HH.green,
    icon: Icons.bolt_rounded,
    trailing: a.coins > 0 ? '+${a.coins} เหรียญ' : null,
  );
}

/// แถบผู้เล่นบนหน้าหลัก: เลเวล · XP · เหรียญ · วันติดต่อกัน
class PlayerHud extends ConsumerWidget {
  const PlayerHud({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(progressProvider).value ?? const PlayerProgress();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [HH.goTop, HH.goBottom],
                  ),
                  boxShadow: const [BoxShadow(color: HH.goShadow, offset: Offset(0, 4))],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('LV', style: numberStyle(10, color: HH.goText, weight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('${p.level}', style: numberStyle(22, color: HH.goText, weight: FontWeight.w800)),
                  ],
                ),
              ).animate(key: ValueKey(p.level)).scaleXY(begin: 1.3, end: 1, duration: 500.ms, curve: Curves.elasticOut),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('นักล่าสุขภาพ', style: context.text.titleSmall)),
                        Text(
                          '${p.xpIntoLevel} / ${GameRules.xpPerLevel} XP',
                          style: numberStyle(12.5, color: context.hh.soft, weight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: p.levelProgress),
                        duration: const Duration(milliseconds: 900),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, __) => Stack(
                          children: [
                            Container(height: 10, color: context.hh.line),
                            FractionallySizedBox(
                              widthFactor: v.clamp(0, 1),
                              child: Container(
                                height: 10,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(colors: [context.hh.green, context.hh.cyan]),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _Chip(
                  leading: const HunterCoin(size: 22),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: p.coins.toDouble()),
                    duration: const Duration(milliseconds: 900),
                    builder: (_, v, __) => Text(_fmt(v.round()), style: numberStyle(18, weight: FontWeight.w800)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Chip(
                  leading: Icon(
                    Icons.local_fire_department_rounded,
                    color: p.streak > 0 ? context.hh.amber : context.hh.muted,
                    size: 24,
                  ),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${p.streak}', style: numberStyle(18, weight: FontWeight.w800)),
                        TextSpan(text: p.playedToday || p.streak == 0 ? ' วันติด' : ' วันติด · วันนี้ยังไม่เล่น'),
                      ],
                    ),
                    style: context.text.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.leading, required this.child});
  final Widget leading, child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(color: context.hh.card, borderRadius: BorderRadius.circular(14)),
    child: Row(
      children: [
        leading,
        const SizedBox(width: 8),
        Flexible(child: child),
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

/// การ์ดทางเข้า World Health League (ตามภาพที่เจ้าของส่งมา)
class LeagueCard extends StatelessWidget {
  const LeagueCard({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: GlassCard(
      onTap: () => LeagueScreen.open(context),
      child: Row(
        children: [
          Icon(Icons.emoji_events_rounded, color: context.hh.gold, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('World Health League', style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(
                  'อันดับสุขภาพประจำสัปดาห์ · ข้อมูลจำลอง',
                  style: context.text.bodySmall?.copyWith(color: context.hh.muted),
                ),
              ],
            ),
          ),
          Text('#${_fmt(LeagueDemo.world.rank)}', style: numberStyle(22, weight: FontWeight.w800)),
          Icon(Icons.chevron_right_rounded, color: context.hh.muted),
        ],
      ),
    ),
  );
}
