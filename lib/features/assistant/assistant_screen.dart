import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../assistant/assistant_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/sleep_analysis.dart';
import '../../providers.dart';

const _purple = Color(0xFF9D8FFF);

String _hm(int h, int m) => '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

/// ผู้ช่วยนอน-ตื่น: เสียงผู้หญิงไทยเตือนเตรียมนอน / ได้เวลานอน / ปลุกตอนเช้า
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: GradientBackground(child: AssistantScreen())),
    ),
  );

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  bool _writing = false;
  String? _error;
  String? _speaking;

  AssistantNotifier get _n => ref.read(assistantProvider.notifier);

  Future<void> _toggle(AssistantConfig c, bool on) async {
    if (on && !kIsWeb) {
      await Permission.notification.request();
      if (!await AssistantPlatform.exactAlarmAllowed()) await AssistantPlatform.openExactAlarmSettings();
    }
    await _n.save(c.copyWith(enabled: on));
    if (on && c.messages.isEmpty) await _rewrite(silent: true);
  }

  Future<void> _rewrite({bool silent = false}) async {
    setState(() {
      _writing = true;
      _error = null;
    });
    try {
      await _n.regenerate(silent: silent);
    } catch (e) {
      if (mounted) setState(() => _error = 'AI เขียนข้อความไม่สำเร็จ: $e');
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> _pick(AssistantConfig c, {required bool bed}) async {
    final t = await showTimePicker(
      context: context,
      initialTime: bed
          ? TimeOfDay(hour: c.bedHour, minute: c.bedMinute)
          : TimeOfDay(hour: c.wakeHour, minute: c.wakeMinute),
      helpText: bed ? 'เวลาเข้านอน' : 'เวลาตื่นนอน',
      builder: (ctx, child) =>
          MediaQuery(data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t == null) return;
    await _n.save(
      bed ? c.copyWith(bedHour: t.hour, bedMinute: t.minute) : c.copyWith(wakeHour: t.hour, wakeMinute: t.minute),
    );
  }

  Future<void> _speak(String key, String text, AssistantConfig c) async {
    setState(() => _speaking = key);
    await AssistantPlatform.speak(text, c);
    await Future<void>.delayed(Duration(milliseconds: 600 + text.length * 90));
    if (mounted && _speaking == key) setState(() => _speaking = null);
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(assistantProvider);
    final profile = ref.watch(profileProvider);
    return SafeArea(
      bottom: false,
      child: cfg.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (c) {
          final msgs = c.messages.isEmpty
              ? fallbackMessages(name: profile.name, sleepHours: c.plannedHours, windDown: c.windDownMinutes)
              : c.messages;
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 40),
            children: [
              ScreenHeader(
                title: 'ผู้ช่วยนอน-ตื่น',
                subtitle: 'เสียงเตือนจาก Hunter Coach',
                leading: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.chevron_left_rounded, size: 28),
                ),
              ),
              _Hero(enabled: c.enabled, speaking: _speaking != null, onToggle: (v) => _toggle(c, v)),
              if (!AssistantPlatform.supported)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    'พรีวิวบนเบราว์เซอร์ไม่มีเสียงพูดและการเตือน — ใช้บนแอป Android',
                    style: context.text.bodySmall?.copyWith(color: context.hh.amber),
                  ),
                ),
              const _VoiceCheck(),
              if (c.enabled && AssistantPlatform.supported) _AlarmHealth(c: c),
              const SectionTitle('เวลา'),
              _TimesCard(
                c: c,
                onBed: () => _pick(c, bed: true),
                onWake: () => _pick(c, bed: false),
                onWind: (m) => _n.save(c.copyWith(windDownMinutes: m)),
                onSuggest: (bed) => _n.save(c.copyWith(bedHour: bed.hour, bedMinute: bed.minute)),
              ),
              const SectionTitle('เสียง'),
              _VoiceCard(
                c: c,
                onVoice: (v) => _n.save(c.copyWith(voice: v)),
                onRate: (r) => _n.save(c.copyWith(rate: r)),
                onTest: () =>
                    _speak('test', 'สวัสดีค่ะ ฉันคือผู้ช่วยการนอนของคุณ จะคอยเตือนให้เข้านอนและปลุกตอนเช้านะคะ', c),
              ),
              SectionTitle(
                'ข้อความที่จะพูด',
                trailing: TextButton.icon(
                  onPressed: _writing ? null : _rewrite,
                  icon: _writing
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.auto_awesome, size: 16),
                  label: Text(_writing ? 'AI กำลังเขียน…' : 'ให้ AI เขียนใหม่'),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!, style: context.text.bodySmall?.copyWith(color: Colors.redAccent)),
                ),
              for (final slot in AssistantSlot.values)
                if (slot != AssistantSlot.wind || c.windDownMinutes > 0)
                  _MessageCard(
                    slot: slot,
                    time: c.timeOf(slot),
                    text: msgs[slot.id] ?? '',
                    speaking: _speaking == slot.id,
                    onListen: () => _speak(slot.id, msgs[slot.id] ?? '', c),
                    onTestAlarm: c.enabled ? () => AssistantPlatform.test(slot, msgs[slot.id] ?? '') : null,
                  ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  c.messagesAt == null
                      ? 'ข้อความสำเร็จรูป — กด "ให้ AI เขียนใหม่" เพื่อให้ข้อความอ้างอิงข้อมูลสุขภาพของคุณ'
                      : 'AI เขียนเมื่อ ${_hm(c.messagesAt!.hour, c.messagesAt!.minute)} · เขียนใหม่ให้อัตโนมัติทุกวันเมื่อเปิดแอป',
                  style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                ),
              ),
            ].animate(interval: 40.ms).fadeIn(duration: 300.ms),
          );
        },
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.enabled, required this.speaking, required this.onToggle});
  final bool enabled;
  final bool speaking;
  final ValueChanged<bool> onToggle;

  @override
  // การ์ดพื้นมืดบนแผ่นขาว → ใช้ชุดสีโซนมืด (ตัวหนังสือ/สีเน้นสว่าง)
  Widget build(BuildContext context) => DarkZone(child: Builder(builder: _card));

  Widget _card(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF2A1F6B), Color(0xFF15171A)],
      ),
      border: Border.all(color: const Color(0x556C5CFF)),
    ),
    child: Row(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(colors: [Color(0xFF9D8FFF), Color(0xFF39D6FF)]),
            boxShadow: [BoxShadow(color: Color(0x669D8FFF), blurRadius: 20)],
          ),
          child: const Icon(Icons.record_voice_over_rounded, color: Colors.white, size: 32),
        ).animate(target: speaking ? 1 : 0).scaleXY(end: 1.08, duration: 300.ms),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Hunter Coach', style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                enabled ? 'จะพูดเตือนเข้านอนและปลุกทุกวัน' : 'เสียงผู้หญิงไทย เตือนเข้านอนและปลุกตอนเช้า',
                style: context.text.bodySmall?.copyWith(color: context.hh.soft),
              ),
            ],
          ),
        ),
        Switch(value: enabled, onChanged: onToggle, activeThumbColor: _purple),
      ],
    ),
  );
}

