import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:material_ui/material_ui.dart' show Icons;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ai/ai_coach_service.dart';
import 'ai/claude_client.dart';
import 'assistant/assistant_service.dart';
import 'core/game/game_fx.dart';
import 'core/theme/app_theme.dart' show HH;
import 'data/db/health_db.dart';
import 'data/db/health_store.dart';
import 'data/device/device_service.dart';
import 'data/device/mock_device_service.dart';
import 'data/device/veepoo_device_service.dart';
import 'data/health_repository.dart';
import 'data/health_summary.dart';
import 'data/hunter_logic.dart';
import 'data/quest_store.dart';
import 'data/models/health_models.dart';
import 'data/settings_store.dart';
import 'data/sleep_analysis.dart';

// ------------------------------------------------------------------ settings

final settingsStoreProvider = Provider((_) => SettingsStore());

class SettingsNotifier extends AsyncNotifier<AppSettings> {
  SettingsStore get _store => ref.read(settingsStoreProvider);

  @override
  Future<AppSettings> build() => _store.load();

  AppSettings get _now => state.value ?? const AppSettings();

  Future<void> saveProfile(UserProfile p) async {
    await _store.saveProfile(p);
    state = AsyncData(_now.copyWith(profile: p));
  }

  Future<void> saveApiKey(String key) async {
    await _store.saveApiKey(key);
    state = AsyncData(
      AppSettings(
        profile: _now.profile,
        apiKey: key.trim().isEmpty ? null : key.trim(),
        useMock: _now.useMock,
        lastDeviceMac: _now.lastDeviceMac,
        lastDeviceName: _now.lastDeviceName,
        lastSync: _now.lastSync,
      ),
    );
  }

  Future<void> setUseMock(bool v) async {
    await _store.saveUseMock(v);
    state = AsyncData(_now.copyWith(useMock: v));
  }

  Future<void> rememberDevice(String mac, String name) async {
    await _store.saveLastDevice(mac, name);
    state = AsyncData(_now.copyWith(lastDeviceMac: mac, lastDeviceName: name));
  }

  Future<void> markSynced() async {
    final t = DateTime.now();
    await _store.saveLastSync(t);
    state = AsyncData(_now.copyWith(lastSync: t));
  }
}

final settingsProvider = AsyncNotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

final profileProvider = Provider<UserProfile>(
  (ref) => ref.watch(settingsProvider).value?.profile ?? const UserProfile(),
);

// ------------------------------------------------------------------ device + data

/// สายรัดจำลองใช้เฉพาะพรีวิวบนเว็บ (เบราว์เซอร์ไม่มีบลูทูธ) — บนมือถือ/แท็บเล็ตใช้สายรัดจริงเสมอ
final useMockProvider = Provider<bool>((ref) => kIsWeb);

final deviceServiceProvider = Provider<DeviceService>((ref) {
  final DeviceService service = ref.watch(useMockProvider) ? MockDeviceService() : VeepooDeviceService();
  ref.onDispose(service.dispose);
  return service;
});

final connectionProvider = StreamProvider<DeviceConnection>((ref) async* {
  final device = ref.watch(deviceServiceProvider);
  yield device.current;
  yield* device.connection;
});

final batteryProvider = FutureProvider<int?>((ref) async {
  final conn = ref.watch(connectionProvider).value;
  if (conn == null || !conn.isConnected) return null;
  return ref.read(deviceServiceProvider).readBattery();
});

/// มือถือ: SQLite · เว็บ (พรีวิวบน PC): เก็บในหน่วยความจำ
final dbProvider = FutureProvider<HealthStore>((ref) async {
  if (kIsWeb) return MemoryHealthStore();
  final db = await HealthDb.open();
  // ลบข้อมูลจำลองที่ค้างจากเวอร์ชันที่ยังมีโหมดเดโม (ทำครั้งเดียว)
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool('demo_data_purged_v1') != true) {
    await db.clear();
    await prefs.setBool('demo_data_purged_v1', true);
  }
  return db;
});

final repositoryProvider = FutureProvider<HealthRepository>(
  (ref) async => HealthRepository(await ref.watch(dbProvider.future)),
);

final dashboardProvider = FutureProvider<DashboardData>((ref) async {
  final repo = await ref.watch(repositoryProvider.future);
  return repo.dashboard(ref.watch(profileProvider));
});

