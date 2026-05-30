import 'column_definition.dart';

/// Optional declarative schema definition for a database table.
///
/// Extend [TableSchema] to describe a table's structure in code.
/// This is completely optional — the [QueryBuilder] works without it.
///
/// ## Benefits of defining a schema
///
/// - **Self-documenting code**: the table structure lives next to the queries
/// - **CREATE TABLE generation**: call [toCreateSql] instead of writing DDL
/// - **Index declarations**: manage indexes alongside column definitions
/// - **Integration with [MigrationRunner]**: use [toCreateSql] in migrations
///
/// ## Example
///
/// ```dart
/// class UsersTable extends TableSchema {
///   static const UsersTable instance = UsersTable._();
///   const UsersTable._();
///
///   @override
///   String get name => 'users';
///
///   @override
///   List<ColumnDefinition> get columns => [
///     ColumnDefinition.integer('id').primaryKey().autoIncrement(),
///     ColumnDefinition.text('name').notNull(),
///     ColumnDefinition.text('email').notNull().unique(),
///     ColumnDefinition.integer('age').nullable(),
///     ColumnDefinition.boolean('is_active').notNull().withDefault(true),
///     ColumnDefinition.dateTime('created_at').defaultNow(),
///     ColumnDefinition.dateTime('updated_at').nullable(),
///     ColumnDefinition.dateTime('deleted_at').nullable(),
///   ];
///
///   @override
///   List<IndexDefinition> get indexes => [
///     IndexDefinition.on(name, ['email']),
///     IndexDefinition.on(name, ['created_at']),
///   ];
/// }
///
/// // Usage:
/// await db.execute(UsersTable.instance.toCreateSql());
/// ```
abstract class TableSchema {
  const TableSchema();

  // ── Required ──────────────────────────────────────────────────────────────

  /// The table name as it appears in the database.
  String get name;

  /// Column definitions — defines the structure of this table.
  List<ColumnDefinition> get columns;

  // ── Optional ──────────────────────────────────────────────────────────────

  /// Optional index definitions for this table.
  List<IndexDefinition> get indexes => const [];

  /// Whether to emit `IF NOT EXISTS` in the CREATE TABLE statement.
  /// Defaults to `true`.
  bool get ifNotExists => true;

  /// Whether to enable `STRICT` mode (SQLite 3.37+).
  /// When true, columns must match their declared type exactly.
  bool get strict => false;

  // ══════════════════════════════════════════════════════════════════════════
  // SQL Generation
  // ══════════════════════════════════════════════════════════════════════════

  /// Generates the `CREATE TABLE` SQL statement.
  ///
  /// ```dart
  /// print(UsersTable().toCreateSql());
  /// // CREATE TABLE IF NOT EXISTS `users` (
  /// //   `id` INTEGER PRIMARY KEY AUTOINCREMENT,
  /// //   `name` TEXT NOT NULL,
  /// //   `email` TEXT NOT NULL UNIQUE,
  /// //   ...
  /// // )
  /// ```
  String toCreateSql() {
    final guard = ifNotExists ? 'IF NOT EXISTS ' : '';
    final cols = columns.map((c) => '  ${c.toSql()}').join(',\n');
    final strictSuffix = strict ? ' STRICT' : '';
    return 'CREATE TABLE ${guard}`$name` (\n$cols\n)$strictSuffix';
  }

  /// Generates the `DROP TABLE` SQL statement.
  String toDropSql({bool ifExists = true}) {
    final guard = ifExists ? 'IF EXISTS ' : '';
    return 'DROP TABLE ${guard}`$name`';
  }

  /// Generates all `CREATE INDEX` SQL statements for [indexes].
  List<String> toCreateIndexSql() =>
      indexes.map((idx) => idx.toSql()).toList();

  /// Returns all DDL statements needed to create this table and its indexes.
  ///
  /// ```dart
  /// for (final sql in UsersTable().allCreateStatements()) {
  ///   await db.execute(sql);
  /// }
  /// ```
  List<String> allCreateStatements() => [
        toCreateSql(),
        ...toCreateIndexSql(),
      ];

  // ── Introspection ─────────────────────────────────────────────────────────

  /// Returns the [ColumnDefinition] for [columnName], or `null`.
  ColumnDefinition? column(String columnName) {
    for (final c in columns) {
      if (c.name == columnName) return c;
    }
    return null;
  }

  /// Returns `true` if this table has a column named [columnName].
  bool hasColumn(String columnName) => column(columnName) != null;

  /// Returns the primary key column, or `null`.
  ColumnDefinition? get primaryKeyColumn {
    for (final c in columns) {
      if (c.isPrimaryKey) return c;
    }
    return null;
  }

  @override
  String toString() =>
      'TableSchema($name: ${columns.length} columns, '
      '${indexes.length} indexes)';
}

// ─────────────────────────────────────────────────────────────────────────────

/// Declares a database index for a [TableSchema].
///
/// ```dart
/// IndexDefinition.on('users', ['email'])
/// IndexDefinition.unique('users', ['email'])
/// IndexDefinition.on('posts', ['user_id', 'created_at'], name: 'idx_posts_user_date')
/// ```
class IndexDefinition {
  /// The table this index belongs to.
  final String table;

  /// The columns included in the index.
  final List<String> columns;

  /// The index name. Auto-generated as `idx_<table>_<cols>` if not specified.
  final String? indexName;

  /// Whether this is a UNIQUE index.
  final bool isUnique;

  const IndexDefinition._({
    required this.table,
    required this.columns,
    this.indexName,
    this.isUnique = false,
  });

  /// Create a non-unique index.
  factory IndexDefinition.on(
    String table,
    List<String> columns, {
    String? name,
  }) =>
      IndexDefinition._(
        table: table,
        columns: columns,
        indexName: name,
        isUnique: false,
      );

  /// Create a UNIQUE index.
  factory IndexDefinition.unique(
    String table,
    List<String> columns, {
    String? name,
  }) =>
      IndexDefinition._(
        table: table,
        columns: columns,
        indexName: name,
        isUnique: true,
      );

  /// The effective name of this index.
  String get effectiveName =>
      indexName ?? 'idx_${table}_${columns.join('_')}';

  /// Generates the CREATE INDEX SQL statement.
  String toSql() {
    final uniqueStr = isUnique ? 'UNIQUE ' : '';
    final cols = columns.map((c) => '`$c`').join(', ');
    return 'CREATE ${uniqueStr}INDEX IF NOT EXISTS `$effectiveName` '
        'ON `$table` ($cols)';
  }

  @override
  String toString() =>
      'IndexDefinition($effectiveName on $table[${columns.join(', ')}])';
}
