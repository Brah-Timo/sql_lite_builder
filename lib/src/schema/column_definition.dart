/// Defines a single column in a [TableSchema].
///
/// Use the named factory constructors to create typed column definitions,
/// then chain modifier methods to add constraints and defaults.
///
/// ## Example
///
/// ```dart
/// class UsersTable extends TableSchema {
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
///     ColumnDefinition.dateTime('deleted_at').nullable(),
///   ];
/// }
/// ```
///
/// ## SQLite Type Affinity
///
/// SQLite uses type affinity rules:
///
/// | Factory          | SQLite Type  | Notes                                      |
/// |------------------|--------------|--------------------------------------------|
/// | `integer`        | INTEGER      | int                                        |
/// | `text`           | TEXT         | String                                     |
/// | `real`           | REAL         | double                                     |
/// | `blob`           | BLOB         | Uint8List                                  |
/// | `boolean`        | INTEGER      | Stored as 0/1                              |
/// | `dateTime`       | TEXT         | Stored as ISO 8601 string                  |
/// | `json`           | TEXT         | Stored as JSON string                      |
/// | `numeric`        | NUMERIC      | Flexible numeric affinity                  |
class ColumnDefinition {
  final String _name;
  final String _sqlType;

  bool _isPrimaryKey = false;
  bool _isAutoIncrement = false;
  bool _isNotNull = false;
  bool _isUnique = false;

  // Default value strategy
  _DefaultStrategy _defaultStrategy = _DefaultStrategy.none;
  dynamic _defaultValue;

  // Foreign key
  String? _referencesTable;
  String? _referencesColumn;
  String? _onDelete;
  String? _onUpdate;

  // CHECK constraint
  String? _checkExpression;

  ColumnDefinition._(this._name, this._sqlType);

  // ══════════════════════════════════════════════════════════════════════════
  // Named Constructors (typed factories)
  // ══════════════════════════════════════════════════════════════════════════

  /// `INTEGER` — maps to Dart `int`.
  factory ColumnDefinition.integer(String name) =>
      ColumnDefinition._(name, 'INTEGER');

  /// `TEXT` — maps to Dart `String`.
  factory ColumnDefinition.text(String name) =>
      ColumnDefinition._(name, 'TEXT');

  /// `REAL` — maps to Dart `double`.
  factory ColumnDefinition.real(String name) =>
      ColumnDefinition._(name, 'REAL');

  /// `BLOB` — maps to Dart `Uint8List`.
  factory ColumnDefinition.blob(String name) =>
      ColumnDefinition._(name, 'BLOB');

  /// `INTEGER` — Dart `bool`, stored as 0 (false) or 1 (true).
  factory ColumnDefinition.boolean(String name) =>
      ColumnDefinition._(name, 'INTEGER');

  /// `TEXT` — Dart `DateTime`, stored in ISO 8601 format.
  factory ColumnDefinition.dateTime(String name) =>
      ColumnDefinition._(name, 'TEXT');

  /// `TEXT` — JSON-encoded Dart `Map` or `List`.
  factory ColumnDefinition.json(String name) =>
      ColumnDefinition._(name, 'TEXT');

  /// `NUMERIC` — flexible SQLite numeric affinity.
  factory ColumnDefinition.numeric(String name) =>
      ColumnDefinition._(name, 'NUMERIC');

  // ══════════════════════════════════════════════════════════════════════════
  // Constraint Modifiers (all return `this` for chaining)
  // ══════════════════════════════════════════════════════════════════════════

  /// Marks this column as the PRIMARY KEY.
  ColumnDefinition primaryKey() {
    _isPrimaryKey = true;
    return this;
  }

  /// Adds AUTOINCREMENT to an INTEGER PRIMARY KEY column.
  ///
  /// In SQLite, AUTOINCREMENT guarantees that ids are never reused even after
  /// deletion. Without it, SQLite may reuse deleted ids.
  ColumnDefinition autoIncrement() {
    _isAutoIncrement = true;
    return this;
  }

  /// Adds `NOT NULL` constraint.
  ColumnDefinition notNull() {
    _isNotNull = true;
    return this;
  }

  /// Explicitly marks the column as nullable (default behaviour; no SQL added).
  ColumnDefinition nullable() {
    _isNotNull = false;
    return this;
  }

  /// Adds `UNIQUE` constraint.
  ColumnDefinition unique() {
    _isUnique = true;
    return this;
  }

