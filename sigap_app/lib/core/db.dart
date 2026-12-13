import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../data/models/kandang.dart';
import '../data/models/kandang_status.dart';

/// Penyimpanan lokal. Semua data hanya di HP (PRD: tanpa server untuk data pengguna).
abstract class LocalStore {
  static Future<LocalStore> open() async => kIsWeb ? MemoryStore() : await SqliteStore.open();

  Future<List<Kandang>> kandangList();
  Future<int> insertKandang(Kandang k);
  Future<void> deleteKandang(int id);
  Future<void> setKandangMeta(int id, {String? gunungKode, String? lastDecision});

  Future<Map<int, KandangStatus>> statusCache();
  Future<void> putStatus(int kandangId, KandangStatus s);

  Future<Set<String>> checklistDone(int kandangId);
  Future<void> setChecklist(int kandangId, int level, int itemId, bool done);

  Future<String?> getSetting(String key);
  Future<void> setSetting(String key, String? value);

  // Baris generik untuk tabel Tanya SIGAP (chat_messages, checks, followup_reminders).
  // where hanya berbentuk "kolom = ? AND kolom = ?".
  Future<void> insertRow(String table, Map<String, Object?> row);
  Future<List<Map<String, Object?>>> rows(String table, {String? where, List<Object?>? args, String? orderBy});
  Future<void> updateRows(String table, Map<String, Object?> values, {String? where, List<Object?>? args});
  Future<void> deleteRows(String table, {String? where, List<Object?>? args});
}

/// Tabel Tanya SIGAP (PRD Fitur AI: model data). Dibuat juga saat migrasi dari versi 1.
Future<void> _createTanyaTables(DatabaseExecutor db) async {
  await db.execute('''CREATE TABLE IF NOT EXISTS chat_messages(
    id TEXT PRIMARY KEY, session_id TEXT NOT NULL, role TEXT NOT NULL, type TEXT NOT NULL,
    payload_json TEXT NOT NULL, created_at TEXT NOT NULL)''');
  await db.execute('CREATE INDEX IF NOT EXISTS chat_messages_session ON chat_messages(session_id)');
  await db.execute('''CREATE TABLE IF NOT EXISTS checks(
    id TEXT PRIMARY KEY, session_id TEXT NOT NULL,
    kandang_id INTEGER NOT NULL REFERENCES kandang(id) ON DELETE CASCADE,
    topic TEXT NOT NULL, species TEXT, age_group TEXT, answers_json TEXT NOT NULL,
    status TEXT NOT NULL, reasons_json TEXT NOT NULL, card_ids_json TEXT NOT NULL,
    ash_event_id TEXT, rules_version TEXT NOT NULL, created_at TEXT NOT NULL)''');
  await db.execute('''CREATE TABLE IF NOT EXISTS followup_reminders(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    kandang_id INTEGER NOT NULL REFERENCES kandang(id) ON DELETE CASCADE,
    ash_event_id TEXT NOT NULL, due_day INTEGER NOT NULL, due_at TEXT NOT NULL,
    done INTEGER NOT NULL DEFAULT 0, UNIQUE(kandang_id, ash_event_id, due_day))''');
}

class SqliteStore implements LocalStore {
  final Database db;
  SqliteStore._(this.db);

