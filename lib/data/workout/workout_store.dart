import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../route/route_models.dart';
import 'workout_models.dart';

/// ที่เก็บกิจกรรม (bounded context แยกจากข้อมูลสุขภาพ — ไฟล์ฐานข้อมูลของตัวเอง)
abstract class WorkoutStore {
  Future<List<Workout>> list({int limit = 100});
  Future<Workout?> get(String id);
  Future<void> save(Workout w);
  Future<void> delete(String id);

  /// checkpoint ของการบันทึกที่ค้างอยู่ (กู้คืนหลังแอปถูกปิด) — JSON
  Future<String?> loadSession();
  Future<void> saveSession(String? json);

  // ---- เส้นทาง (Route) ----
  Future<List<RouteDef>> routes();
  Future<RouteDef?> route(String id);
  Future<void> saveRoute(RouteDef r);
  Future<void> deleteRoute(String id);
}

const _routesTable = 'CREATE TABLE routes(id TEXT PRIMARY KEY, name TEXT NOT NULL, created INTEGER NOT NULL, data TEXT NOT NULL)';

class SqliteWorkoutStore implements WorkoutStore {
  SqliteWorkoutStore._(this._db);
  final Database _db;

  static Future<SqliteWorkoutStore> open() async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), 'hunter_activity.db'),
      version: 2,
      onUpgrade: (db, from, to) async {
        if (from < 2) await db.execute(_routesTable);
      },
      onCreate: (db, _) async {
        await db.execute(_routesTable);
        await db.execute('''
          CREATE TABLE workouts(
            id TEXT PRIMARY KEY,
            sport TEXT NOT NULL,
            started INTEGER NOT NULL,
            ended INTEGER NOT NULL,
            tz TEXT NOT NULL,
            elapsed INTEGER NOT NULL,
            moving INTEGER NOT NULL,
            distance REAL, avg_hr INTEGER, max_hr INTEGER, kcal REAL,
            title TEXT, revision INTEGER NOT NULL DEFAULT 1,
            data TEXT
          )''');
        await db.execute('CREATE INDEX idx_workouts_started ON workouts(started)');
        await db.execute('CREATE TABLE session(id INTEGER PRIMARY KEY CHECK (id = 1), json TEXT NOT NULL)');
      },
    );
    return SqliteWorkoutStore._(db);
  }

  @override
  Future<List<Workout>> list({int limit = 100}) async =>
      [for (final r in await _db.query('workouts', orderBy: 'started DESC', limit: limit)) Workout.fromRow(r)];

  @override
  Future<Workout?> get(String id) async {
    final r = await _db.query('workouts', where: 'id = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : Workout.fromRow(r.first);
  }

  @override
  Future<void> save(Workout w) => _db.insert('workouts', w.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> delete(String id) => _db.delete('workouts', where: 'id = ?', whereArgs: [id]);

  @override
  Future<String?> loadSession() async {
    final r = await _db.query('session', where: 'id = 1');
    return r.isEmpty ? null : r.first['json'] as String;
  }

  @override
  Future<void> saveSession(String? json) async {
    if (json == null) {
      await _db.delete('session');
    } else {
      await _db.insert('session', {'id': 1, 'json': json}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  @override
  Future<List<RouteDef>> routes() async =>
      [for (final r in await _db.query('routes', orderBy: 'created DESC')) RouteDef.fromRow(r)];

  @override
  Future<RouteDef?> route(String id) async {
    final r = await _db.query('routes', where: 'id = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : RouteDef.fromRow(r.first);
  }

  @override
  Future<void> saveRoute(RouteDef r) => _db.insert('routes', r.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> deleteRoute(String id) => _db.delete('routes', where: 'id = ?', whereArgs: [id]);
}

/// ใช้บนเว็บ (พรีวิว) — ไม่เก็บถาวร
class MemoryWorkoutStore implements WorkoutStore {
  final _items = <String, Workout>{};
  String? _session;

  @override
  Future<List<Workout>> list({int limit = 100}) async =>
      (_items.values.toList()..sort((a, b) => b.startedAt.compareTo(a.startedAt))).take(limit).toList();

  @override
  Future<Workout?> get(String id) async => _items[id];

  @override
  Future<void> save(Workout w) async => _items[w.id] = w;

  @override
  Future<void> delete(String id) async => _items.remove(id);

  @override
  Future<String?> loadSession() async => _session;

  @override
  Future<void> saveSession(String? json) async => _session = json;

  final _routes = <String, RouteDef>{};

  @override
  Future<List<RouteDef>> routes() async =>
      _routes.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<RouteDef?> route(String id) async => _routes[id];

  @override
  Future<void> saveRoute(RouteDef r) async => _routes[r.id] = r;

  @override
  Future<void> deleteRoute(String id) async => _routes.remove(id);
}
