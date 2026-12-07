import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/event/event_logic.dart';
import '../../data/event/event_models.dart';
import '../../data/game/progress.dart';
import '../../data/workout/workout_models.dart';
import '../record/record_controller.dart';

/// เก็บการสมัครและผลงานวิ่งในเครื่อง (ยังไม่มีเซิร์ฟเวอร์ — ADR-002)
class EventStore {
  static const _kEntries = 'event_entries';
  static const _kResults = 'event_results';

  Future<Map<String, EventEntry>> entries() async {
    final s = (await SharedPreferences.getInstance()).getString(_kEntries);
    if (s == null) return {};
    try {
      final list = jsonDecode(s) as List;
      return {for (final j in list) (j as Map<String, dynamic>)['e'] as String: EventEntry.fromJson(j)};
    } catch (_) {
      return {};
    }
  }

  Future<void> register(EventEntry e) async {
    final all = await entries()
      ..[e.eventId] = e;
    await (await SharedPreferences.getInstance()).setString(
      _kEntries,
      jsonEncode([for (final x in all.values) x.toJson()]),
    );
  }

  Future<List<EventResult>> results() async =>
      EventResult.listFrom((await SharedPreferences.getInstance()).getString(_kResults));

  Future<void> addResult(EventResult r) async {
    final all = [...await results().then((l) => l.where((x) => x.workoutId != r.workoutId)), r];
    await (await SharedPreferences.getInstance()).setString(
      _kResults,
      jsonEncode([for (final x in all) x.toJson()]),
    );
  }
}

/// งานวิ่งทั้งหมด (ตัวอย่าง) — คำนวณช่วงเวลางานจากเดือนปัจจุบัน
final eventsProvider = Provider<List<RunEvent>>((ref) => EventDemo.catalog(DateTime.now()));

RunEvent? eventById(List<RunEvent> all, String id) {
  for (final e in all) {
    if (e.id == id) return e;
  }
  return null;
}

class EntriesNotifier extends AsyncNotifier<Map<String, EventEntry>> {
  final _store = EventStore();

  @override
  Future<Map<String, EventEntry>> build() => _store.entries();

  Future<void> register(String eventId, Division d, {double? distanceM, int? packagePrice}) async {
    await _store.register(
      EventEntry(eventId: eventId, division: d, at: DateTime.now(), distanceM: distanceM, packagePrice: packagePrice),
    );
    ref.invalidateSelf();
    await future;
  }
}

final eventEntriesProvider = AsyncNotifierProvider<EntriesNotifier, Map<String, EventEntry>>(EntriesNotifier.new);

class ResultsNotifier extends AsyncNotifier<List<EventResult>> {
  final _store = EventStore();

  @override
  Future<List<EventResult>> build() => _store.results();

  Future<void> add(EventResult r) async {
    await _store.addResult(r);
    ref.invalidateSelf();
    await future;
  }
}

final eventResultsProvider = AsyncNotifierProvider<ResultsNotifier, List<EventResult>>(ResultsNotifier.new);

/// สถิติส่วนตัว 1K / 5K / 10K / 21K จากกิจกรรมที่บันทึกไว้
final personalBestsProvider = FutureProvider<Map<double, int>>((ref) async {
  final ws = await ref.watch(workoutsProvider.future);
  return personalBests(ws);
});

/// งานที่กำลังวิ่งอยู่ + คำตอบที่จุดเช็คอิน
class EventRun {
  const EventRun({required this.event, required this.division, this.answers = const {}, this.reachedTarget = false});
  final RunEvent event;
  final Division division;

  /// index ของ CP → ตอบถูกไหม (มีคีย์ = ถามไปแล้ว)
  final Map<int, bool> answers;

  /// Virtual Run: ครบระยะแล้ว (แจ้งเตือนครั้งเดียว)
  final bool reachedTarget;

  int get correct => answers.values.where((v) => v).length;

  /// CP ถัดไปที่ยังไม่ได้ถาม
  int? get nextCp {
    for (var i = 0; i < event.checkpoints.length; i++) {
      if (!answers.containsKey(i)) return i;
    }
    return null;
  }