/// ข้อความสรุปสุขภาพสำหรับส่งให้ AI
final aiContextProvider = FutureProvider<String>((ref) async {
  final data = await ref.watch(dashboardProvider.future);
  return HealthSummarizer.buildAiContext(ref.watch(profileProvider), data.days, score: data.score);
});

// ------------------------------------------------------------------ sync

/// true ระหว่างบันทึกกิจกรรม (RecordNotifier ตั้งค่า) — งดซิงก์อัตโนมัติ
bool workoutRecording = false;

class SyncState {
  const SyncState({this.running = false, this.progress = 0, this.error});
  final bool running;
  final double progress;
  final String? error;
}

class SyncNotifier extends Notifier<SyncState> {
  @override
  SyncState build() => const SyncState();

  /// [loot] = แสดงป้าย "ได้ของ" แบบเกมเมื่อซิงก์เสร็จ (เฉพาะตอนผู้ใช้กดเอง ไม่ใช่ซิงก์อัตโนมัติ)
  Future<void> run({int days = 3, bool loot = false}) async {
    if (state.running) return;
    // ระหว่างบันทึกกิจกรรม สายรัดกำลังวัดหัวใจสด — ซิงก์ทีหลัง ไม่ให้คำสั่งชนกัน
    if (workoutRecording) return;
    state = const SyncState(running: true);
    final log = ref.read(deviceLogProvider.notifier);
    log.add('— เริ่มซิงก์ $days วัน —');
    // พักวัดหัวใจสดระหว่างซิงก์ — คำสั่งอ่านข้อมูลกับการวัดสดจะชนกันบนสายรัด
    final live = ref.read(liveVitalsProvider.notifier);
    await live.pause();
    try {
      final device = ref.read(deviceServiceProvider);
      final repo = await ref.read(repositoryProvider.future);
      if (!device.current.isConnected && !ref.read(useMockProvider)) {
        throw StateError('ยังไม่ได้เชื่อมสายรัด');
      }
      await device.syncProfile(ref.read(profileProvider));
      final b = await repo.sync(
        device,
        days: days,
        onProgress: (p) {
          if (ref.mounted) state = SyncState(running: true, progress: p);
        },
      );
      await ref.read(settingsProvider.notifier).markSynced();
      ref.invalidate(dashboardProvider);
      final byType = <String, int>{};
      for (final s in b.samples) {
        byType[s.type.label] = (byType[s.type.label] ?? 0) + 1;
      }
      log.add(
        '✔ ซิงก์เสร็จ: ${byType.entries.map((e) => '${e.key} ${e.value}').join(', ')}'
        ' · การนอน ${b.sleep.length} คืน · ก้าว ${b.activity.length} วัน',
      );
      if (loot) {
        final hr = b.samples.where((x) => x.type == MetricType.heartRate).length;
        final items = [
          if (b.activity.isNotEmpty) 'ก้าว ${b.activity.length} วัน',
          if (b.sleep.isNotEmpty) 'การนอน ${b.sleep.length} คืน',
          if (hr > 0) 'หัวใจ $hr จุด',
        ];
        GameFx.toast(
          'ซิงก์สำเร็จ!',
          subtitle: items.isEmpty ? 'ไม่มีข้อมูลใหม่' : items.join(' · '),
          color: HH.cyan,
          icon: Icons.inventory_2_rounded,
        );
      }
      // ตั้งปลุกในเครื่องซ้ำ + ปลุกสำรองในสายรัด (ระหว่างที่การวัดสดยังพักอยู่)
      if (ref.mounted) await ref.read(assistantProvider.notifier).afterSync();
      if (ref.mounted) state = const SyncState();
    } catch (e) {
      log.add('✖ ซิงก์ล้มเหลว: $e');
      if (ref.mounted) state = SyncState(error: e.toString());
    } finally {
      live.resume();
    }
  }
}

final syncProvider = NotifierProvider<SyncNotifier, SyncState>(SyncNotifier.new);

// ------------------------------------------------------------------ AI

final coachProvider = Provider<AiCoachService?>((ref) {
  final key = ref.watch(settingsProvider).value?.apiKey;
  if (key == null || key.isEmpty) return null;
  final client = ClaudeClient(apiKey: key);
  ref.onDispose(client.close);
  return AiCoachService(client);
});

class InsightNotifier extends Notifier<AsyncValue<DailyInsight?>> {
  @override
  AsyncValue<DailyInsight?> build() => const AsyncData(null);