  /// Sets a literal default value.
  ///
  /// ```dart
  /// ColumnDefinition.boolean('is_active').withDefault(true)
  /// ColumnDefinition.integer('score').withDefault(0)
  /// ColumnDefinition.text('status').withDefault('pending')
  /// ```
  ColumnDefinition withDefault(dynamic value) {
    _defaultStrategy = _DefaultStrategy.literal;
    _defaultValue = value;
    return this;
  }

  /// Alias for [withDefault] — matches the naming in the description.
  ColumnDefinition defaultValue(dynamic value) => withDefault(value);

  /// Sets the default to the current timestamp: `DEFAULT (datetime('now'))`.
  ///
  /// ```dart
  /// ColumnDefinition.dateTime('created_at').defaultNow()
  /// ```
  ColumnDefinition defaultNow() {
    _defaultStrategy = _DefaultStrategy.now;
    return this;
  }

  /// Sets a raw SQL expression as the default.
  ///
  /// ```dart
  /// ColumnDefinition.text('uuid').defaultExpression("(lower(hex(randomblob(16))))")
  /// ```
  ColumnDefinition defaultExpression(String expression) {
    _defaultStrategy = _DefaultStrategy.expression;
    _defaultValue = expression;
    return this;
  }

  /// Adds a FOREIGN KEY reference.
  ///
  /// ```dart
  /// ColumnDefinition.integer('user_id')
  ///   .notNull()
  ///   .references('users', 'id', onDelete: 'CASCADE')
  /// ```
  ColumnDefinition references(
    String table,
    String column, {
    String? onDelete,
    String? onUpdate,
  }) {
    _referencesTable = table;
    _referencesColumn = column;
    _onDelete = onDelete?.toUpperCase();
    _onUpdate = onUpdate?.toUpperCase();
    return this;
  }

  /// Adds a CHECK constraint.
  ///
  /// ```dart
  /// ColumnDefinition.integer('age').check('age >= 0 AND age <= 150')
  /// ```
  ColumnDefinition check(String expression) {
    _checkExpression = expression;
    return this;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // SQL Generation
  // ══════════════════════════════════════════════════════════════════════════

  /// Compiles this column definition into a SQL fragment for CREATE TABLE.
  ///
  /// ```dart
  /// ColumnDefinition.text('email').notNull().unique().toSql()
  /// // → '`email` TEXT NOT NULL UNIQUE'
  /// ```
  String toSql() {
    final parts = <String>['`$_name` $_sqlType'];

    if (_isPrimaryKey) parts.add('PRIMARY KEY');
    if (_isAutoIncrement) parts.add('AUTOINCREMENT');
    if (_isNotNull) parts.add('NOT NULL');
    if (_isUnique) parts.add('UNIQUE');

    switch (_defaultStrategy) {
      case _DefaultStrategy.none:
        break;
      case _DefaultStrategy.now:
        parts.add("DEFAULT (datetime('now'))");
        break;
      case _DefaultStrategy.expression:
        parts.add('DEFAULT ${_defaultValue as String}');
        break;
      case _DefaultStrategy.literal:
        final v = _defaultValue;
        if (v == null) {
          parts.add('DEFAULT NULL');
        } else if (v is bool) {
          parts.add('DEFAULT ${v ? 1 : 0}');
        } else if (v is String) {
          final escaped = v.replaceAll("'", "''");
          parts.add("DEFAULT '$escaped'");
        } else {
          parts.add('DEFAULT $v');
        }
        break;
    }

    if (_checkExpression != null) {
      parts.add('CHECK ($_checkExpression)');
    }

    if (_referencesTable != null) {
      var fk = 'REFERENCES `$_referencesTable`(`$_referencesColumn`)';
      if (_onDelete != null) fk += ' ON DELETE $_onDelete';
      if (_onUpdate != null) fk += ' ON UPDATE $_onUpdate';
      parts.add(fk);
    }

    return parts.join(' ');
  }

  // ── Accessors ─────────────────────────────────────────────────────────────

  /// The column name.
  String get name => _name;

  /// The SQLite storage type string.
  String get sqlType => _sqlType;

  /// Whether this is a PRIMARY KEY column.
  bool get isPrimaryKey => _isPrimaryKey;

  /// Whether this column has a NOT NULL constraint.
  bool get isNotNull => _isNotNull;

  /// Whether this column has a UNIQUE constraint.
  bool get isUnique => _isUnique;

  @override
  String toString() => 'ColumnDefinition($_name $_sqlType)';
}

// ─────────────────────────────────────────────────────────────────────────────

enum _DefaultStrategy { none, literal, now, expression }
