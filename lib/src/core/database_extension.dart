import 'package:sqflite/sqflite.dart';
import '../builder/query_builder.dart';
import '../schema/migration_runner.dart';
import '../utils/logger.dart';

/// Extends sqflite's [Database] with the sql_lite_builder fluent API.
///
/// After importing `sql_lite_builder`, any `Database` instance
/// gains the [table], [migrations], and [transactionSafe] methods —
/// as if they were part of sqflite itself.
///
/// ## How extension methods work
///
/// Dart extension methods add methods to existing types **without modifying**
/// the original class. No wrapping, no inheritance, no factories.
/// The user keeps using their `Database` object exactly as before, but gains
/// new capabilities.
///
/// ```dart
/// // Before sql_lite_builder:
/// final users = await db.rawQuery(
///   'SELECT * FROM users WHERE age > ? AND is_active = ?',
///   [18, 1],
/// );
///
/// // After importing sql_lite_builder:
/// final users = await db.table('users')
///   .where('age', WhereOp.gt, 18)
///   .where('is_active', WhereOp.eq, true)
///   .get();
/// ```
extension SqlLiteBuilderExtension on Database {

  // ══════════════════════════════════════════════════════════════════════════
  // Primary entry point
  // ══════════════════════════════════════════════════════════════════════════

  /// Creates and returns a [QueryBuilder] targeting [tableName].
  ///
  /// This is the **only entry point** to the entire fluent API.
  ///
  /// ```dart
  /// db.table('users')             // start a query on the 'users' table
  ///   .where('age', '>', 18)
  ///   .orderBy('name')
  ///   .get();
  /// ```
  QueryBuilder table(String tableName) {
    return QueryBuilder(database: this, tableName: tableName);
  }

  // ══════════════════════════════════════════════════════════════════════════
  // Schema / Migration helpers
  // ══════════════════════════════════════════════════════════════════════════

  /// Returns a [MigrationRunner] bound to this database.
  ///
  /// ```dart
  /// await db.migrations.runAll([
  ///   Migration(version: 1, up: (db) => db.execute(UsersTable().toCreateSql())),
  /// ]);
  /// ```
  MigrationRunner get migrations => MigrationRunner(this);

  // ══════════════════════════════════════════════════════════════════════════
  // Transaction helper
  // ══════════════════════════════════════════════════════════════════════════

  /// Executes [action] inside a database transaction, providing a
  /// [QueryTransaction] that supports the same fluent API.
  ///
  /// If [action] throws, the transaction is rolled back automatically.
  ///
  /// ```dart
  /// await db.transactionSafe((txn) async {
  ///   await txn.table('accounts')
  ///     .where('id', '=', fromAccountId)
  ///     .decrement('balance', by: amount);
  ///
  ///   await txn.table('accounts')
  ///     .where('id', '=', toAccountId)
  ///     .increment('balance', by: amount);
  /// });
  /// ```
  Future<T> transactionSafe<T>(
    Future<T> Function(QueryTransaction txn) action,
  ) {
    return transaction((txn) => action(QueryTransaction(txn)));
  }

  // ══════════════════════════════════════════════════════════════════════════
  // Convenience DDL helpers
  // ══════════════════════════════════════════════════════════════════════════

  /// Returns `true` if [tableName] exists in this database.
  ///
  /// ```dart
  /// if (await db.tableExists('users')) { ... }
  /// ```
  Future<bool> tableExists(String tableName) async {
    final rows = await rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
      [tableName],
    );
    return rows.isNotEmpty;
  }

  /// Returns `true` if [columnName] exists in [tableName].
  ///
  /// ```dart
  /// if (!(await db.columnExists('users', 'phone'))) {
  ///   await db.execute('ALTER TABLE users ADD COLUMN phone TEXT');
  /// }
  /// ```
  Future<bool> columnExists(String tableName, String columnName) async {
    final rows = await rawQuery('PRAGMA table_info(`$tableName`)');
    return rows.any((r) => r['name'] == columnName);
  }

  /// Returns the number of rows in [tableName].
  Future<int> rowCount(String tableName) async {
    final result =
        await rawQuery('SELECT COUNT(*) AS c FROM `$tableName`');
    return (result.first['c'] as int?) ?? 0;
  }

  /// Enables or disables SQLite foreign key enforcement.
  ///
  /// SQLite disables foreign keys by default. Call this after opening the DB:
  ///
  /// ```dart
  /// await db.setForeignKeys(enabled: true);
  /// ```
  Future<void> setForeignKeys({required bool enabled}) {
    final val = enabled ? 1 : 0;
    return execute('PRAGMA foreign_keys = $val');
  }

  /// Runs `VACUUM` to rebuild the database file, reclaiming unused space.
  Future<void> vacuum() => execute('VACUUM');

  /// Returns the current SQLite `user_version` pragma.
  Future<int> getUserVersion() async {
    final result = await rawQuery('PRAGMA user_version');
    return (result.first['user_version'] as int?) ?? 0;
  }

  /// Sets the SQLite `user_version` pragma.
  Future<void> setUserVersion(int version) =>
      execute('PRAGMA user_version = $version');
}

// ─────────────────────────────────────────────────────────────────────────────

/// A thin wrapper around sqflite's [Transaction] that provides
/// the same [table] entry point as the [SqlLiteBuilderExtension].
///
/// Obtained via [SqlLiteBuilderExtension.transactionSafe].
///
/// ```dart
/// await db.transactionSafe((txn) async {
///   await txn.table('orders').insert({'user_id': 1, 'total': 99.99});
///   await txn.table('inventory').where('id', '=', itemId).decrement('qty');
/// });
/// ```
class QueryTransaction {
  final Transaction _txn;

  QueryTransaction(this._txn);

  /// Creates a [QueryBuilder] targeting [tableName] within this transaction.
  QueryBuilder table(String tableName) {
    return QueryBuilder(database: _txn, tableName: tableName);
  }

  /// Executes raw SQL within this transaction.
  Future<void> execute(String sql, [List<dynamic>? arguments]) {
    SqlLiteLogger.logQuery(sql, arguments ?? []);
    return _txn.execute(sql, arguments);
  }

  /// Runs a raw SELECT query within this transaction.
  Future<List<Map<String, dynamic>>> rawQuery(
    String sql, [
    List<dynamic>? arguments,
  ]) {
    SqlLiteLogger.logQuery(sql, arguments ?? []);
    return _txn.rawQuery(sql, arguments);
  }
}

// ─────────────────────────────────────────────────────────────────────────────

/// Global configuration for sql_lite_builder.
///
/// Call this once during app initialisation:
///
/// ```dart
/// void main() {
///   SqlLiteBuilderConfig.configure(
///     logging: true,
///     showBindings: false,  // hide sensitive values in prod
///   );
///   runApp(const MyApp());
/// }
/// ```
abstract class SqlLiteBuilderConfig {
  SqlLiteBuilderConfig._();

  /// Configure global settings.
  static void configure({
    bool? logging,
    bool? showBindings,
    bool? showDuration,
    void Function(String)? logSink,
  }) {
    if (logging != null) SqlLiteLogger.enabled = logging;
    if (showBindings != null) SqlLiteLogger.showBindings = showBindings;
    if (showDuration != null) SqlLiteLogger.showDuration = showDuration;
    if (logSink != null) SqlLiteLogger.sink = logSink;
  }
}
