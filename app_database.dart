import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/contact.dart';

/// Local-first SQLite store. Phase 1 scope only: outreach_lists,
/// contacts, dnc_numbers. Phase 2+ tables (call_sessions, call_records,
/// follow_ups, tags, audit_logs) are NOT created here yet — see
/// README.md "Database" section for the planned schema and why they're
/// deferred until the calling-session engineering task.
class AppDatabase {
  AppDatabase._internal();
  static final AppDatabase instance = AppDatabase._internal();
  static Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'crm_autodialer.db');
    return openDatabase(
      path,
      version: 1,
      onCreate: _onCreate,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE outreach_lists (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        source_file_name TEXT,
        created_at TEXT NOT NULL,
        total_count INTEGER NOT NULL DEFAULT 0,
        valid_count INTEGER NOT NULL DEFAULT 0,
        invalid_count INTEGER NOT NULL DEFAULT 0,
        duplicate_count INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE contacts (
        id TEXT PRIMARY KEY,
        outreach_list_id TEXT NOT NULL,
        customer_name TEXT,
        first_name TEXT,
        last_name TEXT,
        phone_raw TEXT NOT NULL,
        phone_national TEXT,
        phone_e164 TEXT,
        alt_phone_raw TEXT,
        alt_phone_national TEXT,
        email TEXT,
        company TEXT,
        city TEXT,
        state TEXT,
        address TEXT,
        lead_id TEXT,
        source TEXT,
        custom_fields_json TEXT,
        phone_valid INTEGER NOT NULL DEFAULT 0,
        phone_invalid_reason TEXT,
        is_duplicate INTEGER NOT NULL DEFAULT 0,
        duplicate_of_contact_id TEXT,
        call_status TEXT NOT NULL DEFAULT 'pending',
        dnc INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        FOREIGN KEY (outreach_list_id) REFERENCES outreach_lists (id) ON DELETE CASCADE
      )
    ''');
    // Every query in the calling session, dedup check, and list-progress
    // screen filters by (outreach_list_id, phone_national, call_status)
    // — this is the index that keeps those fast past 10k contacts.
    await db.execute(
        'CREATE INDEX idx_contacts_list ON contacts (outreach_list_id)');
    await db.execute(
        'CREATE INDEX idx_contacts_phone ON contacts (phone_national)');
    await db.execute(
        'CREATE INDEX idx_contacts_status ON contacts (outreach_list_id, call_status)');

    await db.execute('''
      CREATE TABLE dnc_numbers (
        phone_national TEXT PRIMARY KEY,
        reason TEXT,
        added_by TEXT,
        created_at TEXT NOT NULL
      )
    ''');
  }

  // ---------------- Outreach lists ----------------

  Future<void> insertOutreachList({
    required String id,
    required String name,
    String? sourceFileName,
  }) async {
    final db = await database;
    await db.insert('outreach_lists', {
      'id': id,
      'name': name,
      'source_file_name': sourceFileName,
      'created_at': DateTime.now().toIso8601String(),
      'total_count': 0,
      'valid_count': 0,
      'invalid_count': 0,
      'duplicate_count': 0,
    });
  }

  Future<void> updateOutreachListCounts({
    required String id,
    required int total,
    required int valid,
    required int invalid,
    required int duplicate,
  }) async {
    final db = await database;
    await db.update(
      'outreach_lists',
      {
        'total_count': total,
        'valid_count': valid,
        'invalid_count': invalid,
        'duplicate_count': duplicate,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> getOutreachLists() async {
    final db = await database;
    return db.query('outreach_lists', orderBy: 'created_at DESC');
  }

  // ---------------- Contacts ----------------

  /// Bulk insert via a single transaction/batch — required for Phase 1's
  /// "10,000+ contacts without freezing" target. Individual `insert()`
  /// calls per row (no batch) were the first thing profiled out.
  Future<void> insertContactsBatch(List<Contact> contacts) async {
    final db = await database;
    final batch = db.batch();
    for (final c in contacts) {
      batch.insert('contacts', c.toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  /// Returns the set of phone_national values already present in this
  /// outreach list, for cross-batch duplicate detection (e.g. importing
  /// a second file into a list that already has contacts).
  Future<Set<String>> getExistingNationalNumbers(String outreachListId) async {
    final db = await database;
    final rows = await db.query(
      'contacts',
      columns: ['phone_national'],
      where: 'outreach_list_id = ? AND phone_national IS NOT NULL',
      whereArgs: [outreachListId],
    );
    return rows.map((r) => r['phone_national'] as String).toSet();
  }

  /// Paginated fetch — the UI must never query/render all contacts at
  /// once (see Phase 1 performance requirement).
  Future<List<Map<String, Object?>>> getContactsPage({
    required String outreachListId,
    int limit = 100,
    int offset = 0,
  }) async {
    final db = await database;
    return db.query(
      'contacts',
      where: 'outreach_list_id = ?',
      whereArgs: [outreachListId],
      limit: limit,
      offset: offset,
      orderBy: 'created_at ASC',
    );
  }

  // ---------------- DNC ----------------

  Future<bool> isDnc(String phoneNational) async {
    final db = await database;
    final rows = await db.query(
      'dnc_numbers',
      where: 'phone_national = ?',
      whereArgs: [phoneNational],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> addToDnc(String phoneNational, {String? reason}) async {
    final db = await database;
    await db.insert(
      'dnc_numbers',
      {
        'phone_national': phoneNational,
        'reason': reason,
        'added_by': 'agent',
        'created_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
