import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' show Color, Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../assistant/assistant_service.dart';
import '../../core/game/game_fx.dart';
import '../../core/theme/app_theme.dart' show HH;
import '../../data/game/game_rules.dart';
import '../../data/device/device_service.dart';
import '../../data/models/health_models.dart';
import '../../data/route/route_logic.dart';
import '../../data/route/route_models.dart';
import '../../data/workout/workout_logic.dart';
import '../../data/workout/workout_models.dart';
import '../../data/workout/workout_store.dart';
import '../../providers.dart';

// ------------------------------------------------------------------ platform (Android RecordService)

class RecordPlatform {
  static const _m = MethodChannel('hunter/record');
  static const _e = EventChannel('hunter/record/events');

  static Stream<Map<Object?, Object?>> events() =>
      _e.receiveBroadcastStream().map((e) => (e as Map).cast<Object?, Object?>());

  static Future<void> start(String title, {required bool gps}) => _m.invokeMethod('start', {'title': title, 'gps': gps});
  static Future<void> stop() => _m.invokeMethod('stop');
  static Future<bool> gpsEnabled() async => await _m.invokeMethod<bool>('gpsEnabled') ?? false;
}

// ------------------------------------------------------------------ store

final workoutStoreProvider = FutureProvider<WorkoutStore>((ref) async {
  if (kIsWeb) return MemoryWorkoutStore();
  return SqliteWorkoutStore.open();
});

final workoutsProvider = FutureProvider<List<Workout>>((ref) async {
  final store = await ref.watch(workoutStoreProvider.future);
  return store.list();
});

final routesProvider = FutureProvider<List<RouteDef>>((ref) async {
  final store = await ref.watch(workoutStoreProvider.future);
  return store.routes();
});

// ------------------------------------------------------------------ state

enum GpsState { notUsed, searching, ok, weak, off, denied }

class RecordState {
  const RecordState({
    this.phase = RecordPhase.idle,
    this.sport = SportType.run,
    this.startedAt,
    this.endedAt,
    this.elapsedS = 0,
    this.activeS = 0,
    this.movingS = 0,
    this.distanceM = 0,
    this.hr,
    this.zone = 0,
    this.zoneSeconds = const [0, 0, 0, 0, 0],
    this.maxHr,
    this.avgHr,
    this.gps = GpsState.notUsed,
    this.gpsAccuracy,
    this.points = 0,
    this.lastAlertZone,
    this.recovered = false,
    this.vibrateOnZone = true,
    this.speakOnZone = true,
    this.hrMax = 186,
    this.mission = Mission.free,
    this.comboS = 0,
    this.route,
    this.routeProgressM = 0,
    this.routeOffM,
    this.routeGapS,
    this.routeStarted = false,
    this.routeDone = false,
    this.routeTimeS,
    this.toStartM,
    this.message,
    this.draft,
  });

  final RecordPhase phase;
  final SportType sport;
  final DateTime? startedAt, endedAt;
  final int elapsedS, activeS, movingS;
  final double distanceM;
  final double? hr;
  final int zone;
  final List<int> zoneSeconds;
  final int? maxHr, avgHr;
  final GpsState gps;
  final double? gpsAccuracy;
  final int points;
  final int? lastAlertZone;

  /// กู้คืนจาก checkpoint หลังแอปถูกปิดระหว่างบันทึก
  final bool recovered;
  final bool vibrateOnZone, speakOnZone;
  final int hrMax;

  /// ภารกิจที่เลือก + วินาทีที่อยู่ในโซนเป้าหมายต่อเนื่อง (คอมโบ)
  final Mission mission;
  final int comboS;

  /// วิ่งตามเส้นทาง (null = กิจกรรมปกติ)
  final RouteDef? route;
  final double routeProgressM;
  final double? routeOffM;

  /// ส่วนต่างกับเงา (วินาที): ลบ = นำหน้า
  final int? routeGapS;
  final bool routeStarted, routeDone;
  final int? routeTimeS;

  /// ระยะถึงจุดเริ่มเส้นทาง (ก่อนเข้าเส้นทาง)
  final double? toStartM;
  final String? message;
  final Workout? draft;

  bool get active => phase == RecordPhase.recording || phase == RecordPhase.paused;
  bool get busy => active || phase == RecordPhase.review;

