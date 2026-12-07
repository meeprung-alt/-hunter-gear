import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/device/device_service.dart';
import '../../providers.dart';
import 'diagnostics_screen.dart';

/// หน้าเชื่อมสายรัด (เปิดจากจอ Health Quest / Health Monitor)
class DeviceScreen extends ConsumerStatefulWidget {
  const DeviceScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: GradientBackground(child: DeviceScreen())),
    ),
  );

  @override
  ConsumerState<DeviceScreen> createState() => _DeviceScreenState();
}

class _DeviceScreenState extends ConsumerState<DeviceScreen> {
  StreamSubscription<List<ScannedDevice>>? _scanSub;
  List<ScannedDevice> _found = const [];
  bool _scanning = false;
  String? _error;

  @override
  void dispose() {
    _scanSub?.cancel();
    super.dispose();
  }

  Future<bool> _ensurePermissions() async {
    if (ref.read(useMockProvider)) return true;
    final res = await [Permission.bluetoothScan, Permission.bluetoothConnect, Permission.locationWhenInUse].request();
    final android12 = res[Permission.bluetoothScan]!.isGranted && res[Permission.bluetoothConnect]!.isGranted;
    final legacy = res[Permission.locationWhenInUse]!.isGranted;
    if (android12 || legacy) return true;
    setState(() => _error = 'ต้องอนุญาตบลูทูธ (และตำแหน่งบน Android 11 ลงไป) เพื่อค้นหาสายรัด');
    return false;
  }

  /// เช็กบลูทูธ/Location ก่อนค้นหา — สาเหตุอันดับหนึ่งที่ "ค้นไม่เจอสายรัด"
  Future<bool> _ensureRadio() async {
    if (ref.read(useMockProvider)) return true;
    final device = ref.read(deviceServiceProvider);
    final log = ref.read(deviceLogProvider.notifier);
    final d = await device.diagnostics();
    if (d['bluetoothOn'] != true) {
      log.add('✖ บลูทูธปิดอยู่ — ขอให้ผู้ใช้เปิด');
      await device.requestEnableBluetooth();
      setState(() => _error = 'เปิดบลูทูธแล้วกด "ค้นหาสายรัด" อีกครั้ง');
      return false;
    }
    if (d['locationRequired'] == true && d['locationOn'] == false) {
      log.add('✖ Location ปิดอยู่ (Android ${d['android']} ต้องเปิดถึงจะค้นหาบลูทูธเจอ)');
      setState(() => _error = 'Android ${d['android']} ต้องเปิด "ตำแหน่ง (Location)" ด้วย ถึงจะค้นหาสายรัดเจอ');
      return false;
    }
    return true;
  }

  Future<void> _scan() async {
    if (!await _ensurePermissions()) return;
    if (!await _ensureRadio()) return;
    HapticFeedback.selectionClick();
    await _scanSub?.cancel();
    setState(() {
      _scanning = true;
      _found = const [];
      _error = null;
    });
    _scanSub = ref
        .read(deviceServiceProvider)
        .scan()
        .listen(
          (list) => setState(() => _found = list),
          onError: (Object e) => setState(() => _error = '$e'),
          onDone: () {
            if (mounted) setState(() => _scanning = false);
          },
        );
  }