  Future<void> generate() async {
    final coach = ref.read(coachProvider);
    if (coach == null) {
      state = AsyncError(StateError('ใส่ Claude API key ในหน้าตั้งค่าก่อน'), StackTrace.current);
      return;
    }
    state = const AsyncLoading();
    try {
      final ctx = await ref.read(aiContextProvider.future);
      final insight = await coach.dailyInsight(ctx);
      if (ref.mounted) state = AsyncData(insight);
    } catch (e, st) {
      if (ref.mounted) state = AsyncError(e, st);
    }
  }
}

final insightProvider = NotifierProvider<InsightNotifier, AsyncValue<DailyInsight?>>(InsightNotifier.new);

class ChatMessage {
  const ChatMessage({required this.role, required this.text, this.streaming = false, this.error = false});
  final String role;
  final String text;
  final bool streaming;
  final bool error;

  ChatMessage copyWith({String? text, bool? streaming, bool? error}) => ChatMessage(
    role: role,
    text: text ?? this.text,
    streaming: streaming ?? this.streaming,
    error: error ?? this.error,
  );
}

class ChatNotifier extends Notifier<List<ChatMessage>> {
  StreamSubscription<ClaudeEvent>? _sub;

  @override
  List<ChatMessage> build() {
    ref.onDispose(() => _sub?.cancel());
    return const [];
  }

  bool get busy => state.isNotEmpty && state.last.streaming;

  void _updateLast(ChatMessage Function(ChatMessage) f) {
    if (state.isEmpty) return;
    state = [...state.sublist(0, state.length - 1), f(state.last)];
  }

  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || busy) return;
    final coach = ref.read(coachProvider);
    state = [
      ...state,
      ChatMessage(role: 'user', text: trimmed),
      const ChatMessage(role: 'assistant', text: '', streaming: true),
    ];
    if (coach == null) {
      _updateLast(
        (m) => m.copyWith(
          text: 'ยังไม่ได้ตั้งค่า Claude API key — ไปที่แท็บ "ตั้งค่า" เพื่อใส่ key ก่อนนะ',
          streaming: false,
          error: true,
        ),
      );
      return;
    }

    // ส่งเฉพาะข้อความที่สำเร็จ (ไม่รวม error) เป็นประวัติ
    final history = [
      for (final m in state.sublist(0, state.length - 1))
        if (!m.error && m.text.isNotEmpty) ChatTurn(m.role, m.text),
    ];

    final String ctx;
    try {
      ctx = await ref.read(aiContextProvider.future);
    } catch (e) {
      _updateLast((m) => m.copyWith(text: 'อ่านข้อมูลสุขภาพไม่สำเร็จ: $e', streaming: false, error: true));
      return;
    }

    final buffer = StringBuffer();
    _sub = coach
        .chat(ctx, history)
        .listen(
          (ev) {
            switch (ev) {
              case TextDelta(:final text):
                buffer.write(text);
                _updateLast((m) => m.copyWith(text: buffer.toString()));
              case MessageStop(:final reason) when reason == 'refusal':
                _updateLast(
                  (m) => m.copyWith(
                    text: '${buffer.toString()}\n\n_ขออภัย AI ไม่สามารถตอบคำถามนี้ได้ ลองถามใหม่ในอีกมุมหนึ่ง_',
                    error: buffer.isEmpty,
                  ),
                );
              case MessageStop():
                break;
              case StreamError(:final message):
                _updateLast((m) => m.copyWith(text: 'เกิดข้อผิดพลาด: $message', error: true));
            }
          },
          onError: (Object e) {
            _updateLast((m) => m.copyWith(text: e.toString(), streaming: false, error: true));
          },
          onDone: () => _updateLast((m) => m.copyWith(streaming: false)),
        );
  }

  void stop() {
    _sub?.cancel();
    _updateLast((m) => m.copyWith(streaming: false));
  }

  void clear() {
    _sub?.cancel();
    state = const [];
  }
}

final chatProvider = NotifierProvider<ChatNotifier, List<ChatMessage>>(ChatNotifier.new);

// ------------------------------------------------------------------ navigation

class TabNotifier extends Notifier<int> {
  static const health = 0, events = 1, quest = 2, coach = 3, settings = 4;

  @override
  int build() => health;

  void go(int tab) => state = tab;
}

