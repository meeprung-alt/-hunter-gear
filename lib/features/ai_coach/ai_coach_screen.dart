import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ai/ai_coach_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/health_models.dart';
import '../../providers.dart';

const _suggestions = [
  'สรุปสุขภาพสัปดาห์นี้ให้หน่อย',
  'ทำไมเมื่อคืนนอนไม่ค่อยดี?',
  'วันนี้ควรออกกำลังกายหนักไหม?',
  'ความดันของฉันปกติไหม?',
  'ช่วยวางแผนเพิ่มก้าวเดินใน 2 สัปดาห์',
];

class AiCoachScreen extends ConsumerStatefulWidget {
  const AiCoachScreen({super.key});

  @override
  ConsumerState<AiCoachScreen> createState() => _AiCoachScreenState();
}

class _AiCoachScreenState extends ConsumerState<AiCoachScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send([String? text]) {
    final t = text ?? _input.text;
    if (t.trim().isEmpty) return;
    ref.read(chatProvider.notifier).send(t);
    _input.clear();
    FocusScope.of(context).unfocus();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(chatProvider);
    final hasKey = ref.watch(settingsProvider).value?.hasApiKey ?? false;
    final busy = messages.isNotEmpty && messages.last.streaming;
    final c = context.colors;

    ref.listen(chatProvider, (_, __) => _scrollToEnd());

    return SafeArea(
      child: Column(
        children: [
          ScreenHeader(
            title: 'Hunter Coach',
            subtitle: 'AI โค้ชสุขภาพ · Claude',
            leading: const Icon(Icons.auto_awesome, color: HH.cyan),
            trailing: messages.isEmpty
                ? null
                : IconButton(
                    tooltip: 'เริ่มบทสนทนาใหม่',
                    onPressed: () => ref.read(chatProvider.notifier).clear(),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
          ),
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                if (!hasKey) const _NoKeyCard() else const _InsightCard(),
                const SizedBox(height: 16),
                for (final m in messages) _Bubble(message: m),
                if (messages.isEmpty) ...[
                  Text('ลองถาม', style: context.text.labelLarge?.copyWith(color: c.muted)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in _suggestions)
                        ActionChip(
                          label: Text(s),
                          onPressed: () => _send(s),
                          avatar: Icon(Icons.bolt_rounded, size: 16, color: c.accent),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.send,
                    onSubmitted: busy ? null : (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: 'ถามเรื่องสุขภาพของคุณ…',
                      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: c.accent,
                    foregroundColor: Colors.black,
                    minimumSize: const Size(52, 52),
                  ),
                  onPressed: busy ? ref.read(chatProvider.notifier).stop : _send,
                  icon: Icon(busy ? Icons.stop_rounded : Icons.arrow_upward_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NoKeyCard extends ConsumerWidget {
  const _NoKeyCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) => GlassCard(
    tint: Colors.amber,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.key_rounded, color: Colors.amber),
            const SizedBox(width: 8),
            Text('เปิดใช้ AI Coach', style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'ใส่ Claude API key (จาก console.anthropic.com) ในหน้าตั้งค่า แล้ว AI จะวิเคราะห์ข้อมูลจากนาฬิกาของคุณได้ทันที',
          style: context.text.bodySmall?.copyWith(color: context.colors.muted),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => ref.read(tabProvider.notifier).go(TabNotifier.settings),
          child: const Text('ไปที่ตั้งค่า'),
        ),
      ],
    ),
  );
}

class _InsightCard extends ConsumerWidget {
  const _InsightCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(insightProvider);
    final c = context.colors;

    Widget header({Widget? trailing}) => Row(
      children: [
        Text('Insight วันนี้', style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const Spacer(),
        if (trailing != null) trailing,
      ],
    );

    return GlassCard(
      tint: context.hh.cyan,
      padding: const EdgeInsets.all(18),
      child: state.when(
        loading: () => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            header(),
            const SizedBox(height: 14),
            for (final w in [0.9, 0.75, 0.82, 0.5])
              Container(
                height: 12,
                width: MediaQuery.sizeOf(context).width * w * 0.8,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(color: c.cardBorder, borderRadius: BorderRadius.circular(6)),
              ).animate(onPlay: (ctl) => ctl.repeat()).shimmer(duration: 1200.ms, color: Colors.white24),
            Text('Claude กำลังวิเคราะห์ข้อมูล 14 วันล่าสุด…', style: context.text.labelSmall?.copyWith(color: c.muted)),
          ],
        ),
        error: (e, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            header(),
            const SizedBox(height: 10),
            Text('$e', style: context.text.bodySmall?.copyWith(color: Colors.redAccent)),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => ref.read(insightProvider.notifier).generate(),
              child: const Text('ลองใหม่'),
            ),
          ],
        ),
        data: (insight) => insight == null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  header(),
                  const SizedBox(height: 8),
                  Text(
                    'ให้ AI อ่านข้อมูลการนอน หัวใจ ความเครียด และกิจกรรมของคุณ แล้วสรุปสิ่งที่ควรทำวันนี้',
                    style: context.text.bodySmall?.copyWith(color: c.muted),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => ref.read(insightProvider.notifier).generate(),
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('วิเคราะห์วันนี้'),
                  ),
                ],
              )
            : _InsightBody(
                insight: insight,
                header: header(
                  trailing: IconButton(
                    tooltip: 'วิเคราะห์ใหม่',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => ref.read(insightProvider.notifier).generate(),
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                ),
              ),
      ),
    );
  }
}