final _alarmStatusProvider = FutureProvider.autoDispose((ref) => AssistantPlatform.status());

/// ตรวจว่าระบบเครื่องยังถือปลุกของแอปไว้จริงไหม + ปลุกทำงานล่าสุดเมื่อไหร่ + ทดสอบปลุกจริง
class _AlarmHealth extends ConsumerStatefulWidget {
  const _AlarmHealth({required this.c});
  final AssistantConfig c;

  @override
  ConsumerState<_AlarmHealth> createState() => _AlarmHealthState();
}

class _AlarmHealthState extends ConsumerState<_AlarmHealth> {
  String? _note;

  String _when(DateTime t) {
    final now = DateTime.now();
    final day = DateUtils.isSameDay(t, now)
        ? 'วันนี้'
        : DateUtils.isSameDay(t, now.add(const Duration(days: 1)))
        ? 'พรุ่งนี้'
        : DateUtils.isSameDay(t, now.subtract(const Duration(days: 1)))
        ? 'เมื่อวาน'
        : '${t.day}/${t.month}';
    return '$day ${_hm(t.hour, t.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(_alarmStatusProvider).value;
    if (st == null) return const SizedBox.shrink();
    final ok = st.systemNext != null && st.systemNextIsOurs;
    final wakeFired = st.firedAt(AssistantSlot.wake);
    final bedFired = st.firedAt(AssistantSlot.bed);
    final color = ok ? context.hh.green : context.hh.amber;
    final c = widget.c;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(ok ? Icons.alarm_on_rounded : Icons.alarm_off_rounded, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ok ? 'ปลุกถัดไป ${_when(st.systemNext!)}' : 'ระบบเครื่องไม่ได้ถือปลุกของแอปไว้',
                  style: context.text.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'ตั้งปลุกใหม่',
                onPressed: () async {
                  await ref.read(assistantProvider.notifier).save(c);
                  ref.invalidate(_alarmStatusProvider);
                },
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
          Text(
            [
              'สายรัดสั่นปลุกสำรอง ${_hm(c.wakeHour, c.wakeMinute)} ทุกวัน (ตั้งให้ตอนซิงก์)',
              'ปลุกตื่นทำงานล่าสุด: ${wakeFired == null ? 'ยังไม่เคย' : _when(wakeFired)}',
              'เตือนนอนทำงานล่าสุด: ${bedFired == null ? 'ยังไม่เคย' : _when(bedFired)}',
            ].join('\n'),
            style: context.text.bodySmall?.copyWith(color: context.hh.soft, height: 1.5),
          ),
          if (!ok)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'แท็บเล็ตบางรุ่นลบปลุกของแอปเองตอนประหยัดพลังงาน — เปิดแอปก่อนนอนแอปจะตั้งให้ใหม่ และสายรัดจะสั่นปลุกแทน',
                style: context.text.labelSmall?.copyWith(color: context.hh.amber),
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              await AssistantPlatform.testAlarm(seconds: 60);
              ref.invalidate(_alarmStatusProvider);
              setState(() => _note = 'ตั้งปลุกทดสอบแล้ว — ปิดจอทิ้งไว้ได้ อีก 1 นาทีจะพูดปลุก');
            },
            icon: const Icon(Icons.timer_outlined, size: 18),
            label: const Text('ทดสอบปลุกจริงใน 1 นาที'),
          ),
          if (_note != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(_note!, style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
            ),
        ],
      ),
    );
  }
}