  int get missionS => mission.progressS(zoneSeconds: zoneSeconds, activeS: activeS);
  double get missionProgress => (missionS / mission.targetS).clamp(0, 1).toDouble();
  int get combo => GameRules.combo(comboS);

  /// XP ที่จะได้ถ้าจบตอนนี้ (แสดงสดระหว่างเล่น)
  int get liveXp => GameRules.workoutXp(
    activeS: activeS,
    missionS: missionS,
    stars: mission.stars(progressS: missionS, activeS: activeS),
  );

  RecordState copyWith({
    RecordPhase? phase,
    SportType? sport,
    DateTime? startedAt,
    DateTime? endedAt,
    int? elapsedS,
    int? activeS,
    int? movingS,
    double? distanceM,
    double? hr,
    int? zone,
    List<int>? zoneSeconds,
    int? maxHr,
    int? avgHr,
    GpsState? gps,
    double? gpsAccuracy,
    int? points,
    int? lastAlertZone,
    bool? recovered,
    bool? vibrateOnZone,
    bool? speakOnZone,
    int? hrMax,
    Mission? mission,
    int? comboS,
    RouteDef? route,
    bool clearRoute = false,
    double? routeProgressM,
    double? routeOffM,
    int? routeGapS,
    bool? routeStarted,
    bool? routeDone,
    int? routeTimeS,
    double? toStartM,
    String? message,
    bool clearMessage = false,
    Workout? draft,
    bool clearDraft = false,
  }) => RecordState(
    phase: phase ?? this.phase,
    sport: sport ?? this.sport,
    startedAt: startedAt ?? this.startedAt,
    endedAt: endedAt ?? this.endedAt,
    elapsedS: elapsedS ?? this.elapsedS,
    activeS: activeS ?? this.activeS,
    movingS: movingS ?? this.movingS,
    distanceM: distanceM ?? this.distanceM,
    hr: hr ?? this.hr,
    zone: zone ?? this.zone,
    zoneSeconds: zoneSeconds ?? this.zoneSeconds,
    maxHr: maxHr ?? this.maxHr,
    avgHr: avgHr ?? this.avgHr,
    gps: gps ?? this.gps,
    gpsAccuracy: gpsAccuracy ?? this.gpsAccuracy,
    points: points ?? this.points,
    lastAlertZone: lastAlertZone ?? this.lastAlertZone,
    recovered: recovered ?? this.recovered,
    vibrateOnZone: vibrateOnZone ?? this.vibrateOnZone,
    speakOnZone: speakOnZone ?? this.speakOnZone,
    hrMax: hrMax ?? this.hrMax,
    mission: mission ?? this.mission,
    comboS: comboS ?? this.comboS,
    route: clearRoute ? null : (route ?? this.route),
    routeProgressM: routeProgressM ?? this.routeProgressM,
    routeOffM: routeOffM ?? this.routeOffM,
    routeGapS: routeGapS ?? this.routeGapS,
    routeStarted: routeStarted ?? this.routeStarted,
    routeDone: routeDone ?? this.routeDone,
    routeTimeS: routeTimeS ?? this.routeTimeS,
    toStartM: toStartM ?? this.toStartM,
    message: clearMessage ? null : (message ?? this.message),
    draft: clearDraft ? null : (draft ?? this.draft),
  );
}

// ------------------------------------------------------------------ controller

/// การบันทึกกิจกรรม (PRD §4.1): Idle → Preparing → Recording ⇄ Paused → Review → Saved/Discarded
class RecordNotifier extends Notifier<RecordState> {
  Timer? _tick;
  StreamSubscription<LiveReading>? _hrSub;
  StreamSubscription<Map<Object?, Object?>>? _gpsSub;
  Timer? _mockGps;
  Timer? _hrRetry;
  bool _livePaused = false;

  late GpsTrackBuilder _track;
  ZoneChangeDetector _zones = ZoneChangeDetector();
  final List<(int, int)> _hrSeries = [];
  int _hrSum = 0, _hrCount = 0;
  DateTime? _hrAt;

  /// เวลาที่ใช้งาน (ไม่รวมช่วงพัก) สะสมก่อนช่วงล่าสุด + จุดเริ่มช่วงล่าสุด
  int _activeMsBefore = 0;
  DateTime? _resumedAt;
  int _lastCheckpoint = 0;

