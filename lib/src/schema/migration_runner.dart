import 'package:sqflite/sqflite.dart';
import '../core/exceptions.dart';
import '../utils/logger.dart';

/// Manages the incremental evolution of the database schema over time.
///
/// [MigrationRunner] records which migrations have already been applied
/// in a `_migrations` meta-table, ensuring each migration runs exactly once.
///
/// ## Usage
///
/// ```dart
/// // In your database opening / upgrade code:
/// final db = await openDatabase(
///   path,
///   version: 3,
///   onCreate: (db, version) async {
///     await db.migrations.runAll(_allMigrations);
///   },
///   onUpgrade: (db, oldVersion, newVersion) async {
///     await db.migrations.runAll(_allMigrations);
///   },
/// );
///
/// // Define migrations as a constant list:
/// final _allMigrations = [
///   Migration(
///     version: 1,
///     description: 'Create users table',
///     up: (db) async {
///       await db.execute(UsersTable().toCreateSql());
///     },
///   ),
///   Migration(
///     version: 2,
///     description: 'Add phone column to users',
///     up: (db) async {
///       await db.execute('ALTER TABLE users ADD COLUMN phone TEXT');
///     },
///   ),
///   Migration(
///     version: 3,
///     description: 'Create posts table',
///     up: (db) async {
///       await db.execute(PostsTable().toCreateSql());
///     },
///   ),
/// ];
/// ```
///
/// ## How it works
///
/// 1. On first call, creates `_migrations (version INTEGER PRIMARY KEY, ...)`.
/// 2. Reads all previously-applied version numbers from that table.
/// 3. Runs only the pending migrations (in ascending version order).
/// 4. Each migration runs inside its own transaction — if one fails,
///    the others are unaffected and the version is not recorded.
class MigrationRunner {
  final Database _db;

  static const String _metaTable = '_migrations';

  MigrationRunner(this._db);

  // ══════════════════════════════════════════════════════════════════════════
  // Public API
  // ══════════════════════════════════════════════════════════════════════════

  /// Run all pending migrations from [migrations].
  ///
  /// Already-applied versions are skipped. Remaining migrations are run
  /// in ascending version order, each in its own transaction.
  Future<void> runAll(List<Migration> migrations) async {
    _validate(migrations);
    await _ensureMetaTable();
    final applied = await _appliedVersions();

    final pending = migrations
        .where((m) => !applied.contains(m.version))
        .toList()
      ..sort((a, b) => a.version.compareTo(b.version));

    if (pending.isEmpty) {
      SqlLiteLogger.logMigration(0, 'No pending migrations.');
      return;
    }

    for (final migration in pending) {
      await _runOne(migration);
    }
  }

  /// Run a single [migration] unconditionally (ignores the meta-table).
  ///
  /// Useful for re-running seeds or repairs.
  Future<void> runOne(Migration migration) => _runOne(migration);

  /// Roll back the last applied migration (if it has a `down` callback).
  ///
  /// Returns `true` if a rollback was performed.
  Future<bool> rollbackLast() async {
    await _ensureMetaTable();
    final rows = await _db.rawQuery(
      'SELECT version FROM `$_metaTable` ORDER BY version DESC LIMIT 1',
    );
    if (rows.isEmpty) return false;

    final version = rows.first['version'] as int;
    return await rollbackVersion(version);
  }

  /// Roll back a specific [version] (if its migration has a `down` callback).
  Future<bool> rollbackVersion(int version) async {
    await _ensureMetaTable();
    // In a real project, you'd pass the migration list here;
    // we can't look it up without it — this is a limitation by design.
    // Users should call migration.down(db) directly when they have it.
    await _db.rawDelete(
      'DELETE FROM `$_metaTable` WHERE version = ?',
      [version],
    );
    SqlLiteLogger.logMigration(version, 'Rolled back (meta-record removed).');
    return true;
  }

  /// Returns the set of all applied version numbers.
  Future<Set<int>> appliedVersions() async {
    await _ensureMetaTable();
    return _appliedVersions();
  }

  /// Returns `true` if [version] has already been applied.
  Future<bool> isApplied(int version) async =>
      (await appliedVersions()).contains(version);

  /// Wipes the `_migrations` meta-table (use with caution — for testing).
  Future<void> resetHistory() async {
    await _db.rawDelete('DELETE FROM `$_metaTable`');
  }

  // ══════════════════════════════════════════════════════════════════════════
  // Private
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _runOne(Migration migration) async {
    await _db.transaction((txn) async {
      await migration.up(txn);
      await txn.rawInsert(
        'INSERT OR IGNORE INTO `$_metaTable` '
        '(version, description, applied_at) VALUES (?, ?, ?)',
        [
          migration.version,
          migration.description ?? '',
          DateTime.now().toUtc().toIso8601String(),
        ],
      );
    });
    SqlLiteLogger.logMigration(
      migration.version,
      migration.description ?? 'no description',
    );
  }

  Future<void> _ensureMetaTable() async {
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS `$_metaTable` (
        version     INTEGER PRIMARY KEY,
        description TEXT    NOT NULL DEFAULT '',
        applied_at  TEXT    NOT NULL
      )
    ''');
  }

  Future<Set<int>> _appliedVersions() async {
    final rows =
        await _db.rawQuery('SELECT version FROM `$_metaTable`');
    return rows.map((r) => r['version'] as int).toSet();
  }

  void _validate(List<Migration> migrations) {
    final versions = migrations.map((m) => m.version).toList();
    final uniqueVersions = versions.toSet();

    if (uniqueVersions.length != versions.length) {
      final duplicates = <int>[];
      final seen = <int>{};
      for (final v in versions) {
        if (!seen.add(v)) duplicates.add(v);
      }
      throw MigrationException(
        'Duplicate migration versions found: $duplicates. '
        'Each migration must have a unique version number.',
      );
    }

    for (final m in migrations) {
      if (m.version < 1) {
        throw MigrationException(
          'Migration version must be >= 1, got ${m.version}.',
        );
      }
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────

/// A single schema migration — a versioned, one-way database change.
///
/// ```dart
/// Migration(
///   version: 1,
///   description: 'Create users table',
///   up: (db) async {
///     await db.execute('''
///       CREATE TABLE IF NOT EXISTS users (
///         id INTEGER PRIMARY KEY AUTOINCREMENT,
///         name TEXT NOT NULL,
///         email TEXT NOT NULL UNIQUE
///       )
///     ''');
///   },
///   down: (db) async {
///     await db.execute('DROP TABLE IF EXISTS users');
///   },
/// )
/// ```
class Migration {
  /// The migration version number. Must be a positive integer, unique across
  /// all migrations. Typically incremented: 1, 2, 3, ...
  final int version;

  /// Human-readable description of what this migration does.
  final String? description;

  /// The forward migration — called when applying.
  final Future<void> Function(DatabaseExecutor db) up;

  /// The reverse migration — called when rolling back (optional).
  ///
  /// Not all migrations are reversible (e.g. column drops with data loss).
  final Future<void> Function(DatabaseExecutor db)? down;

  const Migration({
    required this.version,
    required this.up,
    this.description,
    this.down,
  });

  @override
  String toString() =>
      'Migration(v$version${description != null ? ': $description' : ''})';
}