/// ตรวจว่าเครื่องมีเสียงภาษาไทยไหม — ถ้าไม่มีให้ปุ่มดาวน์โหลด
class _VoiceCheck extends ConsumerWidget {
  const _VoiceCheck();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!AssistantPlatform.supported) return const SizedBox.shrink();
    final v = ref.watch(thaiVoicesProvider).value;
    if (v == null) return const SizedBox.shrink();
    final ok = v.thaiAvailable && v.voices.any((x) => x.installed);
    if (ok) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'เครื่องยังไม่มีเสียงภาษาไทย',
              style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w600, color: context.hh.amber),
            ),
            const SizedBox(height: 4),
            Text(
              'ดาวน์โหลดเสียงไทยของ Google (ฟรี ประมาณ 20–40 MB) แล้วกลับมาที่หน้านี้',
              style: context.text.bodySmall?.copyWith(color: context.hh.soft),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () async {
                await AssistantPlatform.installVoiceData();
                ref.invalidate(thaiVoicesProvider);
              },
              child: const Text('ดาวน์โหลดเสียงภาษาไทย'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimesCard extends ConsumerWidget {
  const _TimesCard({
    required this.c,
    required this.onBed,
    required this.onWake,
    required this.onWind,
    required this.onSuggest,
  });
  final AssistantConfig c;
  final VoidCallback onBed;
  final VoidCallback onWake;
  final ValueChanged<int> onWind;
  final ValueChanged<DateTime> onSuggest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(profileProvider).sleepGoalHours;
    final nights = ref.watch(sleepNightsProvider).value ?? const <SleepAnalysis>[];
    final suggested = SleepAnalyzer.suggestedBedtime([for (final a in nights) a.session], goal);
    Widget time(String label, IconData icon, int h, int m, VoidCallback onTap) => Expanded(
      child: Material(
        color: context.hh.card2,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 16, color: _purple),
                    const SizedBox(width: 6),
                    Text(label, style: context.text.labelSmall?.copyWith(color: context.hh.muted)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(_hm(h, m), style: numberStyle(30)),
                Text('แตะเพื่อเปลี่ยน', style: context.text.labelSmall?.copyWith(color: context.hh.muted, fontSize: 10)),
              ],
            ),
          ),
        ),
      ),
    );
    final planned = c.plannedHours;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              time('เข้านอน', Icons.bedtime_rounded, c.bedHour, c.bedMinute, onBed),
              const SizedBox(width: 10),
              time('ตื่นนอน', Icons.wb_sunny_rounded, c.wakeHour, c.wakeMinute, onWake),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'นอนได้ ${planned.toStringAsFixed(1)} ชั่วโมง${planned < goal ? ' · น้อยกว่าเป้า ${goal.toStringAsFixed(0)} ชม.' : ' · ถึงเป้าการนอน'}',
            style: context.text.bodySmall?.copyWith(color: planned < goal ? context.hh.amber : context.hh.green),
          ),
          if (suggested != null && (suggested.hour != c.bedHour || suggested.minute != c.bedMinute)) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
              onPressed: () => onSuggest(suggested),
              icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
              label: Text('ใช้เวลาเข้านอนแนะนำจากข้อมูลการนอน: ${_hm(suggested.hour, suggested.minute)}'),
            ),
          ],
          const SizedBox(height: 10),
          Text('เตือนเตรียมตัวนอนล่วงหน้า', style: context.text.labelMedium?.copyWith(color: context.hh.muted)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (final m in const [0, 15, 30, 45, 60])
                ChoiceChip(
                  label: Text(m == 0 ? 'ไม่เตือน' : '$m นาที'),
                  selected: c.windDownMinutes == m,
                  onSelected: (_) => onWind(m),
                  showCheckmark: false,
                  selectedColor: _purple.withValues(alpha: 0.3),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VoiceCard extends ConsumerWidget {
  const _VoiceCard({required this.c, required this.onVoice, required this.onRate, required this.onTest});
  final AssistantConfig c;
  final ValueChanged<String> onVoice;
  final ValueChanged<double> onRate;
  final VoidCallback onTest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final voices = ref.watch(thaiVoicesProvider).value?.voices ?? const <ThaiVoice>[];
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (voices.length > 1) ...[
            Text('เลือกเสียง', style: context.text.labelMedium?.copyWith(color: context.hh.muted)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: voices.any((v) => v.name == c.voice) ? c.voice : '',
              items: [
                const DropdownMenuItem(value: '', child: Text('อัตโนมัติ (เสียงไทยที่ชัดที่สุด)')),
                for (final (i, v) in voices.indexed) DropdownMenuItem(value: v.name, child: Text(v.label(i))),
              ],
              onChanged: (v) => onVoice(v ?? ''),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Text('ความเร็วพูด', style: context.text.labelMedium?.copyWith(color: context.hh.muted)),
              const Spacer(),
              Text(
                c.rate < 0.85
                    ? 'ช้า ชัดมาก'
                    : c.rate < 0.95
                    ? 'ช้าลงเล็กน้อย (แนะนำ)'
                    : c.rate < 1.1
                    ? 'ปกติ'
                    : 'เร็ว',
                style: context.text.labelMedium,
              ),
            ],
          ),
          Slider(value: c.rate.clamp(0.7, 1.2), min: 0.7, max: 1.2, divisions: 10, onChanged: onRate),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 46)),
            onPressed: onTest,
            icon: const Icon(Icons.volume_up_rounded),
            label: const Text('ทดสอบเสียง'),
          ),
        ],
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.slot,
    required this.time,
    required this.text,
    required this.speaking,
    required this.onListen,
    required this.onTestAlarm,
  });
  final AssistantSlot slot;
  final (int, int) time;
  final String text;
  final bool speaking;
  final VoidCallback onListen;
  final VoidCallback? onTestAlarm;

  @override
  Widget build(BuildContext context) {
    final icon = switch (slot) {
      AssistantSlot.wind => Icons.spa_rounded,
      AssistantSlot.bed => Icons.bedtime_rounded,
      AssistantSlot.wake => Icons.wb_sunny_rounded,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: slot == AssistantSlot.wake ? context.hh.amber : _purple),
                const SizedBox(width: 8),
                Text(slot.label, style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(width: 8),
                Text(_hm(time.$1, time.$2), style: numberStyle(14, color: context.hh.muted)),
                const Spacer(),
                IconButton(
                  tooltip: 'ฟัง',
                  onPressed: onListen,
                  icon: Icon(speaking ? Icons.graphic_eq_rounded : Icons.play_circle_fill_rounded, color: _purple),
                ),
              ],
            ),
            Text('"$text"', style: context.text.bodySmall?.copyWith(color: context.hh.soft, height: 1.55)),
            if (onTestAlarm != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: onTestAlarm, child: const Text('ทดสอบเหมือนถึงเวลาจริง')),
              ),
          ],
        ),
      ),
    );
  }
}
