import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

import '../../utils/app_logger.dart';
import '../../../features/offline/data/offline_repository.dart'
    show OfflineRepository;

/// Offline sessions schema — referenced by AppDatabase migration v2.
abstract class OfflineSessionsMigration {
  static const schema = OfflineRepository.schemaV2;
}

/// SQLite database singleton with versioned migrations.
///
/// Stores: downloaded pack cards, purchase metadata, offline sync log.
/// All game and social data lives in Supabase — SQLite is offline-only.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const _dbName = 'jma3a.db';
  static const _dbVersion = 6;

  Database? _db;
  Database get db {
    assert(_db != null, 'AppDatabase not opened. Call open() first.');
    return _db!;
  }

  /// Returns the database if open, null otherwise. Use in code that
  /// runs before initialization is guaranteed (e.g. screen initState).
  Database? get safeDb => (_db?.isOpen ?? false) ? _db : null;

  bool get isOpen => _db?.isOpen ?? false;

  Future<void> open() async {
    if (isOpen) return;

    final dbPath = p.join(await getDatabasesPath(), _dbName);

    _db = await openDatabase(
      dbPath,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onConfigure: (db) async {
        await db.rawQuery('PRAGMA foreign_keys = ON');
        await db.rawQuery('PRAGMA journal_mode = WAL');
      },
    );

    AppLogger.info('SQLite database opened: $dbPath (v$_dbVersion)');
  }

  // ── Schema creation ────────────────────────────────────────────────────
  Future<void> _onCreate(Database db, int version) async {
    AppLogger.info('Creating SQLite schema v$version (fresh install)');
    // Run all migrations in order from 1 to current version
    for (var v = 1; v <= version; v++) {
      await _runMigration(db, v);
    }
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    AppLogger.info('Upgrading SQLite $oldVersion → $newVersion');
    for (var v = oldVersion + 1; v <= newVersion; v++) {
      await _runMigration(db, v);
    }
  }

  Future<void> _runMigration(Database db, int version) async {
    switch (version) {
      case 1:
        await _migration001(db);
      case 2:
        await _migration002(db);
      case 3:
        await _migration003(db);
      case 4:
        await _migration004(db);
      case 5:
        await _migration005(db);
      case 6:
        await _migration006(db);
    }
  }

  /// Migration 003: ensure all v1 tables exist (fixes devices that got v2
  /// without v1 running due to the onCreate bug — all CREATE TABLE statements
  /// use IF NOT EXISTS so this is safe to re-run).
  Future<void> _migration003(Database db) async {
    await _migration001(db);
    AppLogger.info('Migration 003: ensured all base tables exist');
  }

  Future<void> _migration002(Database db) async {
    await db.execute(OfflineSessionsMigration.schema);
    AppLogger.info('Migration 002: offline_sessions applied');
  }

  // ── Migration 001: Initial schema ──────────────────────────────────────
  Future<void> _migration001(Database db) async {
    final batch = db.batch();

    // Downloaded packs (header only — cards in pack_cards table)
    batch.execute('''
      CREATE TABLE IF NOT EXISTS packs (
        id            TEXT PRIMARY KEY,
        name_json     TEXT NOT NULL,
        cover_url     TEXT,
        game_type     TEXT NOT NULL,
        language      TEXT NOT NULL DEFAULT 'en',
        price         INTEGER NOT NULL DEFAULT 0,
        server_version INTEGER NOT NULL DEFAULT 1,
        downloaded_at INTEGER NOT NULL,
        expires_at    INTEGER
      )
    ''');

    // Individual cards for each downloaded pack
    batch.execute('''
      CREATE TABLE IF NOT EXISTS pack_cards (
        id           TEXT PRIMARY KEY,
        pack_id      TEXT NOT NULL REFERENCES packs(id) ON DELETE CASCADE,
        content_json TEXT NOT NULL,
        card_type    TEXT NOT NULL,
        difficulty   TEXT NOT NULL DEFAULT 'mild',
        sort_order   INTEGER NOT NULL DEFAULT 0,
        image_path   TEXT
      )
    ''');

    // Alias view for TodRepository compatibility
    batch.execute('''
      CREATE VIEW IF NOT EXISTS pack_cards_cache AS
      SELECT id, pack_id, content_json, card_type, difficulty, sort_order, image_path
      FROM pack_cards
    ''');

    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_cards_pack ON pack_cards(pack_id, sort_order)',
    );

    // Local mirror of server purchase records (for expiry checking offline)
    batch.execute('''
      CREATE TABLE IF NOT EXISTS purchases (
        pack_id      TEXT PRIMARY KEY,
        purchased_at INTEGER NOT NULL,
        expires_at   INTEGER NOT NULL
      )
    ''');

    // Sync log: tracks which packs need re-download
    batch.execute('''
      CREATE TABLE IF NOT EXISTS sync_log (
        pack_id        TEXT PRIMARY KEY,
        server_version INTEGER NOT NULL,
        local_version  INTEGER NOT NULL,
        synced_at      INTEGER NOT NULL
      )
    ''');

    // Room cache — used by RoomCacheService
    batch.execute('''
      CREATE TABLE IF NOT EXISTS cached_rooms (
        id        TEXT PRIMARY KEY,
        data      TEXT NOT NULL,
        cached_at INTEGER NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE IF NOT EXISTS cached_chat_messages (
        id         TEXT PRIMARY KEY,
        room_id    TEXT NOT NULL,
        data       TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');

    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_chat_room ON cached_chat_messages(room_id, created_at)',
    );

    await batch.commit(noResult: true);
    AppLogger.info('Migration 001 applied');
  }

  /// Migration 004: add pack_cover_url to offline_sessions
  Future<void> _migration004(Database db) async {
    // ALTER TABLE only adds if column doesn't exist (SQLite doesn't support IF NOT EXISTS
    // for ADD COLUMN, so we catch the error if it already exists)
    try {
      await db.execute(
        'ALTER TABLE offline_sessions ADD COLUMN pack_cover_url TEXT',
      );
      AppLogger.info('Migration 004: added pack_cover_url to offline_sessions');
    } catch (_) {
      // Column may already exist on fresh installs — safe to ignore
      AppLogger.info('Migration 004: pack_cover_url already exists, skipped');
    }
  }

  Future<void> _migration005(Database db) async {
    // Add local image cache columns to packs table
    for (final col in ['local_cover_path TEXT', 'local_sticker_paths TEXT']) {
      try {
        final colName = col.split(' ').first;
        await db.execute('ALTER TABLE packs ADD COLUMN $col');
        AppLogger.info('Migration 005: added $colName to packs');
      } catch (_) {
        // Column may already exist (fresh installs from migration001) — safe to ignore
      }
    }
  }

  /// Migration 006: drop foreign key from purchases.pack_id.
  /// purchases tracks server-side purchase records — the referenced pack may
  /// not be downloaded locally, causing SQLITE_CONSTRAINT_FOREIGNKEY on insert.
  Future<void> _migration006(Database db) async {
    // SQLite doesn't support DROP CONSTRAINT — recreate without the FK.
    await db.execute('DROP TABLE IF EXISTS purchases_old');
    await db.execute('ALTER TABLE purchases RENAME TO purchases_old');
    await db.execute('''
      CREATE TABLE purchases (
        pack_id      TEXT PRIMARY KEY,
        purchased_at INTEGER NOT NULL,
        expires_at   INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      INSERT OR IGNORE INTO purchases (pack_id, purchased_at, expires_at)
      SELECT pack_id, purchased_at, expires_at FROM purchases_old
    ''');
    await db.execute('DROP TABLE purchases_old');
    AppLogger.info('Migration 006: removed FK from purchases table');
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
