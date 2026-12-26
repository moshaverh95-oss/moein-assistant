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
  const MoeinTask({
    required this.id, required this.title, required this.done, required this.createdAt,
    this.dueAt, this.plannedAt, this.priority = 1, this.estimatedMinutes = 30,
    this.replacedById, this.replacementReason,
  });
  final int id;
  final String title;
  final bool done;
  final DateTime createdAt;
  final DateTime? dueAt;
  final DateTime? plannedAt;
  final int priority;
  final int estimatedMinutes;
  final int? replacedById;
  final String? replacementReason;
  bool get isReplaced => replacedById != null;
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
        await db.execute('''CREATE TABLE tasks (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, done INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL, due_at TEXT, priority INTEGER NOT NULL DEFAULT 1, planned_at TEXT, estimated_minutes INTEGER NOT NULL DEFAULT 30, replaced_by_id INTEGER, replacement_reason TEXT)''');
        await db.execute('''CREATE TABLE letters (id INTEGER PRIMARY KEY AUTOINCREMENT, number TEXT NOT NULL UNIQUE, title TEXT NOT NULL, category TEXT NOT NULL, created_at TEXT NOT NULL)''');
        await db.execute('CREATE INDEX idx_letters_number ON letters(number)');
        await db.execute('CREATE INDEX idx_tasks_planned_at ON tasks(planned_at)');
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
          await db.execute('ALTER TABLE tasks ADD COLUMN planned_at TEXT');
          await db.execute('ALTER TABLE tasks ADD COLUMN estimated_minutes INTEGER NOT NULL DEFAULT 30');
          await db.execute('ALTER TABLE tasks ADD COLUMN replaced_by_id INTEGER');
          await db.execute('ALTER TABLE tasks ADD COLUMN replacement_reason TEXT');
          await db.execute('CREATE INDEX idx_tasks_planned_at ON tasks(planned_at)');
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

  Future<int> addTask(String title, {DateTime? dueAt, DateTime? plannedAt, int priority = 1, int estimatedMinutes = 30}) async {
    await initialize();
    return _db!.insert('tasks', {
      'title': title, 'done': 0, 'created_at': DateTime.now().toUtc().toIso8601String(),
      'due_at': dueAt?.toUtc().toIso8601String(), 'planned_at': plannedAt?.toUtc().toIso8601String(),
      'priority': priority.clamp(0, 2).toInt(), 'estimated_minutes': estimatedMinutes.clamp(5, 600).toInt(),
    });
  }

  Future<void> updateTask(int id, {required String title, DateTime? dueAt, DateTime? plannedAt, required int priority, int estimatedMinutes = 30}) async {
    await initialize();
    await _db!.update('tasks', {
      'title': title, 'due_at': dueAt?.toUtc().toIso8601String(),
      'planned_at': plannedAt?.toUtc().toIso8601String(),
      'priority': priority.clamp(0, 2), 'estimated_minutes': estimatedMinutes.clamp(5, 600),
    }, where: 'id = ? AND replaced_by_id IS NULL', whereArgs: [id]);
  }

  Future<int> replaceTask(int oldId, {required String newTitle, required String reason}) async {
    await initialize();
    return _db!.transaction((txn) async {
      final rows = await txn.query('tasks', where: 'id = ? AND replaced_by_id IS NULL', whereArgs: [oldId], limit: 1);
      if (rows.isEmpty) throw StateError('کار اصلی پیدا نشد یا قبلاً جایگزین شده است.');
      final old = rows.first;
      final newId = await txn.insert('tasks', {
        'title': newTitle, 'done': 0, 'created_at': DateTime.now().toUtc().toIso8601String(),
        'due_at': old['due_at'], 'planned_at': old['planned_at'], 'priority': old['priority'],
        'estimated_minutes': old['estimated_minutes'],
      });
      await txn.update('tasks', {'replaced_by_id': newId, 'replacement_reason': reason.trim()},
        where: 'id = ?', whereArgs: [oldId]);
      return newId;
    });
  }

  Future<List<MoeinTask>> getTasks({bool includeReplaced = false}) async {
    await initialize();
    final rows = await _db!.query('tasks',
      where: includeReplaced ? null : 'replaced_by_id IS NULL',
      orderBy: 'replaced_by_id IS NOT NULL ASC, done ASC, CASE priority WHEN 2 THEN 0 WHEN 1 THEN 1 ELSE 2 END ASC, planned_at IS NULL ASC, planned_at ASC, due_at IS NULL ASC, due_at ASC, created_at DESC');
    return rows.map((r) => MoeinTask(
      id: r['id'] as int, title: r['title'] as String, done: (r['done'] as int) == 1,
      createdAt: DateTime.parse(r['created_at'] as String).toLocal(),
      dueAt: r['due_at'] == null ? null : DateTime.parse(r['due_at'] as String).toLocal(),
      plannedAt: r['planned_at'] == null ? null : DateTime.parse(r['planned_at'] as String).toLocal(),
      priority: (r['priority'] as int?) ?? 1, estimatedMinutes: (r['estimated_minutes'] as int?) ?? 30,
      replacedById: r['replaced_by_id'] as int?, replacementReason: r['replacement_reason'] as String?,
    )).toList();
  }
  Future<void> setTaskDone(int id, bool done) async { await initialize(); await _db!.update('tasks', {'done': done ? 1 : 0}, where: 'id = ? AND replaced_by_id IS NULL', whereArgs: [id]); }
  Future<void> deleteTask(int id) async { await initialize(); await _db!.delete('tasks', where: 'id = ?', whereArgs: [id]); }

  /// Generates a unique daily indicator number: YYYY/MM/DD-NNN (Jalali).
  Future<int> addLetter({required String title, required String category}) async {
    await initialize();
    final now = DateTime.now();
    final jalali = Jalali.fromDateTime(now);
    final datePrefix = '${jalali.year}/${jalali.month.toString().padLeft(2, '0')}/${jalali.day.toString().padLeft(2, '0')}';
    return _db!.transaction((txn) async {
      final rows = await txn.rawQuery('SELECT COUNT(*) AS total FROM letters WHERE number LIKE ?', ['$datePrefix-%']);
      final next = (rows.first['total'] as int? ?? 0) + 1;
      final number = '$datePrefix-${next.toString().padLeft(3, '0')}';
      return txn.insert('letters', {'number': number, 'title': title, 'category': category, 'created_at': now.toUtc().toIso8601String()});
    });
  }
  Future<List<MoeinLetter>> searchLetters(String query) async {
    await initialize(); final q = query.trim();
    final rows = await _db!.query('letters', where: q.isEmpty ? null : 'number LIKE ? OR title LIKE ? OR category LIKE ?',
      whereArgs: q.isEmpty ? null : ['%$q%', '%$q%', '%$q%'], orderBy: 'created_at DESC');
    return rows.map((r) => MoeinLetter(id: r['id'] as int, number: r['number'] as String, title: r['title'] as String, category: r['category'] as String, createdAt: DateTime.parse(r['created_at'] as String))).toList();
  }

  /// Creates an authenticated, passphrase-protected backup of all local records
  /// and the vault key required to decrypt existing vault entries.
  Future<String> exportEncryptedBackup(String passphrase) async {
    await initialize();
    if (passphrase.trim().length < 10) {
      throw ArgumentError('رمز پشتیبان باید حداقل ۱۰ نویسه باشد.');
    }
    final payload = <String, Object?>{
      'format': 'moein-backup',
      'version': 1,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'vault_key': await _storage.read(key: _keyName),
      'vault_items': await _db!.query('vault_items'),
      'tasks': await _db!.query('tasks'),
      'letters': await _db!.query('letters'),
    };
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final kdf = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 150000, bits: 256);
    final backupKey = await kdf.deriveKey(secretKey: SecretKey(utf8.encode(passphrase)), nonce: salt);
    final box = await _cipher.encrypt(utf8.encode(jsonEncode(payload)), secretKey: backupKey);
    return jsonEncode({
      'format': 'moein-encrypted-backup',
      'version': 1,
      'kdf': 'PBKDF2-HMAC-SHA256-150000',
      'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'mac': base64Encode(box.mac.bytes),
      'ciphertext': base64Encode(box.cipherText),
    });
  }

  /// Restores a validated backup. SQLite rows are replaced in one transaction.
  Future<void> restoreEncryptedBackup(String encoded, String passphrase) async {
    await initialize();
    final envelope = jsonDecode(encoded) as Map<String, dynamic>;
    if (envelope['format'] != 'moein-encrypted-backup' || envelope['version'] != 1) {
      throw const FormatException('قالب یا نسخه فایل پشتیبان پشتیبانی نمی‌شود.');
    }
    final salt = base64Decode(envelope['salt'] as String);
    final kdf = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 150000, bits: 256);
    final backupKey = await kdf.deriveKey(secretKey: SecretKey(utf8.encode(passphrase)), nonce: salt);
    final box = SecretBox(
      base64Decode(envelope['ciphertext'] as String),
      nonce: base64Decode(envelope['nonce'] as String),
      mac: Mac(base64Decode(envelope['mac'] as String)),
    );
    final clear = utf8.decode(await _cipher.decrypt(box, secretKey: backupKey));
    final payload = jsonDecode(clear) as Map<String, dynamic>;
    if (payload['format'] != 'moein-backup' || payload['version'] != 1 ||
        payload['vault_key'] is! String ||
        payload['vault_items'] is! List || payload['tasks'] is! List || payload['letters'] is! List) {
      throw const FormatException('ساختار اطلاعات پشتیبان معتبر نیست.');
    }
    final restoredKey = payload['vault_key'] as String;
    if (base64Decode(restoredKey).length != 32) {
      throw const FormatException('کلید صندوقچه در فایل پشتیبان معتبر نیست.');
    }
    final oldKey = await _storage.read(key: _keyName);
    try {
      await _storage.write(key: _keyName, value: restoredKey);
      await _db!.transaction((txn) async {
        await txn.delete('vault_items');
        await txn.delete('tasks');
        await txn.delete('letters');
        for (final row in payload['vault_items'] as List) {
          await txn.insert('vault_items', Map<String, Object?>.from(row as Map));
        }
        for (final row in payload['tasks'] as List) {
          await txn.insert('tasks', Map<String, Object?>.from(row as Map));
        }
        for (final row in payload['letters'] as List) {
          await txn.insert('letters', Map<String, Object?>.from(row as Map));
        }
      });
      _key = SecretKey(base64Decode(restoredKey));
    } catch (_) {
      if (oldKey == null) {
        await _storage.delete(key: _keyName);
      } else {
        await _storage.write(key: _keyName, value: oldKey);
      }
      rethrow;
    }
  }
}