final tabProvider = NotifierProvider<TabNotifier, int>(TabNotifier.new);

// ------------------------------------------------------------------ quests

class QuestState {
  const QuestState({required this.quests, required this.coins});
  final List<QuestStatus> quests;
  final int coins;
  int get claimable => HunterLogic.claimableCoins(quests);
}

/// ภารกิจของวันนี้ (รีเซ็ตเที่ยงคืนตามเวลาเครื่อง)
/// ⚠️ ตอนนี้ตรวจและจ่ายเหรียญในเครื่อง — เมื่อต่อ GO HUNTER ต้องให้เซิร์ฟเวอร์ตรวจซ้ำ (POST /health/quest/claim)
class QuestNotifier extends AsyncNotifier<QuestState> {
  final _store = QuestStore();

  @override
  Future<QuestState> build() async {
    final dash = await ref.watch(dashboardProvider.future);
    final today = DateTime.now();
    return QuestState(
      quests: HunterLogic.questStatus(dash.today, await _store.claimed(today)),
      coins: await _store.coins(),
    );
  }

  /// รับรางวัลทุกภารกิจที่สำเร็จแต่ยังไม่กดรับ — คืนจำนวนเหรียญที่ได้
  Future<int> claimAll() async {
    final s = state.value;
    if (s == null) return 0;
    final ready = s.quests.where((q) => q.done && !q.claimed).toList();
    if (ready.isEmpty) return 0;
    final gained = ready.fold(0, (a, q) => a + q.def.reward);
    await _store.claim(DateTime.now(), ready.map((q) => q.def.id), gained);
    ref.invalidateSelf();
    return gained;
  }
}

final questProvider = AsyncNotifierProvider<QuestNotifier, QuestState>(QuestNotifier.new);

/// HR ราย 5–30 นาทีของวันนี้ (กราฟในจอ Health Monitor) — โหลดใหม่ทุกครั้งที่ dashboard รีเฟรช
final todayHrProvider = FutureProvider<List<HealthSample>>((ref) async {
  await ref.watch(dashboardProvider.future);
  final repo = await ref.watch(repositoryProvider.future);
  return repo.intraday(MetricType.heartRate, DateTime.now());
});

// ------------------------------------------------------------------ device log (หน้า "ตรวจสอบสายรัด")

class LogLine {
  const LogLine(this.time, this.text);
  final DateTime time;
  final String text;

  String get hms =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';
}

/// เก็บ log ล่าสุด 400 บรรทัด จาก SDK และจากแอปเอง
class DeviceLogNotifier extends Notifier<List<LogLine>> {
  static const _max = 400;

  @override
  List<LogLine> build() {
    final sub = ref.watch(deviceServiceProvider).logs.listen(add);
    ref.onDispose(sub.cancel);
    return const [];
  }

  void add(String text) {
    final next = [...state, LogLine(DateTime.now(), text)];
    state = next.length > _max ? next.sublist(next.length - _max) : next;
  }

  void clear() => state = const [];

  String export() => state.map((l) => '${l.hms} ${l.text}').join('\n');
}

final deviceLogProvider = NotifierProvider<DeviceLogNotifier, List<LogLine>>(DeviceLogNotifier.new);

// ------------------------------------------------------------------ auto reconnect

/// เปิดแอปแล้วต่อสายรัดเครื่องล่าสุดให้อัตโนมัติ (เฉพาะสายรัดจริง) แล้วซิงก์
/// ผู้ใช้กดตัดการเชื่อมต่อเอง → ไม่เชื่อมอัตโนมัติอีกจนกว่าจะเปิดแอปใหม่
bool userDisconnected = false;

final autoReconnectProvider = FutureProvider<void>((ref) async {
  // ทำครั้งเดียวตอนเปิดแอป — ใช้ read ไม่ใช่ watch เพื่อไม่ให้รันซ้ำเมื่อการตั้งค่าเปลี่ยน
  // (รันซ้อนกับการเชื่อม/ตัดที่ค้างอยู่ทำให้ SDK ค้างและค้นหาสายรัดไม่เจอ)
  if (ref.read(useMockProvider) || userDisconnected) return;
  final s = await ref.read(settingsProvider.future);
  final mac = s.lastDeviceMac;
  if (mac == null || mac.isEmpty) return;
  final device = ref.read(deviceServiceProvider);
  if (device.current.isConnected) return;
  final log = ref.read(deviceLogProvider.notifier);
  log.add('เชื่อมสายรัดล่าสุดอัตโนมัติ: ${s.lastDeviceName ?? ''} ($mac)');
  try {
    await device.connect(ScannedDevice(name: s.lastDeviceName ?? 'สายรัด', mac: mac, rssi: 0));
    ref.invalidate(batteryProvider);
    await ref.read(syncProvider.notifier).run(days: 3);
  } catch (e) {
    log.add('✖ เชื่อมอัตโนมัติไม่สำเร็จ: $e (ไปที่ "ค้นหาสายรัด" เพื่อเชื่อมเอง)');
  }
});