  EventRun copyWith({Map<int, bool>? answers, bool? reachedTarget}) => EventRun(
    event: event,
    division: division,
    answers: answers ?? this.answers,
    reachedTarget: reachedTarget ?? this.reachedTarget,
  );
}

class EventRunNotifier extends Notifier<EventRun?> {
  @override
  EventRun? build() {
    // ออกจากหน้าเตรียมตัว / ทิ้ง / บันทึกเสร็จ (กลับเป็น idle) = จบงานนี้
    ref.listen(recordProvider.select((s) => s.phase), (prev, next) {
      // ตรวจสถานะล่าสุดซ้ำ เผื่อแจ้งเตือนมาช้ากว่าการเริ่มงานใหม่
      if (next == RecordPhase.idle && prev != RecordPhase.idle && ref.read(recordProvider).phase == RecordPhase.idle) {
        state = null;
      }
    });
    return null;
  }

  void begin(RunEvent e, Division d) => state = EventRun(event: e, division: d);

  void answer(int cp, bool correct) {
    final s = state;
    if (s == null) return;
    state = s.copyWith(answers: {...s.answers, cp: correct});
  }

  void markReached() {
    final s = state;
    if (s != null) state = s.copyWith(reachedTarget: true);
  }

  void clear() => state = null;
}

final eventRunProvider = NotifierProvider<EventRunNotifier, EventRun?>(EventRunNotifier.new);

/// สร้างผลงานจากกิจกรรมที่เพิ่งบันทึก — คืน `null` ถ้ายังไม่ครบระยะ/เส้นทาง (ไม่นับผล)
Future<EventResult?> submitEventResult(
  WidgetRef ref,
  EventRun run,
  Workout w, {
  required bool routeDone,
  int? routeTimeS,
}) async {
  final e = run.event;
  final splits = kmSplits(w.track, uptoM: e.hasRoute ? null : e.distanceM);
  final checks = verifyRun(w, e, routeDone: routeDone, splits: splits);
  if (!checks.first.ok) return null;
  final timeS = e.hasRoute ? (routeTimeS ?? w.movingS) : (timeToDistanceS(w.track, e.distanceM) ?? w.movingS);

  // สถิติเดิม: ผลงานก่อนหน้าของงานนี้ และ (ระยะมาตรฐาน) best effort จากกิจกรรมอื่น
  final before = await ref.read(eventResultsProvider.future);
  int? prev;
  for (final r in before.where((r) => r.eventId == e.id && r.workoutId != w.id && (r.distanceM - e.distanceM).abs() < 1)) {
    prev = prev == null ? r.timeS : math.min(prev, r.timeS);
  }
  if (pbDistances.any((p) => p.$1 == e.distanceM)) {
    final ws = await ref.read(workoutsProvider.future);
    final b = personalBests(ws, excludeId: w.id)[e.distanceM];
    if (b != null) prev = prev == null ? b : math.min(prev, b);
  }

  final r = EventResult(
    eventId: e.id,
    workoutId: w.id,
    finishedAt: w.endedAt,
    timeS: timeS,
    distanceM: e.hasRoute ? e.distanceM : math.min(w.distanceM ?? e.distanceM, e.distanceM),
    splits: splits,
    division: run.division,
    verified: checks.every((c) => c.ok),
    checks: checks,
    pb: prev == null || timeS < prev,
    prevBestS: prev,
    quizCorrect: run.correct,
    quizTotal: e.checkpoints.length,
    avgHr: w.avgHr,
  );
  await ref.read(eventResultsProvider.notifier).add(r);
  ref.invalidate(personalBestsProvider);
  return r;
}

/// XP โบนัสของงานวิ่ง (ครั้งเดียวต่อกิจกรรม) — ค่าตัวอย่างจาก [EventPoints]
Future<Award> awardEvent(WidgetRef ref, EventResult r) =>
    ref.read(progressProvider.notifier).award('event-${r.eventId}-${r.workoutId}', xp: EventPoints.of(r).xp);