  Future<void> _connect(ScannedDevice d) async {
    await _scanSub?.cancel();
    setState(() => _scanning = false);
    final device = ref.read(deviceServiceProvider);
    try {
      await device.connect(d);
      await ref.read(settingsProvider.notifier).rememberDevice(d.mac, d.name);
      ref.invalidate(batteryProvider);
      HapticFeedback.heavyImpact();
      unawaited(ref.read(syncProvider.notifier).run(days: 7));
    } catch (e) {
      ref.read(deviceLogProvider.notifier).add('✖ เชื่อมต่อไม่สำเร็จ: $e');
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final conn = ref.watch(connectionProvider).value ?? const DeviceConnection();
    final useMock = ref.watch(useMockProvider);
    final c = context.colors;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 32),
        children: [
          ScreenHeader(
            title: 'เชื่อมสายรัด',
            subtitle: conn.isConnected ? 'เชื่อมต่อแล้ว' : 'HBand / Veepoo',
            leading: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.chevron_left_rounded, size: 28),
            ),
          ),
          const SizedBox(height: 8),
          // พรีวิวบนเว็บไม่มีบลูทูธ → ใช้สายรัดจำลอง (บนมือถือ/แท็บเล็ตใช้สายรัดจริงเสมอ)
          if (useMock)
            GlassCard(
              child: Text(
                'พรีวิวบนเบราว์เซอร์ใช้สายรัดจำลอง — ติดตั้งแอปบน Android เพื่อเชื่อมสายรัดจริง',
                style: context.text.bodySmall?.copyWith(color: c.muted),
              ),
            ),
          const SizedBox(height: 16),
          if (conn.isConnected)
            _ConnectedCard(conn: conn)
          else ...[
            _ScanHero(scanning: _scanning, phase: conn.phase, onScan: _scan),
            if (conn.phase == ConnectionPhase.verifying)
              const _Hint(icon: Icons.touch_app_rounded, text: 'ถ้าสายรัดขึ้นหน้าต่างยืนยัน ให้กดยืนยันบนสายรัด'),
            if (conn.phase == ConnectionPhase.failed && conn.message != null)
              _Hint(icon: Icons.error_outline_rounded, text: conn.message!, color: Colors.redAccent),
            if (_error != null) _Hint(icon: Icons.error_outline_rounded, text: _error!, color: Colors.redAccent),
            if (_found.isNotEmpty) const SectionTitle('อุปกรณ์ที่พบ'),
            for (final d in _found)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassCard(
                  onTap: conn.phase == ConnectionPhase.connecting || conn.phase == ConnectionPhase.verifying
                      ? null
                      : () => _connect(d),
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      GradientIcon(icon: Icons.watch_rounded, colors: c.accentGradient, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(d.name, style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                            Text(d.mac, style: context.text.labelSmall?.copyWith(color: c.muted)),
                          ],
                        ),
                      ),
                      _SignalBars(rssi: d.rssi),
                      const SizedBox(width: 8),
                      if (conn.mac == d.mac &&
                          (conn.phase == ConnectionPhase.connecting || conn.phase == ConnectionPhase.verifying))
                        const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      else
                        Icon(Icons.link_rounded, color: c.muted),
                    ],
                  ),
                ).animate().fadeIn(duration: 300.ms).slideX(begin: 0.1, end: 0),
              ),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 46)),
            onPressed: () => DiagnosticsScreen.open(context),
            icon: const Icon(Icons.bug_report_outlined, size: 20),
            label: const Text('ตรวจสอบสายรัด / ดู log (สำหรับทดสอบ)'),
          ),
          const SectionTitle('เคล็ดลับ'),
          GlassCard(
            child: Text(
              '1. เปิดบลูทูธ แล้ววางสายรัดใกล้โทรศัพท์\n'
              '2. ปิดแอปของสายรัดก่อน (ต่อพร้อมกันสองแอปไม่ได้)\n'
              '3. กด "ค้นหาสายรัด" แล้วเลือกสายรัดของคุณ\n'
              'รหัสเริ่มต้นของสายรัด Veepoo คือ 0000',
              style: context.text.bodySmall?.copyWith(color: c.muted, height: 1.7),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanHero extends StatelessWidget {
  const _ScanHero({required this.scanning, required this.phase, required this.onScan});
  final bool scanning;
  final ConnectionPhase phase;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final busy = phase == ConnectionPhase.connecting || phase == ConnectionPhase.verifying;
    final label = switch (phase) {
      ConnectionPhase.connecting => 'กำลังเชื่อมต่อ…',
      ConnectionPhase.verifying => 'กำลังยืนยันรหัสอุปกรณ์…',
      _ => scanning ? 'กำลังค้นหาสายรัดใกล้คุณ…' : 'ยังไม่ได้เชื่อมสายรัด',
    };
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Column(
        children: [
          SizedBox(
            width: 180,
            height: 180,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (scanning || busy) ...[
                  _RadarSweep(color: c.accent),
                  for (var i = 0; i < 3; i++)
                    Container(
                          width: 180,
                          height: 180,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: c.accent.withValues(alpha: 0.4), width: 1.5),
                          ),
                        )
                        .animate(onPlay: (ctl) => ctl.repeat(), delay: (i * 600).ms)
                        .scaleXY(begin: 0.3, end: 1, duration: 1800.ms)
                        .fadeOut(duration: 1800.ms),
                ],
                GradientIcon(icon: Icons.watch_rounded, colors: c.accentGradient, size: 72),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(label, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: scanning || busy ? null : onScan,
            icon: const Icon(Icons.bluetooth_searching_rounded),
            label: Text(scanning ? 'กำลังค้นหา…' : 'ค้นหาสายรัด'),
          ),
        ],
      ),
    );
  }
}