// ------------------------------------------------------------------ live vitals (เรียลไทม์)

class LiveVitals {
  const LiveVitals({this.hr, this.at, this.active = false});

  /// หัวใจล่าสุดจากการวัดต่อเนื่อง
  final double? hr;
  final DateTime? at;

  /// กำลังวัดสดอยู่หรือไม่
  final bool active;

  /// ค่าถือว่าสดถ้าได้มาภายใน 15 วินาที
  bool get fresh => at != null && DateTime.now().difference(at!) < const Duration(seconds: 15);
}

/// โหมดเรียลไทม์: วัดหัวใจต่อเนื่อง + ซิงก์ค่าอื่นทุก 5 นาที
/// ทำงานเฉพาะเมื่อแอปอยู่หน้าจอ และอยู่แท็บ Health/Monitor — พักระหว่างวัดเอง/ซิงก์ เพื่อไม่ให้คำสั่งชนกัน
class LiveVitalsNotifier extends Notifier<LiveVitals> {
  StreamSubscription<LiveReading>? _sub;
  Timer? _syncTimer;
  Timer? _retry;
  DeviceService? _device;
  int _pauses = 0;
  bool _foreground = true;

  static const syncEvery = Duration(minutes: 5);

  @override
  LiveVitals build() {
    final listener = AppLifecycleListener(
      onResume: () {
        _foreground = true;
        _evaluate();
      },
      onInactive: () {
        _foreground = false;
        _evaluate();
      },
      onHide: () {
        _foreground = false;
        _evaluate();
      },
    );
    ref.listen(tabProvider, (_, __) => _evaluate());
    ref.listen(connectionProvider, (_, __) => _evaluate());
    ref.onDispose(() {
      listener.dispose();
      _teardown();
    });
    Future.microtask(_evaluate);
    return const LiveVitals();
  }

  bool get _wanted {
    final tab = ref.read(tabProvider);
    final connected = ref.read(deviceServiceProvider).current.isConnected || ref.read(useMockProvider);
    return _foreground && _pauses == 0 && connected && tab == TabNotifier.health /* หน้า Monitor เปิดซ้อนจากแท็บ Health */;
  }

  void _evaluate() {
    if (!ref.mounted) return;
    if (_wanted) {
      _startHr();
      _syncTimer ??= Timer.periodic(syncEvery, (_) => ref.read(syncProvider.notifier).run(days: 1));
    } else {
      _stopHr();
      if (_pauses == 0) {
        _syncTimer?.cancel();
        _syncTimer = null;
      }
    }
  }

  void _startHr() {
    if (_sub != null) return;
    final device = ref.read(deviceServiceProvider);
    _device = device;
    state = LiveVitals(hr: state.hr, at: state.at, active: true);
    _sub = device.measure(MetricType.heartRate).listen((r) {
      if (r.value != null && r.value! > 0) {
        state = LiveVitals(hr: r.value, at: DateTime.now(), active: true);
      }
      // สายรัดจำลองจบการวัดเอง / สายรัดจริงอาจหยุดเมื่อแบตต่ำ → เริ่มใหม่ภายหลัง
      if (r.done || r.error != null) _restartLater(r.error != null ? 30 : 1);
    }, onError: (Object _) => _restartLater(30));
  }

  void _restartLater(int seconds) {
    _stopHr();
    _retry?.cancel();
    _retry = Timer(Duration(seconds: seconds), _evaluate);
  }

  Future<void> _stopHr() async {
    final sub = _sub;
    if (sub == null) return;
    _sub = null;
    await sub.cancel();
    try {
      await _device?.stopMeasure(MetricType.heartRate);
    } catch (_) {}
    if (ref.mounted) state = LiveVitals(hr: state.hr, at: state.at, active: false);
  }

