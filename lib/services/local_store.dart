import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:shamsi_date/shamsi_date.dart';

class VaultEntry {
  const VaultEntry({required this.id, required this.title, required this.body, required this.createdAt});
  final int id;
  final String title;
  final String body;
  final DateTime createdAt;
}

class MoeinTask {
  const MoeinTask({required this.id, required this.title, required this.done, required this.createdAt, this.dueAt, this.priority = 1, this.replacedByTaskId, this.replacesTaskId});
  final int id;
  final String title;
  final bool done;
  final DateTime createdAt;
  final DateTime? dueAt;
  /// 0 = low, 1 = normal, 2 = high
  final int priority;
  final int? replacedByTaskId;
  final int? replacesTaskId;
}

class MoeinLetter {
  const MoeinLetter({required this.id, required this.number, required this.title, required this.category, required this.createdAt});
  final int id;
  final String number;
  final String title;
  final String category;
  final DateTime createdAt;
}

class LocalStore {
  LocalStore._();
  static final LocalStore instance = LocalStore._();
  static const _storage = FlutterSecureStorage();
  static const _keyName = 'moein_vault_aes_key_v1';
  final _cipher = AesGcm.with256bits();
  Database? _db;
  SecretKey? _key;

  Future<void> initialize() async {
    if (_db != null) return;
    final dbPath = await getDatabasesPath();
    _db = await openDatabase(p.join(dbPath, 'moein_local.db'), version: 4,
      onCreate: (db, version) async {
        await db.execute('''CREATE TABLE vault_items (id INTEGER PRIMARY KEY AUTOINCREMENT, title_cipher TEXT NOT NULL, title_nonce TEXT NOT NULL, title_mac TEXT NOT NULL, body_cipher TEXT NOT NULL, body_nonce TEXT NOT NULL, body_mac TEXT NOT NULL, created_at TEXT NOT NULL)''');
        await db.execute('''CREATE TABLE tasks (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, done INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL, due_at TEXT, priority INTEGER NOT NULL DEFAULT 1, replaced_by_id INTEGER, replaces_task_id INTEGER)''');
        await db.execute('CREATE INDEX idx_tasks_due_priority ON tasks(due_at, priority, done)');
        await db.execute('''CREATE TABLE letters (id INTEGER PRIMARY KEY AUTOINCREMENT, number TEXT NOT NULL UNIQUE, title TEXT NOT NULL, category TEXT NOT NULL, created_at TEXT NOT NULL)''');
        await db.execute('CREATE INDEX idx_letters_number ON letters(number)');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''CREATE TABLE tasks (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, done INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL)''');
          await db.execute('''CREATE TABLE letters (id INTEGER PRIMARY KEY AUTOINCREMENT, number TEXT NOT NULL UNIQUE, title TEXT NOT NULL, category TEXT NOT NULL, created_at TEXT NOT NULL)''');
          await db.execute('CREATE INDEX idx_letters_number ON letters(number)');
        }
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE tasks ADD COLUMN due_at TEXT');
          await db.execute('ALTER TABLE tasks ADD COLUMN priority INTEGER NOT NULL DEFAULT 1');
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE tasks ADD COLUMN replaced_by_id INTEGER');
          await db.execute('ALTER TABLE tasks ADD COLUMN replaces_task_id INTEGER');
          await db.execute('CREATE INDEX idx_tasks_due_priority ON tasks(due_at, priority, done)');
        }
      });
    await _loadOrCreateKey();
  }

  Future<void> _loadOrCreateKey() async {
    final existing = await _storage.read(key: _keyName);
    if (existing != null) { _key = SecretKey(base64Decode(existing)); return; }
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    await _storage.write(key: _keyName, value: base64Encode(bytes));
    _key = SecretKey(bytes);
  }

  Future<Map<String, String>> _encrypt(String value) async {
    final box = await _cipher.encrypt(utf8.encode(value), secretKey: _key!);
    return {'cipher': base64Encode(box.cipherText), 'nonce': base64Encode(box.nonce), 'mac': base64Encode(box.mac.bytes)};
  }

  Future<String> _decrypt(Map<String, Object?> row, String prefix) async {
    final box = SecretBox(base64Decode(row['${prefix}_cipher']! as String), nonce: base64Decode(row['${prefix}_nonce']! as String), mac: Mac(base64Decode(row['${prefix}_mac']! as String)));
    return utf8.decode(await _cipher.decrypt(box, secretKey: _key!));
  }

  Future<int> saveVaultEntry({required String title, required String body}) async {
    await initialize(); final t = await _encrypt(title); final b = await _encrypt(body);
    return _db!.insert('vault_items', {'title_cipher': t['cipher'], 'title_nonce': t['nonce'], 'title_mac': t['mac'], 'body_cipher': b['cipher'], 'body_nonce': b['nonce'], 'body_mac': b['mac'], 'created_at': DateTime.now().toUtc().toIso8601String()});
  }

  Future<List<VaultEntry>> searchVault(String query) async {
    await initialize(); final rows = await _db!.query('vault_items', orderBy: 'created_at DESC');
    final result = <VaultEntry>[]; final needle = query.trim().toLowerCase();
    for (final row in rows) {
      final title = await _decrypt(row, 'title'); final body = await _decrypt(row, 'body');
      if (needle.isEmpty || title.toLowerCase().contains(needle) || body.toLowerCase().contains(needle)) {
        result.add(VaultEntry(id: row['id']! as int, title: title, body: body, createdAt: DateTime.parse(row['created_at']! as String).toLocal()));
      }
    }
    return result;
  }
  Future<void> deleteVaultEntry(int id) async { await initialize(); await _db!.delete('vault_items', where: 'id = ?', whereArgs: [id]); }

  Future<int> addTask(String title, {DateTime? dueAt, int priority = 1}) async {
    await initialize();
    return _db!.insert('tasks', {
      'title': title,
      'done': 0,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'due_at': dueAt?.toUtc().toIso8601String(),
      'priority': priority.clamp(0, 2).toInt(),
    });
  }

  Future<void> updateTask(int id, {required String title, DateTime? dueAt, required int priority}) async {
    await initialize();
    await _db!.update('tasks', {
      'title': title,
      'due_at': dueAt?.toUtc().toIso8601String(),
      'priority': priority.clamp(0, 2),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> replaceTask(int oldTaskId, String newTitle, {DateTime? dueAt, required int priority}) async {
    await initialize();
    await _db!.transaction((txn) async {
      final oldRows = await txn.query('tasks', columns: ['id', 'replaced_by_id'], where: 'id = ?', whereArgs: [oldTaskId], limit: 1);
      if (oldRows.isEmpty) throw StateError('کار اصلی پیدا نشد.');
      if (oldRows.first['replaced_by_id'] != null) throw StateError('این کار قبلاً جایگزین شده است.');
      final newId = await txn.insert('tasks', {
        'title': newTitle,
        'done': 0,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'due_at': dueAt?.toUtc().toIso8601String(),
        'priority': priority.clamp(0, 2).toInt(),
        'replaces_task_id': oldTaskId,
      });
      await txn.update('tasks', {'replaced_by_id': newId}, where: 'id = ?', whereArgs: [oldTaskId]);
    });
  }

  Future<void> rescheduleTask(int id, DateTime dueAt) async {
    await initialize();
    await _db!.update('tasks', {'due_at': dueAt.toUtc().toIso8601String()}, where: 'id = ? AND replaced_by_id IS NULL', whereArgs: [id]);
  }

  Future<List<MoeinTask>> getTasks() async {
    await initialize();
    final rows = await _db!.query('tasks', orderBy: 'CASE WHEN replaced_by_id IS NULL THEN 0 ELSE 1 END ASC, done ASC, CASE WHEN due_at IS NULL THEN 1 ELSE 0 END ASC, due_at ASC, CASE priority WHEN 2 THEN 0 WHEN 1 THEN 1 ELSE 2 END ASC, created_at ASC');
    return rows.map((r) => MoeinTask(
      id: r['id'] as int,
      title: r['title'] as String,
      done: (r['done'] as int) == 1,
      createdAt: DateTime.parse(r['created_at'] as String).toLocal(),
      dueAt: r['due_at'] == null ? null : DateTime.parse(r['due_at'] as String).toLocal(),
      priority: (r['priority'] as int?) ?? 1,
      replacedByTaskId: r['replaced_by_id'] as int?,
      replacesTaskId: r['replaces_task_id'] as int?,
    )).toList();
  }
  Future<void> setTaskDone(int id, bool done) async { await initialize(); await _db!.update('tasks', {'done': done ? 1 : 0}, where: 'id = ?', whereArgs: [id]); }
  Future<void> deleteTask(int id) async { await initialize(); await _db!.delete('tasks', where: 'id = ?', whereArgs: [id]); }

  /// Generates a unique daily indicator number: YYYY/MM/DD-NNN (Jalali).
  /// SQLite transaction keeps simultaneous registrations from sharing a number.
  Future<int> addLetter({required String title, required String category}) async {
    await initialize();
    final now = DateTime.now();
    final jalali = Jalali.fromDateTime(now);
    final datePrefix =
        '${jalali.year}/${jalali.month.toString().padLeft(2, '0')}/${jalali.day.toString().padLeft(2, '0')}';
    return _db!.transaction((txn) async {
      final rows = await txn.rawQuery(
        'SELECT COUNT(*) AS total FROM letters WHERE number LIKE ?',
        ['$datePrefix-%'],
      );
      final next = (rows.first['total'] as int? ?? 0) + 1;
      final number = '$datePrefix-${next.toString().padLeft(3, '0')}';
      return txn.insert('letters', {
        'number': number,
        'title': title,
        'category': category,
        'created_at': now.toUtc().toIso8601String(),
      });
    });
  }
  Future<List<MoeinLetter>> searchLetters(String query) async { await initialize(); final q = query.trim(); final rows = await _db!.query('letters', where: q.isEmpty ? null : 'number LIKE ? OR title LIKE ? OR category LIKE ?', whereArgs: q.isEmpty ? null : ['%$q%', '%$q%', '%$q%'], orderBy: 'created_at DESC'); return rows.map((r) => MoeinLetter(id: r['id'] as int, number: r['number'] as String, title: r['title'] as String, category: r['category'] as String, createdAt: DateTime.parse(r['created_at'] as String))).toList(); }
}
