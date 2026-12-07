import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/health_models.dart';
import 'health_store.dart';

/// ฐานข้อมูลในเครื่อง (SQLite) — ข้อมูลสุขภาพไม่ออกจากเครื่อง ยกเว้นสรุปที่ส่งให้ AI
class HealthDb implements HealthStore {
  HealthDb._(this._db);
  final Database _db;

  static Future<HealthDb> open() async {
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, 'hunter_gear.db'),
      version: 2,
      onUpgrade: (db, from, to) async {
        if (from < 2) {
          // v2: กราฟการนอนแบบละเอียด + คะแนนจากสายรัด
          await db.execute('ALTER TABLE sleep ADD COLUMN line TEXT');
          await db.execute('ALTER TABLE sleep ADD COLUMN precise INTEGER');
          await db.execute('ALTER TABLE sleep ADD COLUMN unit INTEGER');
          await db.execute('ALTER TABLE sleep ADD COLUMN extra TEXT');
        }
      },
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE samples(
            type TEXT NOT NULL,
            ts INTEGER NOT NULL,
            v REAL NOT NULL,
            v2 REAL,
            PRIMARY KEY(type, ts)
          )''');
        await db.execute('CREATE INDEX idx_samples_ts ON samples(ts)');
        await db.execute('''
          CREATE TABLE sleep(
            date TEXT PRIMARY KEY,
            start INTEGER, "end" INTEGER,
            total INTEGER NOT NULL, deep INTEGER NOT NULL, light INTEGER NOT NULL,
            wake INTEGER NOT NULL, quality INTEGER NOT NULL,
            line TEXT, precise INTEGER, unit INTEGER, extra TEXT
          )''');
        await db.execute('''
          CREATE TABLE activity(
            date TEXT PRIMARY KEY,
            steps INTEGER NOT NULL, dist REAL NOT NULL, kcal REAL NOT NULL
          )''');
      },
    );
    return HealthDb._(db);
  }

  @override
  Future<void> saveBundle(SyncBundle b) async {
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final s in b.samples) {
        batch.insert('samples', s.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final s in b.sleep) {
        batch.insert('sleep', s.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final a in b.activity) {
        batch.insert('activity', a.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<void> saveSample(HealthSample s) =>
      _db.insert('samples', s.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<List<HealthSample>> samples(MetricType type, DateTime from, [DateTime? to]) async {
    final rows = await _db.query(
      'samples',
      where: 'type = ? AND ts >= ? AND ts < ?',
      whereArgs: [
        type.key,
        from.millisecondsSinceEpoch,
        (to ?? DateTime.now().add(const Duration(days: 1))).millisecondsSinceEpoch,
      ],
      orderBy: 'ts ASC',
    );
    return rows.map(HealthSample.fromRow).toList();
  }

  @override
  Future<List<SleepSession>> sleep(DateTime from) async {
    final rows = await _db.query('sleep', where: 'date >= ?', whereArgs: [dayKey(from)], orderBy: 'date ASC');
    return rows.map(SleepSession.fromRow).toList();
  }

  @override
  Future<List<DailyActivity>> activity(DateTime from) async {
    final rows = await _db.query('activity', where: 'date >= ?', whereArgs: [dayKey(from)], orderBy: 'date ASC');
    return rows.map(DailyActivity.fromRow).toList();
  }

  @override
  Future<void> clear() async {
    await _db.delete('samples');
    await _db.delete('sleep');
    await _db.delete('activity');
  }
}