  /// พักการวัดสด (ระหว่างวัดเอง/ซิงก์) — เรียก resume() เมื่อเสร็จ
  Future<void> pause() async {
    _pauses++;
    await _stopHr();
  }

  void resume() {
    if (_pauses > 0) _pauses--;
    _evaluate();
  }

  void _teardown() {
    _retry?.cancel();
    _syncTimer?.cancel();
    _sub?.cancel();
    _device?.stopMeasure(MetricType.heartRate).catchError((_) {});
  }
}

final liveVitalsProvider = NotifierProvider<LiveVitalsNotifier, LiveVitals>(LiveVitalsNotifier.new);

// ------------------------------------------------------------------ band capabilities / settings

/// ความสามารถและการตั้งค่าที่สายรัดรายงาน (อ่านใหม่เมื่อเชื่อมต่อ)
final bandCapabilitiesProvider = FutureProvider<Map<String, Object?>>((ref) async {
  final conn = ref.watch(connectionProvider).value;
  final device = ref.read(deviceServiceProvider);
  if (!(conn?.isConnected ?? false) && !ref.read(useMockProvider)) return const {};
  try {
    return await device.capabilities();
  } catch (_) {
    return const {};
  }
});

/// การนอนแบบละเอียด (สวิตช์ PPG ในสายรัด) เปิดอยู่หรือไม่ — null = ไม่ทราบ/ไม่รองรับ
final preciseSleepOnProvider = Provider<bool?>((ref) {
  final caps = ref.watch(bandCapabilitiesProvider).value ?? const {};
  final v = caps['setting.ppg'];
  if (v == null) return null;
  return v == 'SUPPORT_OPEN';
});

Future<void> setBandToggle(WidgetRef ref, String name, bool on) async {
  await ref.read(deviceServiceProvider).setBandToggle(name, on);
  ref.invalidate(bandCapabilitiesProvider);
}

// ------------------------------------------------------------------ sleep

/// การนอน 14 คืนล่าสุด (เก่า → ใหม่) พร้อมผลวิเคราะห์
final sleepNightsProvider = FutureProvider<List<SleepAnalysis>>((ref) async {
  final dash = await ref.watch(dashboardProvider.future);
  final goal = ref.watch(profileProvider).sleepGoalHours;
  final sessions = [for (final d in dash.days) ?d.sleep];
  return [
    for (var i = 0; i < sessions.length; i++)
      SleepAnalyzer.analyze(sessions[i], history: sessions.sublist(0, i), goalHours: goal),
  ];
});

class SleepReportNotifier extends Notifier<AsyncValue<SleepReport?>> {
  @override
  AsyncValue<SleepReport?> build() => const AsyncData(null);

  Future<void> generate() async {
    final coach = ref.read(coachProvider);
    if (coach == null) {
      state = AsyncError(StateError('ใส่ Claude API key ในหน้าตั้งค่าก่อน'), StackTrace.current);
      return;
    }
    state = const AsyncLoading();
    try {
      final nights = await ref.read(sleepNightsProvider.future);
      final recent = nights.length > 7 ? nights.sublist(nights.length - 7) : nights;
      final report = await coach.sleepReport(
        await ref.read(aiContextProvider.future),
        buildSleepContext(recent, goalHours: ref.read(profileProvider).sleepGoalHours),
      );
      if (ref.mounted) state = AsyncData(report);
    } catch (e, st) {
      if (ref.mounted) state = AsyncError(e, st);
    }
  }
}

final sleepReportProvider = NotifierProvider<SleepReportNotifier, AsyncValue<SleepReport?>>(SleepReportNotifier.new);

// ------------------------------------------------------------------ ผู้ช่วยนอน-ตื่น (เสียงผู้หญิงไทย)

class AssistantNotifier extends AsyncNotifier<AssistantConfig> {
  final _store = AssistantStore();

  @override
  Future<AssistantConfig> build() async {
    final c = await _store.load();
    // ข้อความเก่ากว่า 18 ชม. → ให้ AI เขียนใหม่ตามข้อมูลล่าสุด (ทำเบื้องหลัง)
    final stale = c.messagesAt == null || DateTime.now().difference(c.messagesAt!) > const Duration(hours: 18);
    if (c.enabled && stale) {
      Future.microtask(() => regenerate(silent: true));
    } else {
      // ตั้งปลุกในเครื่องใหม่ทุกครั้งที่เปิดแอป — บางเครื่อง (MediaTek) ลบปลุกของแอปทิ้งเองกลางคืน
      Future.microtask(() => AssistantPlatform.apply(c));
    }
    final life = AppLifecycleListener(onResume: rearm);
    ref.onDispose(life.dispose);
    return c;
  }

