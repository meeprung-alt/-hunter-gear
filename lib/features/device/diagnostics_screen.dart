import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../../data/device/device_service.dart';
import '../../data/models/health_models.dart';
import '../../providers.dart';

/// หน้า "ตรวจสอบสายรัด" — ใช้ตอนทดลองกับสายรัดจริง
/// ดูสถานะเครื่อง ทดสอบทีละขั้น และคัดลอก log ของ SDK ไปส่งให้นักพัฒนา
class DiagnosticsScreen extends ConsumerStatefulWidget {
  const DiagnosticsScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: GradientBackground(child: DiagnosticsScreen())),
    ),
  );

  @override
  ConsumerState<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends ConsumerState<DiagnosticsScreen> {
  Map<String, Object?>? _diag;
  String? _busy;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  DeviceService get _device => ref.read(deviceServiceProvider);
  DeviceLogNotifier get _log => ref.read(deviceLogProvider.notifier);

  Future<void> _refresh() async {
    try {
      final d = await _device.diagnostics();
      if (mounted) setState(() => _diag = d);
    } catch (e) {
      _log.add('✖ อ่านสถานะเครื่องไม่ได้: $e');
    }
  }

  /// รันขั้นทดสอบหนึ่งขั้น พร้อมบันทึกผลลง log
  Future<void> _step(String name, Future<String> Function() action) async {
    if (_busy != null) return;
    setState(() => _busy = name);
    _log.add('▶ ทดสอบ: $name');
    try {
      final result = await action().timeout(const Duration(seconds: 90));
      _log.add('✔ $name: $result');
    } on TimeoutException {
      _log.add('✖ $name: หมดเวลา (90 วินาที) — สายรัดไม่ตอบ');
    } catch (e) {
      _log.add('✖ $name: $e');
    } finally {
      if (mounted) setState(() => _busy = null);
      unawaited(_refresh());
    }
  }

  Future<String> _measureHr() async {
    final completer = Completer<String>();
    double? last;
    late StreamSubscription<LiveReading> sub;
    sub = _device.measure(MetricType.heartRate).listen((r) {
      if (r.error != null && !completer.isCompleted) completer.complete('ผิดพลาด ${r.error}');
      if (r.value != null) last = r.value;
    });
    final timer = Timer(const Duration(seconds: 25), () {
      if (!completer.isCompleted) completer.complete(last == null ? 'ไม่ได้ค่า' : 'HR ${last!.toStringAsFixed(0)} bpm');
    });
    try {
      return await completer.future;
    } finally {
      timer.cancel();
      await sub.cancel();
      await _device.stopMeasure(MetricType.heartRate);
    }
  }

  Future<void> _copy() async {
    final d = _diag ?? const {};
    final conn = _device.current;
    final header = [
      'Hunter Gear · ตรวจสอบสายรัด · ${DateTime.now()}',
      'มือถือ: ${d['model']} · Android ${d['android']} (API ${d['sdkInt']})',
      'บลูทูธ: ${d['bluetoothOn']} · Location: ${d['locationOn']} · ต้องใช้ Location: ${d['locationRequired']}',
      'สายรัด: ${conn.name ?? '-'} ${conn.mac ?? ''} · ${conn.phase.name} · fw ${conn.firmware ?? '-'} · เก็บย้อนหลัง ${d['watchDay']} วัน',
      '----',
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: '$header\n${_log.export()}'));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('คัดลอก log แล้ว — วางส่งให้นักพัฒนาได้เลย')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final logs = ref.watch(deviceLogProvider);
    final conn = ref.watch(connectionProvider).value ?? const DeviceConnection();
    final useMock = ref.watch(useMockProvider);
    final d = _diag;

    ref.listen(deviceLogProvider, (_, __) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    });

    Widget status(String label, bool? ok, {String? okText, String? badText}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            ok == null
                ? Icons.help_outline_rounded
                : ok
                ? Icons.check_circle_rounded
                : Icons.cancel_rounded,
            size: 18,
            color: ok == null
                ? context.hh.muted
                : ok
                ? context.hh.green
                : context.hh.amber,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: context.text.bodySmall)),
          Text(
            ok == null ? '-' : (ok ? okText ?? 'ปกติ' : badText ?? 'ไม่พร้อม'),
            style: context.text.bodySmall?.copyWith(color: context.hh.muted),
          ),
        ],
      ),
    );

    final connected = conn.isConnected;
    Widget testButton(String label, IconData icon, Future<String> Function() action, {bool needConnected = true}) =>
        OutlinedButton.icon(
          onPressed: _busy != null || (needConnected && !connected) ? null : () => _step(label, action),
          icon: _busy == label
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(icon, size: 18),
          label: Text(label),
        );

    final locationRequired = d?['locationRequired'] == true;

    return SafeArea(
      child: Column(
        children: [
          ScreenHeader(
            title: 'ตรวจสอบสายรัด',
            subtitle: useMock ? 'โหมดเดโม (ข้อมูลจำลอง)' : 'Veepoo SDK · สายรัดจริง',
            leading: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.chevron_left_rounded, size: 28),
            ),
            trailing: IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh_rounded, size: 22)),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
              children: [
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        d == null ? 'กำลังอ่านสถานะ…' : '${d['model']} · Android ${d['android']}',
                        style: context.text.titleSmall,
                      ),
                      const SizedBox(height: 6),
                      status('บลูทูธของโทรศัพท์', d?['bluetoothOn'] as bool?, okText: 'เปิด', badText: 'ปิดอยู่'),
                      if (locationRequired)
                        status(
                          'Location (Android 11 ลงไปต้องเปิด)',
                          d?['locationOn'] as bool?,
                          okText: 'เปิด',
                          badText: 'ปิดอยู่',
                        ),
                      status('เชื่อมสายรัด', connected, okText: conn.name ?? 'เชื่อมแล้ว', badText: 'ยังไม่เชื่อม'),
                      if (connected && conn.firmware != null)
                        status('เฟิร์มแวร์ / เก็บย้อนหลัง', true, okText: '${conn.firmware} · ${d?['watchDay']} วัน'),
                      if (d?['bluetoothOn'] == false) ...[
                        const SizedBox(height: 6),
                        FilledButton(
                          onPressed: () async {
                            await _device.requestEnableBluetooth();
                            await Future<void>.delayed(const Duration(seconds: 2));
                            await _refresh();
                          },
                          child: const Text('เปิดบลูทูธ'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'ทดสอบทีละขั้น'.toUpperCase(),
                  style: labelCaps(color: context.hh.muted, forText: 'ไทย'),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    testButton(
                      'อ่านแบตเตอรี่',
                      Icons.battery_std_rounded,
                      () async => '${await _device.readBattery() ?? '-'}%',
                    ),
                    testButton('ส่งข้อมูลส่วนตัว', Icons.person_rounded, () async {
                      await _device.syncProfile(ref.read(profileProvider));
                      return 'สำเร็จ';
                    }),
                    testButton('ซิงก์ข้อมูล', Icons.sync_rounded, () async {
                      await ref.read(syncProvider.notifier).run(days: 7);
                      return ref.read(syncProvider).error ?? 'ดูรายละเอียดใน log';
                    }),
                    testButton('วัดหัวใจ 25 วิ', Icons.favorite_rounded, _measureHr),
                  ],
                ),
                if (!connected)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'เชื่อมสายรัดก่อน แล้วปุ่มทดสอบจะกดได้',
                      style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                    ),
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text('LOG (${logs.length})', style: labelCaps(color: context.hh.muted)),
                    ),
                    TextButton(onPressed: _log.clear, child: const Text('ล้าง')),
                    const SizedBox(width: 4),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(40, 38)),
                      onPressed: _copy,
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('คัดลอก log'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  height: 320,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12)),
                  child: logs.isEmpty
                      ? Center(
                          child: Text(
                            'ยังไม่มี log — ลองค้นหาหรือเชื่อมสายรัด',
                            style: context.text.labelSmall?.copyWith(color: context.hh.muted),
                          ),
                        )
                      : ListView.builder(
                          controller: _scroll,
                          itemCount: logs.length,
                          itemBuilder: (_, i) {
                            final l = logs[i];
                            final color = l.text.contains('✖')
                                ? Colors.redAccent
                                : l.text.contains('⚠')
                                ? context.hh.amber
                                : l.text.contains('✔')
                                ? context.hh.green
                                : context.hh.soft;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: '${l.hms}  ',
                                      style: TextStyle(color: context.hh.muted),
                                    ),
                                    TextSpan(
                                      text: l.text,
                                      style: TextStyle(color: color),
                                    ),
                                  ],
                                ),
                                style: const TextStyle(fontSize: 11.5, height: 1.35, fontFamily: 'monospace'),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