class _InsightBody extends StatelessWidget {
  const _InsightBody({required this.insight, required this.header});
  final DailyInsight insight;
  final Widget header;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    MetricType? metric(String key) {
      try {
        return MetricType.fromKey(key);
      } catch (_) {
        return null;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        const SizedBox(height: 6),
        Text(insight.headline, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(insight.summary, style: context.text.bodyMedium?.copyWith(height: 1.5)),
        const SizedBox(height: 14),
        for (final h in insight.highlights)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GradientIcon(
                  icon: metric(h.metric)?.icon ?? Icons.insights_rounded,
                  colors: metric(h.metric)?.gradient ?? c.accentGradient,
                  size: 26,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(h.text, style: context.text.bodySmall)),
                Icon(
                  switch (h.trend) {
                    'up' => Icons.trending_up_rounded,
                    'down' => Icons.trending_down_rounded,
                    _ => Icons.trending_flat_rounded,
                  },
                  size: 18,
                  color: c.muted,
                ),
              ],
            ),
          ),
        if (insight.recommendations.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('สิ่งที่ควรทำวันนี้', style: context.text.labelLarge?.copyWith(color: c.muted)),
          const SizedBox(height: 8),
          for (final (i, r) in insight.recommendations.indexed)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.cardBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: c.accentGradient),
                    ),
                    child: Text('${i + 1}', style: numberStyle(12, color: Colors.black)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.$1, style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(r.$2, style: context.text.bodySmall?.copyWith(color: c.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (insight.warnings.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.health_and_safety_rounded, color: Colors.amber, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    insight.warnings.map((w) => '• $w').join('\n'),
                    style: context.text.bodySmall?.copyWith(height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Text('ข้อมูลนี้ไม่ใช่การวินิจฉัยทางการแพทย์', style: context.text.labelSmall?.copyWith(color: c.muted)),
      ],
    ).animate().fadeIn(duration: 400.ms);
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final mine = message.role == 'user';
    final maxW = MediaQuery.sizeOf(context).width * 0.82;
    final style = context.text.bodyMedium?.copyWith(
      height: 1.5,
      color: mine ? Colors.black : (message.error ? Colors.redAccent : null),
    );
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxW),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          gradient: mine ? LinearGradient(colors: c.accentGradient) : null,
          color: mine ? null : c.card,
          border: mine ? null : Border.all(color: c.cardBorder),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4),
            bottomRight: Radius.circular(mine ? 4 : 18),
          ),
        ),
        child: message.text.isEmpty && message.streaming
            ? const _TypingDots()
            : mine
            ? Text(message.text, style: style)
            : SimpleMarkdown(message.text, style: style),
      ),
    ).animate().fadeIn(duration: 250.ms).slideY(begin: 0.15, end: 0);
  }
}

class _TypingDots extends StatelessWidget {
  const _TypingDots();

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 3; i++)
        Container(
              width: 7,
              height: 7,
              margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              decoration: BoxDecoration(color: context.colors.muted, shape: BoxShape.circle),
            )
            .animate(onPlay: (c) => c.repeat(reverse: true), delay: (i * 160).ms)
            .moveY(begin: 0, end: -5, duration: 400.ms),
    ],
  );
}