  AssistantConfig get _now => state.value ?? const AssistantConfig();

  /// ค่าปลุกที่ตั้งลงสายรัดไปแล้ว (mac + เวลา) — ไม่เขียนซ้ำทุกครั้งที่ซิงก์
  String? _bandAlarmKey;

  Future<void> save(AssistantConfig c) async {
    state = AsyncData(c);
    await _store.save(c);
    await AssistantPlatform.apply(c);
    await syncBandAlarm();
  }

  /// ตั้งปลุกในเครื่องซ้ำ (ไม่เปลี่ยนค่า) — เรียกตอนกลับเข้าแอปและหลังซิงก์
  Future<void> rearm() async {
    final c = state.value;
    if (c != null) await AssistantPlatform.apply(c);
  }

  /// เรียกจาก SyncNotifier หลังซิงก์สำเร็จ (ตอนนั้นสายรัดว่าง ไม่มีการวัดสด)
  Future<void> afterSync() async {
    try {
      await rearm();
    } catch (e) {
      ref.read(deviceLogProvider.notifier).add('✖ ตั้งปลุกในเครื่องไม่สำเร็จ: $e');
    }
    await syncBandAlarm(onlyIfChanged: true);
  }

  /// ปลุกสำรองในสายรัด: สั่นที่ข้อมือตามเวลาตื่น แม้แท็บเล็ตจะไม่ดัง
  Future<void> syncBandAlarm({bool onlyIfChanged = false}) async {
    final c = state.value;
    if (c == null || !ref.mounted) return;
    final device = ref.read(deviceServiceProvider);
    if (!device.current.isConnected) return;
    final key = '${device.current.mac}|${c.enabled}|${c.wakeHour}:${c.wakeMinute}';
    if (onlyIfChanged && key == _bandAlarmKey) return;
    final log = ref.read(deviceLogProvider.notifier);
    try {
      await device.setWakeAlarm(c.wakeHour, c.wakeMinute, enabled: c.enabled);
      _bandAlarmKey = key;
      log.add(
        c.enabled
            ? '⏰ ปลุกสำรองในสายรัด ${_hm(c.wakeHour, c.wakeMinute)} ทุกวัน (สั่นที่ข้อมือ)'
            : '⏰ ปิดปลุกสำรองในสายรัดแล้ว',
      );
    } catch (e) {
      log.add('✖ ตั้งปลุกในสายรัดไม่สำเร็จ: $e');
    }
  }

  String _hm(int h, int m) => '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

  /// ให้ Claude เขียนข้อความใหม่ (ถ้าไม่มี key ใช้ข้อความสำเร็จรูป) แล้วตั้งเตือนใหม่
  Future<void> regenerate({bool silent = false}) async {
    final c = _now;
    final profile = ref.read(profileProvider);
    Map<String, String> msgs;
    final coach = ref.read(coachProvider);
    if (coach == null) {
      msgs = fallbackMessages(name: profile.name, sleepHours: c.plannedHours, windDown: c.windDownMinutes);
    } else {
      try {
        msgs = await coach.voiceMessages(
          await ref.read(aiContextProvider.future),
          name: profile.name,
          bedtime: _hm(c.bedHour, c.bedMinute),
          wakeTime: _hm(c.wakeHour, c.wakeMinute),
          windDownMinutes: c.windDownMinutes,
        );
        if (msgs.values.any((m) => m.isEmpty)) throw StateError('empty');
      } catch (e) {
        if (!silent) rethrow;
        msgs = fallbackMessages(name: profile.name, sleepHours: c.plannedHours, windDown: c.windDownMinutes);
      }
    }
    if (!ref.mounted) return;
    await save(_now.copyWith(messages: msgs, messagesAt: DateTime.now()));
  }
}

final assistantProvider = AsyncNotifierProvider<AssistantNotifier, AssistantConfig>(AssistantNotifier.new);

final thaiVoicesProvider = FutureProvider((ref) => AssistantPlatform.voices());
