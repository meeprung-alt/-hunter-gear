import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ai/claude_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/health_models.dart';
import '../../providers.dart';
import '../assistant/assistant_screen.dart';
import 'profile_form.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _key = TextEditingController();
  bool _obscure = true;
  UserProfile? _draft;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  void _toast(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).value;
    final c = context.colors;
    final hasKey = settings?.hasApiKey ?? false;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          const ScreenHeader(title: 'ตั้งค่า', subtitle: 'แอป · สายรัด · AI Coach'),
          const SectionTitle('AI Coach (Claude)'),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      hasKey ? Icons.verified_rounded : Icons.key_off_rounded,
                      color: hasKey ? c.accent : Colors.amber,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(hasKey ? 'ตั้งค่า API key แล้ว' : 'ยังไม่มี API key', style: context.text.labelLarge),
                    const Spacer(),
                    Text(ClaudeClient.model, style: context.text.labelSmall?.copyWith(color: c.muted)),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _key,
                  obscureText: _obscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: hasKey ? 'ใส่ key ใหม่เพื่อเปลี่ยน' : 'Claude API key',
                    hintText: 'sk-ant-…',
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          if (_key.text.trim().isEmpty) return;
                          await ref.read(settingsProvider.notifier).saveApiKey(_key.text);
                          _key.clear();
                          _toast('บันทึก API key แล้ว (เก็บแบบเข้ารหัสในเครื่อง)');
                        },
                        child: const Text('บันทึก'),
                      ),
                    ),
                    if (hasKey) ...[
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 52)),
                        onPressed: () async {
                          await ref.read(settingsProvider.notifier).saveApiKey('');
                          _toast('ลบ API key แล้ว');
                        },
                        child: const Text('ลบ'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Prototype: แอปเรียก Claude API โดยตรงด้วย key ของคุณ ระบบจะส่งเฉพาะ "ค่าสรุปรายวัน" '
                  '(ไม่ใช่ข้อมูลดิบ) ไปวิเคราะห์ ก่อนเผยแพร่แอปจริงควรย้ายไปเรียกผ่าน backend',
                  style: context.text.labelSmall?.copyWith(color: c.muted, height: 1.5),
                ),
              ],
            ),
          ),
          const SectionTitle('ข้อมูลส่วนตัว'),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (settings?.profile != null)
                  ProfileForm(initial: settings!.profile!, onChanged: (p) => setState(() => _draft = p)),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _draft == null
                      ? null
                      : () async {
                          await ref.read(settingsProvider.notifier).saveProfile(_draft!);
                          final device = ref.read(deviceServiceProvider);
                          if (device.current.isConnected) {
                            try {
                              await device.syncProfile(_draft!);
                            } catch (_) {}
                          }
                          setState(() => _draft = null);
                          _toast('บันทึกข้อมูลส่วนตัวแล้ว');
                        },
                  child: const Text('บันทึกข้อมูลส่วนตัว'),
                ),
              ],
            ),
          ),
          const SectionTitle('ผู้ช่วย'),
          GlassCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.record_voice_over_rounded, color: Color(0xFF9D8FFF)),
              title: const Text('ผู้ช่วยนอน-ตื่น (เสียงผู้หญิงไทย)'),
              subtitle: const Text('เตือนเตรียมนอน · ได้เวลานอน · ปลุกตอนเช้า'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => AssistantScreen.open(context),
            ),
          ),
          const SectionTitle('ข้อมูล'),
          GlassCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.delete_sweep_rounded, color: Colors.redAccent),
              title: const Text('ลบข้อมูลสุขภาพทั้งหมดในเครื่อง'),
              onTap: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('ลบข้อมูลทั้งหมด?'),
                    content: const Text('ข้อมูลที่ sync จากนาฬิกาจะถูกลบออกจากเครื่องนี้ (ข้อมูลบนนาฬิกายังอยู่)'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
                      TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ลบ')),
                    ],
                  ),
                );
                if (ok != true) return;
                final repo = await ref.read(repositoryProvider.future);
                await repo.clearAll();
                ref.invalidate(dashboardProvider);
                _toast('ลบข้อมูลแล้ว');
              },
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'Hunter Gear 0.1.0 · ไม่ใช่อุปกรณ์การแพทย์\nใช้ HBand/Veepoo SDK และ Claude by Anthropic',
              textAlign: TextAlign.center,
              style: context.text.labelSmall?.copyWith(color: c.muted, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }
}