  // วิ่งตามเส้นทาง
  RouteFollower? _follower;
  RouteCoach? _coach;
  final List<(double, int)> _routeProfile = [];

  @override
  RecordState build() {
    ref.onDispose(_teardown);
    final age = ref.read(profileProvider).age;
    Future.microtask(_tryRecover);
    return RecordState(hrMax: HrZones.forAge(age).hrMax);
  }

  HrZones get _hz => HrZones(state.hrMax);

  /// จุด GPS ที่ผ่านการกรองแล้วของรอบนี้ (แสดงบนแผนที่สด)
  List<TrackPoint> get livePoints {
    try {
      return _track.points;
    } catch (_) {
      return const [];
    }
  }

  // ---------------------------------------------------------------- setup

  void choose(SportType s) {
    if (state.active) return;
    state = state.copyWith(sport: s, phase: RecordPhase.preparing, clearMessage: true);
    _startHr();
    if (s.usesGps) _checkGps();
  }

  /// เลือกวิ่งตามเส้นทาง (ต้องใช้ GPS)
  void followRoute(RouteDef r) {
    if (state.active) return;
    state = RecordState(
      hrMax: state.hrMax,
      vibrateOnZone: state.vibrateOnZone,
      speakOnZone: state.speakOnZone,
      mission: state.mission,
      sport: r.sport,
      phase: RecordPhase.preparing,
      route: r,
    );
    _startHr();
    _checkGps();
  }

  void clearRoute() {
    if (state.active) return;
    state = state.copyWith(clearRoute: true, phase: RecordPhase.idle);
  }

  void setOptions({bool? vibrate, bool? speak, int? hrMax, Mission? mission}) =>
      state = state.copyWith(vibrateOnZone: vibrate, speakOnZone: speak, hrMax: hrMax, mission: mission);

  Future<void> _checkGps() async {
    if (kIsWeb || ref.read(useMockProvider)) {
      state = state.copyWith(gps: GpsState.searching);
      return;
    }
    final perm = await Permission.locationWhenInUse.request();
    if (!perm.isGranted) {
      state = state.copyWith(gps: GpsState.denied);
      return;
    }
    final on = await RecordPlatform.gpsEnabled();
    state = state.copyWith(gps: on ? GpsState.searching : GpsState.off);
  }

  void cancelSetup() {
    if (state.phase != RecordPhase.preparing) return;
    _stopHr();
    state = state.copyWith(phase: RecordPhase.idle, gps: GpsState.notUsed, clearRoute: true);
  }

  // ---------------------------------------------------------------- start / pause / resume / finish

  Future<void> start() async {
    if (state.active) return;
    final now = DateTime.now().toUtc();
    _track = GpsTrackBuilder(state.sport);
    _zones = ZoneChangeDetector();
    _hrSeries.clear();
    _hrSum = 0;
    _hrCount = 0;
    _activeMsBefore = 0;
    _resumedAt = now;
    state = state.copyWith(
      phase: RecordPhase.recording,
      startedAt: now,
      elapsedS: 0,
      activeS: 0,
      movingS: 0,
      distanceM: 0,
      zone: 0,
      zoneSeconds: const [0, 0, 0, 0, 0],
      points: 0,
      comboS: 0,
      routeProgressM: 0,
      routeStarted: false,
      routeDone: false,
      recovered: false,
      clearMessage: true,
      clearDraft: true,
      gps: state.sport.usesGps ? (state.gps == GpsState.notUsed ? GpsState.searching : state.gps) : GpsState.notUsed,
    );
    final r = state.route;
    _routeProfile
      ..clear()
      ..add((0, 0));
    _follower = r == null ? null : RouteFollower(r.points);
    _coach = r == null ? null : RouteCoach(totalM: r.distanceM, ghost: r.ghost);
    await _beginRunning();
  }