  static Future<SqliteStore> open() async {
    final path = p.join(await getDatabasesPath(), 'sigap.db');
    final db = await openDatabase(
      path,
      version: 2,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        await db.execute('''CREATE TABLE kandang(
          id INTEGER PRIMARY KEY AUTOINCREMENT, nama TEXT NOT NULL,
          lat REAL NOT NULL, lng REAL NOT NULL, gunung_kode TEXT,
          dibuat_pada TEXT NOT NULL, last_decision TEXT)''');
        await db.execute('''CREATE TABLE ternak(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          kandang_id INTEGER NOT NULL REFERENCES kandang(id) ON DELETE CASCADE,
          jenis TEXT NOT NULL, jumlah INTEGER NOT NULL CHECK(jumlah > 0))''');
        // Disimpan per kandang (bukan per gunung) karena jarak dan zona bergantung titik kandang.
        await db.execute('''CREATE TABLE status_cache(
          kandang_id INTEGER PRIMARY KEY REFERENCES kandang(id) ON DELETE CASCADE,
          gunung_kode TEXT, level INTEGER, radius_km REAL, rekomendasi TEXT,
          json TEXT NOT NULL, diambil_pada TEXT NOT NULL)''');
        await db.execute('''CREATE TABLE checklist_progress(
          kandang_id INTEGER NOT NULL REFERENCES kandang(id) ON DELETE CASCADE,
          level INTEGER NOT NULL, item_id INTEGER NOT NULL, selesai INTEGER NOT NULL,
          PRIMARY KEY(kandang_id, level, item_id))''');
        await db.execute('CREATE TABLE setting(key TEXT PRIMARY KEY, value TEXT)');
        await _createTanyaTables(db);
      },
      onUpgrade: (db, from, _) async {
        if (from < 2) await _createTanyaTables(db);
      },
    );
    return SqliteStore._(db);
  }

  @override
  Future<List<Kandang>> kandangList() async {
    final rows = await db.query('kandang', orderBy: 'id');
    final tern = await db.query('ternak', orderBy: 'id');
    return [
      for (final r in rows)
        Kandang(
          id: r['id'] as int,
          nama: r['nama'] as String,
          lat: r['lat'] as double,
          lng: r['lng'] as double,
          gunungKode: r['gunung_kode'] as String?,
          dibuatPada: DateTime.parse(r['dibuat_pada'] as String),
          lastDecision: r['last_decision'] as String?,
          ternak: [
            for (final t in tern.where((t) => t['kandang_id'] == r['id']))
              Ternak(t['jenis'] as String, t['jumlah'] as int),
          ],
        ),
    ];
  }

  @override
  Future<int> insertKandang(Kandang k) => db.transaction((tx) async {
        final id = await tx.insert('kandang', {
          'nama': k.nama,
          'lat': k.lat,
          'lng': k.lng,
          'gunung_kode': k.gunungKode,
          'dibuat_pada': k.dibuatPada.toIso8601String(),
        });
        for (final t in k.ternak) {
          await tx.insert('ternak', {'kandang_id': id, 'jenis': t.jenis, 'jumlah': t.jumlah});
        }
        return id;
      });

  @override
  Future<void> deleteKandang(int id) => db.delete('kandang', where: 'id = ?', whereArgs: [id]);

  @override
  Future<void> setKandangMeta(int id, {String? gunungKode, String? lastDecision}) async {
    final v = <String, Object?>{
      if (gunungKode != null) 'gunung_kode': gunungKode,
      if (lastDecision != null) 'last_decision': lastDecision,
    };
    if (v.isNotEmpty) await db.update('kandang', v, where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<Map<int, KandangStatus>> statusCache() async {
    final rows = await db.query('status_cache');
    final out = <int, KandangStatus>{};
    for (final r in rows) {
      try {
        out[r['kandang_id'] as int] =
            KandangStatus.fromJson(jsonDecode(r['json'] as String) as Map<String, dynamic>);
      } catch (_) {/* cache rusak diabaikan */}
    }
    return out;
  }

  @override
  Future<void> putStatus(int kandangId, KandangStatus s) => db.insert(
        'status_cache',
        {
          'kandang_id': kandangId,
          'gunung_kode': s.volcanoCode,
          'level': s.officialLevel,
          'radius_km': s.radiusKm,
          'rekomendasi': s.recommendation,
          'json': jsonEncode(s.toJson()),
          'diambil_pada': s.fetchedAt.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<Set<String>> checklistDone(int kandangId) async {
    final rows = await db.query('checklist_progress',
        where: 'kandang_id = ? AND selesai = 1', whereArgs: [kandangId]);
    return {for (final r in rows) '${r['level']}.${r['item_id']}'};
  }

  @override
  Future<void> setChecklist(int kandangId, int level, int itemId, bool done) => db.insert(
        'checklist_progress',
        {'kandang_id': kandangId, 'level': level, 'item_id': itemId, 'selesai': done ? 1 : 0},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<String?> getSetting(String key) async {
    final r = await db.query('setting', where: 'key = ?', whereArgs: [key]);
    return r.isEmpty ? null : r.first['value'] as String?;
  }

  @override
  Future<void> setSetting(String key, String? value) => db.insert(
      'setting', {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> insertRow(String table, Map<String, Object?> row) => db.insert(table, row,
      // Pengingat yang sudah ada tidak ditimpa (status "done" tetap).
      conflictAlgorithm: table == 'followup_reminders' ? ConflictAlgorithm.ignore : ConflictAlgorithm.replace);

  @override
  Future<List<Map<String, Object?>>> rows(String table, {String? where, List<Object?>? args, String? orderBy}) =>
      db.query(table, where: where, whereArgs: args, orderBy: orderBy);

  @override
  Future<void> updateRows(String table, Map<String, Object?> values, {String? where, List<Object?>? args}) =>
      db.update(table, values, where: where, whereArgs: args);

  @override
  Future<void> deleteRows(String table, {String? where, List<Object?>? args}) =>
      db.delete(table, where: where, whereArgs: args);
}

/// Penyimpanan di memori untuk uji tampilan di browser dan unit test.
class MemoryStore implements LocalStore {
  final _k = <Kandang>[];
  final _s = <int, KandangStatus>{};
  final _c = <int, Set<String>>{};
  final _set = <String, String?>{};
  int _next = 1;

  @override
  Future<List<Kandang>> kandangList() async => List.of(_k);

  @override
  Future<int> insertKandang(Kandang k) async {
    final id = _next++;
    _k.add(Kandang(
        id: id,
        nama: k.nama,
        lat: k.lat,
        lng: k.lng,
        gunungKode: k.gunungKode,
        dibuatPada: k.dibuatPada,
        ternak: k.ternak));
    return id;
  }

  @override
  Future<void> deleteKandang(int id) async {
    _k.removeWhere((k) => k.id == id);
    _s.remove(id);
    _c.remove(id);
  }

  @override
  Future<void> setKandangMeta(int id, {String? gunungKode, String? lastDecision}) async {
    final i = _k.indexWhere((k) => k.id == id);
    if (i >= 0) _k[i] = _k[i].copyWith(gunungKode: gunungKode, lastDecision: lastDecision);
  }

  @override
  Future<Map<int, KandangStatus>> statusCache() async => Map.of(_s);

  @override
  Future<void> putStatus(int kandangId, KandangStatus s) async => _s[kandangId] = s;

  @override
  Future<Set<String>> checklistDone(int kandangId) async => Set.of(_c[kandangId] ?? {});

  @override
  Future<void> setChecklist(int kandangId, int level, int itemId, bool done) async {
    final s = _c.putIfAbsent(kandangId, () => {});
    done ? s.add('$level.$itemId') : s.remove('$level.$itemId');
  }

  @override
  Future<String?> getSetting(String key) async => _set[key];

  @override
  Future<void> setSetting(String key, String? value) async => _set[key] = value;

  final _tables = <String, List<Map<String, Object?>>>{};
  int _rowId = 1;

  bool _match(Map<String, Object?> r, String? where, List<Object?>? args) {
    if (where == null) return true;
    final cols = where.split(RegExp(r'\s+AND\s+', caseSensitive: false)).map((c) => c.split('=').first.trim()).toList();
    for (var i = 0; i < cols.length; i++) {
      if (r[cols[i]] != args![i]) return false;
    }
    return true;
  }

  @override
  Future<void> insertRow(String table, Map<String, Object?> row) async {
    final t = _tables.putIfAbsent(table, () => []);
    final r = {...row};
    if (table == 'followup_reminders') {
      if (t.any((x) =>
          x['kandang_id'] == r['kandang_id'] && x['ash_event_id'] == r['ash_event_id'] && x['due_day'] == r['due_day'])) {
        return;
      }
      r['id'] ??= _rowId++;
    }
    t.removeWhere((x) => r['id'] != null && x['id'] == r['id']);
    t.add(r);
  }

  @override
  Future<List<Map<String, Object?>>> rows(String table, {String? where, List<Object?>? args, String? orderBy}) async {
    final out = [for (final r in _tables[table] ?? const <Map<String, Object?>>[]) if (_match(r, where, args)) {...r}];
    if (orderBy != null) {
      final parts = orderBy.split(' ');
      final desc = parts.length > 1 && parts[1].toUpperCase() == 'DESC';
      out.sort((a, b) {
        final c = Comparable.compare(a[parts[0]] as Comparable, b[parts[0]] as Comparable);
        return desc ? -c : c;
      });
    }
    return out;
  }

  @override
  Future<void> updateRows(String table, Map<String, Object?> values, {String? where, List<Object?>? args}) async {
    for (final r in _tables[table] ?? const <Map<String, Object?>>[]) {
      if (_match(r, where, args)) r.addAll(values);
    }
  }

  @override
  Future<void> deleteRows(String table, {String? where, List<Object?>? args}) async =>
      _tables[table]?.removeWhere((r) => _match(r, where, args));
}