class _RadarSweep extends StatelessWidget {
  const _RadarSweep({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 180,
    height: 180,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: SweepGradient(
        colors: [color.withValues(alpha: 0), color.withValues(alpha: 0.35), color.withValues(alpha: 0)],
        stops: const [0.0, 0.12, 0.13],
      ),
    ),
  ).animate(onPlay: (c) => c.repeat()).rotate(duration: 2.seconds);
}

class _ConnectedCard extends ConsumerWidget {
  const _ConnectedCard({required this.conn});
  final DeviceConnection conn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final battery = ref.watch(batteryProvider).value;
    final sync = ref.watch(syncProvider);
    final lastSync = ref.watch(settingsProvider).value?.lastSync;
    return GlassCard(
      tint: c.accent,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            children: [
              ScoreRing(
                value: (battery ?? 0) / 100,
                colors: c.accentGradient,
                size: 84,
                stroke: 8,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(battery == null ? '--' : '$battery', style: numberStyle(22)),
                    Text('% แบต', style: context.text.labelSmall?.copyWith(color: c.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.check_circle_rounded, size: 16, color: c.accent),
                        const SizedBox(width: 6),
                        Text('เชื่อมต่อแล้ว', style: context.text.labelMedium?.copyWith(color: c.accent)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(conn.name ?? 'สายรัด', style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                    Text(
                      '${conn.mac ?? ''}${conn.firmware == null ? '' : ' · fw ${conn.firmware}'}',
                      style: context.text.labelSmall?.copyWith(color: c.muted),
                    ),
                    if (lastSync != null)
                      Text(
                        'sync ล่าสุด ${TimeOfDay.fromDateTime(lastSync).format(context)}',
                        style: context.text.labelSmall?.copyWith(color: c.muted),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (sync.running)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(value: sync.progress > 0 ? sync.progress : null, color: c.accent),
            ),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: sync.running ? null : () => ref.read(syncProvider.notifier).run(days: 7),
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('Sync 7 วัน'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 52)),
                onPressed: () {
                  userDisconnected = true;
                  ref.read(deviceServiceProvider).disconnect();
                },
                child: const Text('ตัดการเชื่อมต่อ'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SignalBars extends StatelessWidget {
  const _SignalBars({required this.rssi});
  final int rssi;

  @override
  Widget build(BuildContext context) {
    final level = rssi > -55
        ? 4
        : rssi > -67
        ? 3
        : rssi > -80
        ? 2
        : 1;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 1; i <= 4; i++)
          Container(
            width: 4,
            height: 4.0 + i * 3,
            margin: const EdgeInsets.only(left: 2),
            decoration: BoxDecoration(
              color: i <= level ? context.colors.accent : context.colors.cardBorder,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text, this.color});
  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Row(
      children: [
        Icon(icon, size: 18, color: color ?? context.colors.accent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: context.text.bodySmall?.copyWith(color: color)),
        ),
      ],
    ),
  );
}