  Future<void> _beginRunning() async {
    workoutRecording = true;
    if (!_livePaused) {
      _livePaused = true;
      await ref.read(liveVitalsProvider.notifier).pause();
    }
    if (!kIsWeb) {
      unawaited(Permission.notification.request());
      try {
        await RecordPlatform.start(
          'กำลังบันทึก: ${state.sport.label}',
          gps: state.sport.usesGps && state.gps != GpsState.denied,
        );
      } catch (_) {}
    }
    _startHr();
    _startGps();
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void pause() {
    if (state.phase != RecordPhase.recording) return;
    _activeMsBefore += DateTime.now().toUtc().difference(_resumedAt!).inMilliseconds;
    _resumedAt = null;
    _track.breakSegment();
    state = state.copyWith(phase: RecordPhase.paused);
    unawaited(_checkpoint());
  }

  void resume() {
    if (state.phase != RecordPhase.paused) return;
    _resumedAt = DateTime.now().toUtc();
    state = state.copyWith(phase: RecordPhase.recording, recovered: false);
    if (_tick == null) unawaited(_beginRunning());
  }

  Future<void> finish() async {
    if (!state.active) return;
    if (state.phase == RecordPhase.recording) pause();
    final end = DateTime.now().toUtc();
    final start = state.startedAt!;
    _stopRunning();
    final profile = ref.read(profileProvider);
    final active = _activeS();
    final gpsOk = state.sport.usesGps && _track.accepted >= 10 && _track.distanceM > 0;
    final moving = gpsOk ? math.min(_track.movingS, active) : active;
    final hasHr = _hrCount > 0;
    final draft = Workout(
      id: '${start.millisecondsSinceEpoch}-${state.sport.code.toLowerCase()}',
      sport: state.sport,
      startedAt: start,
      endedAt: end,
      timezone: 'Asia/Bangkok',
      elapsedS: end.difference(start).inSeconds,
      movingS: moving,
      sources: [if (gpsOk) DataSource.phoneGps, if (hasHr) DataSource.bandHr],
      distanceM: gpsOk ? _track.distanceM : null,
      avgHr: hasHr ? (_hrSum / _hrCount).round() : null,
      maxHr: state.maxHr,
      hrMax: state.hrMax,
      zoneSeconds: state.zoneSeconds,
      kcalEstimate: kcalEstimate(state.sport, profile.weightKg.toDouble(), moving),
      track: List.of(_track.points),
      hrSeries: List.of(_hrSeries),
      gpsAccepted: _track.accepted,
      gpsRejected: _track.rejected,
      mission: state.route == null ? state.mission.name : null,
      stars: state.route == null
          ? state.mission.stars(progressS: state.missionS, activeS: active)
          : routeStars(
              done: state.routeDone,
              timeS: state.routeTimeS ?? active,
              activeS: active,
              ghost: state.route!.ghost,
            ),
      routeId: state.route?.id,
      routeDone: state.routeDone,
    );
    state = state.copyWith(phase: RecordPhase.review, endedAt: end, draft: draft, movingS: moving);
    await _checkpoint();
  }

  Future<Workout?> save({String? title, String? notes, int? rpe}) async {
    final d = state.draft;
    if (d == null) return null;
    final w = Workout(
      id: d.id,
      sport: d.sport,
      startedAt: d.startedAt,
      endedAt: d.endedAt,
      timezone: d.timezone,
      elapsedS: d.elapsedS,
      movingS: d.movingS,
      sources: d.sources,
      title: title ?? '',
      notes: notes ?? '',
      distanceM: d.distanceM,
      avgHr: d.avgHr,
      maxHr: d.maxHr,
      hrMax: d.hrMax,
      zoneSeconds: d.zoneSeconds,
      kcalEstimate: d.kcalEstimate,
      rpe: rpe,
      track: d.track,
      hrSeries: d.hrSeries,
      gpsAccepted: d.gpsAccepted,
      gpsRejected: d.gpsRejected,
      mission: d.mission,
      stars: d.stars,
      routeId: d.routeId,
      routeDone: d.routeDone,
    );
    final store = await ref.read(workoutStoreProvider.future);
    await store.save(w); // id คงที่ต่อ session → บันทึกซ้ำได้ ไม่เกิดรายการซ้ำ (idempotent)
    await _updateRoute(store, w);
    await store.saveSession(null);
    ref.invalidate(workoutsProvider);
    ref.read(deviceLogProvider.notifier).add('🏃 บันทึก${w.sport.label} ${fmtDuration(w.movingS)} แล้ว');
    _reset();
    return w;
  }

  /// หลังบันทึก: นับครั้งที่วิ่ง, เก็บสถิติดีสุด, และถ้าเร็วกว่าเงาเดิม → เงาใหม่คือรอบนี้
  Future<void> _updateRoute(WorkoutStore store, Workout w) async {
    final id = w.routeId;
    if (id == null) return;
    final r = await store.route(id);
    if (r == null) return;
    var next = r.copyWith(attempts: r.attempts + 1);
    final t = state.routeTimeS;
    if (w.routeDone && t != null) {
      if (r.myBestS == null || t < r.myBestS!) next = next.copyWith(myBestS: t);
      final g = r.ghost;
      if (g == null || g.samples.isEmpty || t < g.totalS) {
        final samples = [..._routeProfile.where((s) => s.$1 < r.distanceM), (r.distanceM, t)];
        next = next.copyWith(ghost: Ghost(null, samples));
      }
    }
    await store.saveRoute(next);
    ref.invalidate(routesProvider);
  }

  Future<void> discard() async {
    _stopRunning();
    final store = await ref.read(workoutStoreProvider.future);
    await store.saveSession(null);
    _reset();
  }

  void _reset() {
    _stopHr();
    state = RecordState(
      hrMax: state.hrMax,
      sport: state.sport,
      vibrateOnZone: state.vibrateOnZone,
      speakOnZone: state.speakOnZone,
      mission: state.mission,
    );
    _follower = null;
    _coach = null;
  }

  int _activeS() {
    final run = _resumedAt == null ? 0 : DateTime.now().toUtc().difference(_resumedAt!).inMilliseconds;
    return ((_activeMsBefore + run) / 1000).floor();
  }

  // ---------------------------------------------------------------- tick (ทุกวินาที)

  void _onTick() {
    if (!state.active) return;
    final now = DateTime.now().toUtc();
    final elapsed = now.difference(state.startedAt!).inSeconds;
    final active = _activeS();
    var zoneSeconds = state.zoneSeconds;
    var zone = state.zone;
    var comboS = state.comboS;
    int? alert;
    final fresh = _hrAt != null && now.difference(_hrAt!).inSeconds <= 10 && state.hr != null;
    if (state.phase == RecordPhase.recording) {
      if (fresh) {
        zone = _hz.zoneOf(state.hr!);
        if (zone > 0) {
          zoneSeconds = List.of(zoneSeconds)..[zone - 1] += 1;
        }
        if (active % 5 == 0) _hrSeries.add((active, state.hr!.round()));
        alert = _zones.feed(zone, active);
        comboS = state.mission.inTarget(zone) ? comboS + 1 : 0;
      } else {
        zone = 0;
        comboS = 0;
      }
    }
    final gpsMoving = state.sport.usesGps && _track.accepted >= 10;
    state = state.copyWith(
      elapsedS: elapsed,
      activeS: active,
      movingS: gpsMoving ? math.min(_track.movingS, active) : active,
      distanceM: _track.distanceM,
      zone: zone,
      zoneSeconds: zoneSeconds,
      points: _track.accepted,
      lastAlertZone: alert,
      comboS: comboS,
    );
    if (alert != null) unawaited(_announceZone(alert));
    if (elapsed - _lastCheckpoint >= 15) {
      _lastCheckpoint = elapsed;
      unawaited(_checkpoint());
    }
  }

  static const _thaiDigits = ['ศูนย์', 'หนึ่ง', 'สอง', 'สาม', 'สี่', 'ห้า'];

  Future<void> _announceZone(int z) async {
    final log = ref.read(deviceLogProvider.notifier);
    log.add('💓 เข้าโซน $z (${HrZones.names[z - 1]})');
    // จอสั่น + แวบสีโซน + ป้าย ZONE (เห็นเมื่อแอปอยู่หน้าจอ)
    final color = HrZones.colors[z - 1];
    GameFx.hit(color);
    GameFx.toast(
      'ZONE $z',
      subtitle: HrZones.names[z - 1],
      color: color,
      icon: Icons.favorite_rounded,
      trailing: state.vibrateOnZone ? 'สายรัดสั่น 5 วิ' : null,
    );
    if (state.vibrateOnZone) {
      try {
        await ref.read(deviceServiceProvider).vibrate(seconds: 5);
      } catch (e) {
        log.add('✖ สั่นสายรัดไม่สำเร็จ: $e');
      }
    }
    if (state.speakOnZone) {
      final c = ref.read(assistantProvider).value ?? const AssistantConfig();
      try {
        await AssistantPlatform.speak('โซน${_thaiDigits[z]} ${HrZones.names[z - 1]}', c);
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------- วิ่งตามเส้นทาง

  void _onRouteFix(double lat, double lon) {
    final f = _follower, c = _coach, r = state.route;
    if (f == null || c == null || r == null || state.phase != RecordPhase.recording || state.routeDone) return;
    final fix = f.update(lat, lon);
    final active = _activeS();
    if (fix.progressM - _routeProfile.last.$1 >= 10) _routeProfile.add((fix.progressM, active));
    final events = c.feed(fix, active);
    final done = events.any((e) => e.kind == RouteEventKind.finished);
    state = state.copyWith(
      routeProgressM: fix.progressM,
      routeOffM: fix.offM,
      routeGapS: c.gapAt(fix.progressM, active),
      routeStarted: fix.started,
      toStartM: fix.toStartM,
      routeDone: done ? true : null,
      routeTimeS: done ? active : null,
    );
    for (final e in events) {
      unawaited(_announceRoute(e, r));
    }
    if (done) unawaited(finish());
  }

  String _gapWords(int? gap, {bool speech = false}) {
    if (gap == null) return '';
    final s = gap.abs();
    final t = s >= 60 ? '${s ~/ 60} นาที ${s % 60} วินาที' : '$s วินาที';
    if (s < 3) return speech ? 'สูสีกับเงา' : 'สูสีกับเงา';
    return gap < 0 ? 'นำหน้าเงา $t' : 'ตามหลังเงา $t';
  }

  Future<void> _announceRoute(RouteEvent e, RouteDef r) async {
    final log = ref.read(deviceLogProvider.notifier);
    final who = r.ghost?.label ?? 'เงา';
    final (Color color, String title, String? sub, String say, int buzz) = switch (e.kind) {
      RouteEventKind.offRoute => (
        HH.amber,
        'ออกนอกเส้นทาง ${e.offM.round()} ม.',
        'กลับเข้าเส้นทางเพื่อนับระยะต่อ',
        'ออกนอกเส้นทาง',
        2,
      ),
      RouteEventKind.backOnRoute => (HH.green, 'กลับเข้าเส้นทางแล้ว', null, 'กลับเข้าเส้นทางแล้ว', 0),
      RouteEventKind.checkpoint => (
        HH.cyan,
        'CHECKPOINT ${e.km} กม.',
        _gapWords(e.gapS),
        'เช็กพอยต์ ${e.km} กิโลเมตร ${_gapWords(e.gapS, speech: true)}',
        1,
      ),
      RouteEventKind.overtook => (HH.green, 'แซง$whoแล้ว!', _gapWords(e.gapS), 'แซงเงาแล้ว', 1),
      RouteEventKind.ghostPassed => (HH.amber, '$whoแซงคุณ!', 'เร่งอีกนิด', 'เงาแซงแล้ว เร่งอีกนิด', 1),
      RouteEventKind.finished => (HH.gold, 'เส้นชัย!', _gapWords(e.gapS), 'ถึงเส้นชัย', 2),
    };
    log.add('🗺 $title${sub == null || sub.isEmpty ? '' : ' · $sub'}');
    GameFx.hit(color, strength: e.kind == RouteEventKind.finished ? 1.4 : 1);
    GameFx.toast(title, subtitle: sub == null || sub.isEmpty ? null : sub, color: color, icon: Icons.flag_rounded);
    if (buzz > 0 && state.vibrateOnZone) {
      try {
        await ref.read(deviceServiceProvider).vibrate(seconds: buzz);
      } catch (_) {}
    }
    if (state.speakOnZone) {
      final c = ref.read(assistantProvider).value ?? const AssistantConfig();
      try {
        await AssistantPlatform.speak(say, c);
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------- HR จากสายรัด

  void _startHr() {
    if (_hrSub != null) return;
    final device = ref.read(deviceServiceProvider);
    if (!device.current.isConnected && !ref.read(useMockProvider)) return;
    _hrSub = device.measure(MetricType.heartRate).listen(
      (r) {
        final v = r.value;
        if (v != null && v > 25 && v < 240) {
          _hrAt = DateTime.now().toUtc();
          if (state.phase == RecordPhase.recording) {
            _hrSum += v.round();
            _hrCount++;
          }
          state = state.copyWith(
            hr: v,
            maxHr: state.phase == RecordPhase.recording ? math.max(state.maxHr ?? 0, v.round()) : state.maxHr,
            avgHr: _hrCount == 0 ? null : (_hrSum / _hrCount).round(),
          );
        }
        if (r.done || r.error != null) _restartHr(r.error != null ? 10 : 1);
      },
      onError: (Object _) => _restartHr(10),
    );
  }

  void _restartHr(int seconds) {
    _stopHr();
    _hrRetry?.cancel();
    _hrRetry = Timer(Duration(seconds: seconds), () {
      if (state.phase != RecordPhase.idle && state.phase != RecordPhase.review) _startHr();
    });
  }

  void _stopHr() {
    _hrRetry?.cancel();
    final sub = _hrSub;
    if (sub == null) return;
    _hrSub = null;
    sub.cancel();
    ref.read(deviceServiceProvider).stopMeasure(MetricType.heartRate).catchError((_) {});
  }

  // ---------------------------------------------------------------- GPS

  void _startGps() {
    if (!state.sport.usesGps || state.gps == GpsState.denied) return;
    if (kIsWeb || ref.read(useMockProvider)) {
      _startMockGps();
      return;
    }
    _gpsSub ??= RecordPlatform.events().listen((e) {
      switch (e['event']) {
        case 'gps':
          if (state.phase != RecordPhase.recording) return;
          final acc = (e['acc'] as num?)?.toDouble();
          final ok = _track.add(
            (e['lat'] as num).toDouble(),
            (e['lon'] as num).toDouble(),
            (e['t'] as num).toInt(),
            acc: acc,
            alt: (e['alt'] as num?)?.toDouble(),
            ageMs: (e['ageMs'] as num?)?.toInt() ?? 0,
          );
          state = state.copyWith(gps: ok ? GpsState.ok : GpsState.weak, gpsAccuracy: acc);
          if (ok) _onRouteFix((e['lat'] as num).toDouble(), (e['lon'] as num).toDouble());
        case 'gpsStatus':
          state = state.copyWith(gps: e['enabled'] == true ? GpsState.searching : GpsState.off);
        case 'gpsError':
          state = state.copyWith(gps: e['error'] == 'NO_PERMISSION' ? GpsState.denied : GpsState.off);
      }
    });
  }

  /// จำลอง GPS เฉพาะพรีวิว/โหมดทดสอบ (PRD: fake GPS ใน test/dev เท่านั้น)
  void _startMockGps() {
    _mockGps?.cancel();
    var i = 0;
    const lat0 = 13.7563, lon0 = 100.5018;
    final speed = state.sport == SportType.ride ? 6.0 : (state.sport == SportType.run ? 2.9 : 1.4);
    final route = state.route;
    _mockGps = Timer.periodic(const Duration(seconds: 2), (_) {
      if (state.phase != RecordPhase.recording) return;
      i++;
      if (route != null) {
        // พรีวิว: วิ่งตามเส้นทาง ~3 ม./วิ (เร็วขึ้นช่วงกลางเพื่อทดสอบการแซงเงา)
        final (lat, lon) = pointAt(route.points, i * 6.0 * (i > 40 ? 1.3 : 1.0));
        _track.add(lat, lon, DateTime.now().toUtc().millisecondsSinceEpoch, acc: 6);
        state = state.copyWith(gps: GpsState.ok, gpsAccuracy: 6);
        _onRouteFix(lat, lon);
        return;
      }
      final ang = i * speed * 2 / 400; // วงกลมรัศมี ~400 ม.
      _track.add(
        lat0 + 0.0036 * math.sin(ang),
        lon0 + 0.0037 * (1 - math.cos(ang)),
        DateTime.now().toUtc().millisecondsSinceEpoch,
        acc: 6,
      );
      state = state.copyWith(gps: GpsState.ok, gpsAccuracy: 6);
    });
  }

  // ---------------------------------------------------------------- checkpoint / recovery (ACT-05)

  Future<void> _checkpoint() async {
    if (!state.busy || state.startedAt == null) return;
    final store = await ref.read(workoutStoreProvider.future);
    await store.saveSession(
      jsonEncode({
        'v': 1,
        'sport': state.sport.code,
        'startedAt': state.startedAt!.millisecondsSinceEpoch,
        'activeMs': _activeMsBefore + (_resumedAt == null ? 0 : DateTime.now().toUtc().difference(_resumedAt!).inMilliseconds),
        'zones': state.zoneSeconds,
        'maxHr': state.maxHr,
        'hrSum': _hrSum,
        'hrCount': _hrCount,
        'hrMax': state.hrMax,
        'mission': state.mission.name,
        'routeId': state.route?.id,
        'routeProgress': state.routeProgressM,
        'routeCp': _coach?.checkpoint ?? 0,
        'routeProfile': [for (final (d, t) in _routeProfile) [d, t]],
        'hr': [for (final (t, v) in _hrSeries) [t, v]],
        'track': [for (final p in _track.points) p.toJson()],
        'dist': _track.distanceM,
        'acc': _track.accepted,
        'rej': _track.rejected,
        'moving': _track.movingS,
      }),
    );
  }

  Future<void> _tryRecover() async {
    try {
      final store = await ref.read(workoutStoreProvider.future);
      final raw = await store.loadSession();
      if (raw == null || state.active) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final sport = SportType.fromCode(j['sport'] as String);
      _track = GpsTrackBuilder(sport)
        ..restore(
          [for (final p in (j['track'] as List)) TrackPoint.fromJson(p as List)],
          (j['dist'] as num).toDouble(),
          j['acc'] as int,
          j['rej'] as int,
          j['moving'] as int,
        );
      _activeMsBefore = j['activeMs'] as int;
      _resumedAt = null;
      _hrSum = j['hrSum'] as int;
      _hrCount = j['hrCount'] as int;
      _hrSeries
        ..clear()
        ..addAll([for (final h in (j['hr'] as List)) ((h as List)[0] as int, h[1] as int)]);
      final started = DateTime.fromMillisecondsSinceEpoch(j['startedAt'] as int, isUtc: true);
      final routeId = j['routeId'] as String?;
      final route = routeId == null ? null : await store.route(routeId);
      if (route != null) {
        final progress = (j['routeProgress'] as num? ?? 0).toDouble();
        _follower = RouteFollower(route.points, progressM: progress);
        _coach = RouteCoach(totalM: route.distanceM, ghost: route.ghost, checkpoint: j['routeCp'] as int? ?? 0);
        _routeProfile
          ..clear()
          ..addAll([
            for (final p in (j['routeProfile'] as List? ?? const []))
              (((p as List)[0] as num).toDouble(), (p[1] as num).toInt()),
          ]);
        if (_routeProfile.isEmpty) _routeProfile.add((0, 0));
      }
      state = state.copyWith(
        phase: RecordPhase.paused,
        sport: sport,
        startedAt: started,
        elapsedS: DateTime.now().toUtc().difference(started).inSeconds,
        activeS: _activeMsBefore ~/ 1000,
        distanceM: _track.distanceM,
        zoneSeconds: [for (final z in (j['zones'] as List)) (z as num).toInt()],
        maxHr: j['maxHr'] as int?,
        hrMax: j['hrMax'] as int?,
        mission: Mission.fromCode(j['mission'] as String?),
        route: route,
        routeProgressM: _follower?.progressM ?? 0,
        routeStarted: (_follower?.progressM ?? 0) > 0,
        points: _track.accepted,
        recovered: true,
        gps: sport.usesGps ? GpsState.searching : GpsState.notUsed,
        message: 'กู้คืนการบันทึกที่ค้างอยู่ — กดเล่นต่อหรือจบได้',
      );
      ref.read(deviceLogProvider.notifier).add('↺ กู้คืนการบันทึก${sport.label}ที่ค้างอยู่');
    } catch (_) {
      // checkpoint เสีย → ทิ้ง ไม่ให้แอปพัง
      final store = await ref.read(workoutStoreProvider.future);
      await store.saveSession(null);
    }
  }

  // ---------------------------------------------------------------- teardown

  void _stopRunning() {
    workoutRecording = false;
    _tick?.cancel();
    _tick = null;
    _mockGps?.cancel();
    _mockGps = null;
    _gpsSub?.cancel();
    _gpsSub = null;
    if (!kIsWeb) RecordPlatform.stop().catchError((_) {});
    if (_livePaused) {
      _livePaused = false;
      ref.read(liveVitalsProvider.notifier).resume();
    }
  }

  void _teardown() {
    _stopRunning();
    _stopHr();
  }
}

final recordProvider = NotifierProvider<RecordNotifier, RecordState>(RecordNotifier.new);
