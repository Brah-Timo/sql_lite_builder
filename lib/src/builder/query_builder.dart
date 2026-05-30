// Part 1 of query_builder.dart — stub for now (full impl in Batch 3)
// This file is intentionally minimal here; Batch 3 replaces it entirely.

import 'package:meta/meta.dart';
import 'package:sqflite/sqflite.dart';
import '../compiler/sql_compiler.dart';
import '../core/exceptions.dart';
import 'where_builder.dart';
import 'join_builder.dart';
import 'order_builder.dart';

/// A raw expression that is embedded verbatim into the SQL string.
///
/// Used by [QueryBuilder.increment] / [QueryBuilder.decrement] to generate
/// expressions like `views = views + 1` without binding the column reference
/// as a parameter.
///
/// ```dart
/// // Internal use:
/// update({'views': RawValue('`views` + 1')});
/// ```
///
/// ⚠️ Never pass user-supplied content into [RawValue] — it bypasses
/// parameterisation and could enable SQL Injection.
class RawValue {
  /// The SQL expression to embed literally.
  final String expression;

  const RawValue(this.expression);

  @override
  String toString() => 'RawValue($expression)';
}

// ─────────────────────────────────────────────────────────────────────────────

/// The central class of sql_lite_builder.
///
/// [QueryBuilder] accumulates query parts (columns, conditions, joins,
/// ordering, limits) through its fluent methods. **Nothing is sent to the
/// database until a terminal method is called** ([get], [first], [insert],
/// [update], [delete], [count], [exists], etc.).
///
/// ## Quick reference
///
/// | Category      | Methods                                                         |
/// |---------------|-----------------------------------------------------------------|
/// | Selection     | `select`, `selectDistinct`, `selectRaw`                        |
/// | Filtering     | `where`, `orWhere`, `whereIn`, `whereNotIn`, `whereBetween`,   |
/// |               | `whereNotBetween`, `whereNull`, `whereNotNull`, `whereNested`, |
/// |               | `whereRaw`                                                      |
/// | Joining       | `join`, `leftJoin`, `crossJoin`                                 |
/// | Ordering      | `orderBy`, `orderByDesc`, `inRandomOrder`                      |
/// | Grouping      | `groupBy`, `having`, `havingRaw`                               |
/// | Pagination    | `limit`, `offset`, `paginate`, `forPage`                       |
/// | Read terminal | `get`, `getAs`, `first`, `firstAs`, `firstOrFail`,             |
/// |               | `firstOrFailAs`, `value`, `pluck`, `chunk`                     |
/// | Aggregates    | `count`, `max`, `min`, `avg`, `sum`, `exists`, `doesntExist`   |
/// | Write         | `insert`, `insertMany`, `insertOrIgnore`, `upsert`             |
/// |               | `update`, `updateAll`, `increment`, `decrement`                |
/// |               | `delete`, `truncate`                                           |
/// | Debug         | `toSql`, `toSqlWithBindings`                                   |
class QueryBuilder {
  // ── Internal state ────────────────────────────────────────────────────────

  final DatabaseExecutor _db;
  final String _tableName;

  List<String> _columns = ['*'];
  bool _distinct = false;

  final List<WhereClause> _where = [];
  final List<JoinClause> _joins = [];
  final List<OrderClause> _orders = [];

  String? _groupBy;
  String? _having;

  int? _limit;
  int? _offset;

  // ── Constructor ───────────────────────────────────────────────────────────

  QueryBuilder({
    required DatabaseExecutor database,
    required String tableName,
  })  : _db = database,
        _tableName = tableName;

  // ══════════════════════════════════════════════════════════════════════════
  // SELECT
  // ══════════════════════════════════════════════════════════════════════════

  /// Specify which columns to retrieve.
  ///
  /// Pass raw column names, qualified names (`'users.id'`), or
  /// SQL expressions (`'COUNT(*) AS total'`).
  ///
  /// ```dart
  /// db.table('users').select(['id', 'name', 'email'])
  /// ```
  QueryBuilder select(List<String> columns) {
    _columns = columns.isNotEmpty ? columns : ['*'];
    return this;
  }

  /// Like [select] but adds `DISTINCT` to eliminate duplicate rows.
  ///
  /// ```dart
  /// db.table('orders').selectDistinct(['customer_id'])
  /// // → SELECT DISTINCT `customer_id` FROM `orders`
  /// ```
  QueryBuilder selectDistinct(List<String> columns) {
    _distinct = true;
    return select(columns);
  }

  /// Embed a raw SQL expression as the SELECT clause.
  ///
  /// ⚠️ Do not put user-supplied data here — use bound parameters instead.
  ///
  /// ```dart
  /// db.table('orders').selectRaw('SUM(total) AS revenue, COUNT(*) AS cnt')
  /// ```
  QueryBuilder selectRaw(String rawExpression) {
    _columns = [rawExpression];
    return this;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // WHERE
  // ══════════════════════════════════════════════════════════════════════════

  /// Add a basic WHERE condition joined with AND.
  ///
  /// [operator] may be a [WhereOp] constant or a plain string like `'>'`.
  /// [value] is always bound as a `?` parameter — never interpolated.
  ///
  /// ```dart
  /// .where('age', WhereOp.gt, 18)
  /// .where('name', WhereOp.like, '%ahmed%')
  /// .where('is_active', WhereOp.eq, true)  // bool → 1
  /// ```
  QueryBuilder where(String column, String operator, dynamic value) {
    _assertValidOperator(operator);
    _where.add(WhereClause(
      column: column,
      operator: operator.toUpperCase(),
      value: value,
      conjunction: WhereConjunction.and,
      type: WhereType.basic,
    ));
    return this;
  }

  /// Add a basic WHERE condition joined with OR.
  ///
  /// ```dart
  /// .where('role', WhereOp.eq, 'admin')
  /// .orWhere('role', WhereOp.eq, 'moderator')
  /// // → WHERE `role` = ? OR `role` = ?
  /// ```
  QueryBuilder orWhere(String column, String operator, dynamic value) {
    _assertValidOperator(operator);
    _where.add(WhereClause(
      column: column,
      operator: operator.toUpperCase(),
      value: value,
      conjunction: WhereConjunction.or,
      type: WhereType.basic,
    ));
    return this;
  }

  /// `WHERE column IN (v1, v2, ...)`
  ///
  /// ```dart
  /// .whereIn('status', ['active', 'pending', 'verified'])
  /// ```
  QueryBuilder whereIn(String column, List<dynamic> values) {
    _assertNonEmpty(values, 'whereIn');
    _where.add(WhereClause(
      column: column,
      operator: 'IN',
      value: values,
      conjunction: WhereConjunction.and,
      type: WhereType.whereIn,
    ));
    return this;
  }

  /// `WHERE column NOT IN (v1, v2, ...)`
  QueryBuilder whereNotIn(String column, List<dynamic> values) {
    _assertNonEmpty(values, 'whereNotIn');
    _where.add(WhereClause(
      column: column,
      operator: 'NOT IN',
      value: values,
      conjunction: WhereConjunction.and,
      type: WhereType.whereNotIn,
    ));
    return this;
  }

  /// `WHERE column BETWEEN start AND end`
  ///
  /// ```dart
  /// .whereBetween('age', 18, 65)
  /// ```
  QueryBuilder whereBetween(String column, dynamic start, dynamic end) {
    _where.add(WhereClause(
      column: column,
      operator: 'BETWEEN',
      value: [start, end],
      conjunction: WhereConjunction.and,
      type: WhereType.between,
    ));
    return this;
  }

  /// `WHERE column NOT BETWEEN start AND end`
  QueryBuilder whereNotBetween(String column, dynamic start, dynamic end) {
    _where.add(WhereClause(
      column: column,
      operator: 'NOT BETWEEN',
      value: [start, end],
      conjunction: WhereConjunction.and,
      type: WhereType.notBetween,
    ));
    return this;
  }

  /// `WHERE column IS NULL`
  ///
  /// ```dart
  /// .whereNull('deleted_at')
  /// ```
  QueryBuilder whereNull(String column) {
    _where.add(WhereClause(
      column: column,
      operator: 'IS NULL',
      value: null,
      conjunction: WhereConjunction.and,
      type: WhereType.isNull,
    ));
    return this;
  }

  /// `WHERE column IS NOT NULL`
  QueryBuilder whereNotNull(String column) {
    _where.add(WhereClause(
      column: column,
      operator: 'IS NOT NULL',
      value: null,
      conjunction: WhereConjunction.and,
      type: WhereType.isNotNull,
    ));
    return this;
  }

  /// Add a nested group of conditions surrounded by parentheses.
  ///
  /// ```dart
  /// .whereNested((q) => q
  ///   .where('country', WhereOp.eq, 'SA')
  ///   .orWhere('country', WhereOp.eq, 'AE')
  /// )
  /// // → WHERE (`country` = ? OR `country` = ?)
  /// ```
  QueryBuilder whereNested(void Function(QueryBuilder) callback) {
    final nested = QueryBuilder(database: _db, tableName: _tableName);
    callback(nested);
    _where.add(WhereClause(
      column: '',
      operator: '',
      value: List<WhereClause>.unmodifiable(nested._where),
      conjunction: WhereConjunction.and,
      type: WhereType.nested,
    ));
    return this;
  }

  /// Add a nested group joined with OR.
  ///
  /// ```dart
  /// .where('is_active', WhereOp.eq, true)
  /// .orWhereNested((q) => q
  ///   .where('role', WhereOp.eq, 'admin')
  ///   .where('verified', WhereOp.eq, true)
  /// )
  /// ```
  QueryBuilder orWhereNested(void Function(QueryBuilder) callback) {
    final nested = QueryBuilder(database: _db, tableName: _tableName);
    callback(nested);
    _where.add(WhereClause(
      column: '',
      operator: '',
      value: List<WhereClause>.unmodifiable(nested._where),
      conjunction: WhereConjunction.or,
      type: WhereType.nested,
    ));
    return this;
  }

  /// Add a raw SQL WHERE fragment.
  ///
  /// ⚠️ All runtime values **must** go in [bindings], not interpolated in [sql].
  ///
  /// ```dart
  /// .whereRaw("strftime('%Y', created_at) = ?", ['2024'])
  /// ```
  QueryBuilder whereRaw(String sql, [List<dynamic> bindings = const []]) {
    _where.add(WhereClause(
      column: sql,
      operator: '',
      value: bindings,
      conjunction: WhereConjunction.and,
      type: WhereType.raw,
    ));
    return this;
  }

  /// Like [whereRaw] but joined with OR.
  QueryBuilder orWhereRaw(String sql, [List<dynamic> bindings = const []]) {
    _where.add(WhereClause(
      column: sql,
      operator: '',
      value: bindings,
      conjunction: WhereConjunction.or,
      type: WhereType.raw,
    ));
    return this;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // JOIN
  // ══════════════════════════════════════════════════════════════════════════

  /// Add an INNER JOIN.
  ///
  /// ```dart
  /// db.table('orders')
  ///   .join('users', 'orders.user_id', '=', 'users.id')
  /// ```
  QueryBuilder join(
    String table,
    String first,
    String operator,
    String second,
  ) {
    _joins.add(JoinClause(
      table: table,
      first: first,
      operator: operator,
      second: second,
      type: JoinType.inner,
    ));
    return this;
  }

  /// Add a LEFT JOIN.
  QueryBuilder leftJoin(
    String table,
    String first,
    String operator,
    String second,
  ) {
    _joins.add(JoinClause(
      table: table,
      first: first,
      operator: operator,
      second: second,
      type: JoinType.left,
    ));
    return this;
  }

  /// Add a CROSS JOIN (cartesian product, no ON clause).
  QueryBuilder crossJoin(String table) {
    _joins.add(JoinClause(
      table: table,
      first: '',
      operator: '',
      second: '',
      type: JoinType.cross,
    ));
    return this;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // ORDER BY
  // ══════════════════════════════════════════════════════════════════════════

  /// Add an ORDER BY clause.
  ///
  /// ```dart
  /// .orderBy('name')                          // ASC
  /// .orderBy('created_at', descending: true)  // DESC
  /// ```
  QueryBuilder orderBy(String column, {bool descending = false}) {
    _orders.add(OrderClause(column: column, descending: descending));
    return this;
  }

  /// Shorthand for `orderBy(column, descending: true)`.
  QueryBuilder orderByDesc(String column) => orderBy(column, descending: true);

  /// Order results randomly — useful for recommendations and sampling.
  ///
  /// ```dart
  /// db.table('products').inRandomOrder().limit(5).get()
  /// // → SELECT * FROM `products` ORDER BY RANDOM() LIMIT 5
  /// ```
  QueryBuilder inRandomOrder() {
    _orders.add(const OrderClause(column: 'RANDOM()', descending: false, raw: true));
    return this;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // GROUP BY / HAVING
  // ══════════════════════════════════════════════════════════════════════════

  /// Add a GROUP BY clause.
  ///
  /// ```dart
  /// db.table('orders')
  ///   .select(['user_id', 'COUNT(*) AS total'])
  ///   .groupBy('user_id')
  ///   .get()
  /// ```
  QueryBuilder groupBy(String column) {
    _groupBy = column;
    return this;
  }

  /// Add a HAVING clause (must follow [groupBy]).
  ///
  /// ```dart
  /// .groupBy('department_id')
  /// .having('COUNT(*)', '>', 5)
  /// ```
  QueryBuilder having(String expression, String operator, dynamic value) {
    if (_groupBy == null) {
      throw const InvalidQueryStateException(
        'having() must be called after groupBy().',
      );
    }
    _having = '$expression $operator $value';
    return this;
  }

  /// Add a raw HAVING clause.
  ///
  /// ```dart
  /// .groupBy('user_id')
  /// .havingRaw('COUNT(*) > 10')
  /// ```
  QueryBuilder havingRaw(String rawExpression) {
    if (_groupBy == null) {
      throw const InvalidQueryStateException(
        'havingRaw() must be called after groupBy().',
      );
    }
    _having = rawExpression;
    return this;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // LIMIT / OFFSET / PAGINATION
  // ══════════════════════════════════════════════════════════════════════════

  /// Limit the number of results returned.
  QueryBuilder limit(int count) {
    if (count < 0) {
      throw SqlBuilderException('limit() must be >= 0, got $count');
    }
    _limit = count;
    return this;
  }

  /// Skip the first [count] results.
  ///
  /// In SQLite, OFFSET requires a LIMIT. If no limit was set, the compiler
  /// automatically adds `LIMIT -1` (unlimited).
  QueryBuilder offset(int count) {
    if (count < 0) {
      throw SqlBuilderException('offset() must be >= 0, got $count');
    }
    _offset = count;
    return this;
  }

  /// Convenience pagination helper.
  ///
  /// ```dart
  /// .paginate(page: 3, perPage: 10)
  /// // → LIMIT 10 OFFSET 20
  /// ```
  QueryBuilder paginate({required int page, int perPage = 15}) {
    if (page < 1) {
      throw SqlBuilderException('paginate() page must be >= 1, got $page');
    }
    _limit = perPage;
    _offset = (page - 1) * perPage;
    return this;
  }

  /// Alias for [paginate] using a different naming convention.
  ///
  /// ```dart
  /// .forPage(page: 2, perPage: 20)
  /// ```
  QueryBuilder forPage({required int page, int perPage = 15}) =>
      paginate(page: page, perPage: perPage);

  // ══════════════════════════════════════════════════════════════════════════
  // TERMINAL — READ
  // ══════════════════════════════════════════════════════════════════════════

  /// Execute the SELECT query and return all matching rows.
  ///
  /// ```dart
  /// final rows = await db.table('users')
  ///   .where('age', WhereOp.gt, 18)
  ///   .get();
  /// // → List<Map<String, dynamic>>
  /// ```
  Future<List<Map<String, dynamic>>> get() async {
    final compiled = SqlCompiler.compileSelect(this);
    _log(compiled);
    return _db.rawQuery(compiled.sql, compiled.bindings);
  }

  /// Like [get] but maps each row through [mapper].
  ///
  /// ```dart
  /// final users = await db.table('users')
  ///   .where('is_active', WhereOp.eq, true)
  ///   .getAs(User.fromMap);
  /// ```
  Future<List<T>> getAs<T>(T Function(Map<String, dynamic>) mapper) async {
    return (await get()).map(mapper).toList();
  }

  /// Return only the first matching row, or `null` if none found.
  ///
  /// Automatically appends `LIMIT 1`.
  ///
  /// ```dart
  /// final user = await db.table('users')
  ///   .where('email', WhereOp.eq, 'ahmed@example.com')
  ///   .first();
  /// ```
  Future<Map<String, dynamic>?> first() async {
    final rows = await limit(1).get();
    return rows.isEmpty ? null : rows.first;
  }

  /// Like [first] but maps the result through [mapper], returning `null` if
  /// no row is found.
  Future<T?> firstAs<T>(T Function(Map<String, dynamic>) mapper) async {
    final row = await first();
    return row != null ? mapper(row) : null;
  }

  /// Like [first] but throws [RecordNotFoundException] if no row is found.
  ///
  /// ```dart
  /// final user = await db.table('users')
  ///   .where('id', WhereOp.eq, userId)
  ///   .firstOrFail();  // throws if not found
  /// ```
  Future<Map<String, dynamic>> firstOrFail() async {
    final row = await first();
    if (row == null) {
      throw RecordNotFoundException(
        'No record found in table "$_tableName" matching the given conditions.',
      );
    }
    return row;
  }

  /// Like [firstOrFail] but maps the result through [mapper].
  Future<T> firstOrFailAs<T>(T Function(Map<String, dynamic>) mapper) async {
    return mapper(await firstOrFail());
  }

  /// Return the value of a single [column] from the first matching row.
  ///
  /// Returns `null` if no row is found or the column value is null.
  ///
  /// ```dart
  /// final name = await db.table('users')
  ///   .where('id', WhereOp.eq, 5)
  ///   .value('name');
  /// // → 'Ahmed'
  /// ```
  Future<dynamic> value(String column) async {
    final row = await select([column]).first();
    return row?[column];
  }

  /// Return a flat list of values from a single [column].
  ///
  /// ```dart
  /// final emails = await db.table('users')
  ///   .where('is_active', WhereOp.eq, true)
  ///   .pluck('email');
  /// // → ['a@test.com', 'b@test.com', ...]
  /// ```
  Future<List<dynamic>> pluck(String column) async {
    return (await select([column]).get()).map((r) => r[column]).toList();
  }

  /// Process results in chunks to avoid loading large datasets into memory.
  ///
  /// [callback] receives each chunk as a `List<Map<String, dynamic>>`.
  /// Return `false` from [callback] to stop processing early.
  ///
  /// ```dart
  /// await db.table('users').chunk(100, (rows) async {
  ///   for (final row in rows) { await process(row); }
  /// });
  /// ```
  Future<void> chunk(
    int size,
    Future<bool?> Function(List<Map<String, dynamic>>) callback,
  ) async {
    var page = 1;
    while (true) {
      // Clone the builder with fresh pagination — avoid mutating `this`
      final built = _clone()..paginate(page: page, perPage: size);
      final rows = await built.get();
      if (rows.isEmpty) break;
      final continueProcessing = await callback(rows);
      if (continueProcessing == false) break;
      if (rows.length < size) break;
      page++;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TERMINAL — AGGREGATES
  // ══════════════════════════════════════════════════════════════════════════

  /// `SELECT COUNT(column) AS aggregate`
  ///
  /// Defaults to `COUNT(*)`.
  Future<int> count([String column = '*']) async {
    final compiled = SqlCompiler.compileAggregate(this, 'COUNT', column);
    _log(compiled);
    final result = await _db.rawQuery(compiled.sql, compiled.bindings);
    return (result.first['aggregate'] as int?) ?? 0;
  }

  /// `SELECT MAX(column) AS aggregate`
  Future<num?> max(String column) => _aggregate('MAX', column);

  /// `SELECT MIN(column) AS aggregate`
  Future<num?> min(String column) => _aggregate('MIN', column);

  /// `SELECT AVG(column) AS aggregate`
  Future<num?> avg(String column) => _aggregate('AVG', column);

  /// `SELECT SUM(column) AS aggregate`
  Future<num?> sum(String column) => _aggregate('SUM', column);

  /// Returns `true` if at least one matching row exists.
  ///
  /// ```dart
  /// final emailTaken = await db.table('users')
  ///   .where('email', WhereOp.eq, 'ahmed@example.com')
  ///   .exists();
  /// ```
  Future<bool> exists() async => (await count()) > 0;

  /// Returns `true` if **no** matching row exists.
  Future<bool> doesntExist() async => !(await exists());

  Future<num?> _aggregate(String function, String column) async {
    final compiled = SqlCompiler.compileAggregate(this, function, column);
    _log(compiled);
    final result = await _db.rawQuery(compiled.sql, compiled.bindings);
    final value = result.first['aggregate'];
    if (value == null) return null;
    return num.tryParse(value.toString());
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TERMINAL — WRITE
  // ══════════════════════════════════════════════════════════════════════════

  /// Insert a single row. Returns the auto-increment id of the new row.
  ///
  /// ```dart
  /// final id = await db.table('users').insert({
  ///   'name': 'Ahmed',
  ///   'email': 'ahmed@example.com',
  ///   'age': 25,
  ///   'created_at': DateTime.now(),
  /// });
  /// ```
  Future<int> insert(Map<String, dynamic> data) async {
    final compiled = SqlCompiler.compileInsert(_tableName, data);
    _log(compiled);
    return _db.rawInsert(compiled.sql, compiled.bindings);
  }

  /// Insert multiple rows as a single batch operation.
  ///
  /// All rows are inserted in one transaction-like batch call for performance.
  ///
  /// ```dart
  /// await db.table('products').insertMany([
  ///   {'name': 'iPhone',  'price': 999},
  ///   {'name': 'Samsung', 'price': 799},
  /// ]);
  /// ```
  Future<void> insertMany(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return;
    // Use sqflite Batch for efficiency
    final db = _db as Database;
    final batch = db.batch();
    for (final row in rows) {
      final compiled = SqlCompiler.compileInsert(_tableName, row);
      batch.rawInsert(compiled.sql, compiled.bindings);
    }
    await batch.commit(noResult: true);
  }

  /// Insert or silently ignore on unique-constraint conflict.
  ///
  /// `INSERT OR IGNORE INTO ...`
  Future<int> insertOrIgnore(Map<String, dynamic> data) async {
    final compiled =
        SqlCompiler.compileInsert(_tableName, data, orIgnore: true);
    _log(compiled);
    return _db.rawInsert(compiled.sql, compiled.bindings);
  }

  /// Insert or replace on conflict (UPSERT).
  ///
  /// `INSERT OR REPLACE INTO ...`
  ///
  /// SQLite will delete the conflicting row and insert the new one,
  /// so the auto-increment id will change.
  Future<int> upsert(Map<String, dynamic> data) async {
    final compiled =
        SqlCompiler.compileInsert(_tableName, data, orReplace: true);
    _log(compiled);
    return _db.rawInsert(compiled.sql, compiled.bindings);
  }

  /// Update matching rows. Returns the number of rows affected.
  ///
  /// **Requires at least one WHERE clause** — throws
  /// [DangerousOperationException] otherwise. Use [updateAll] to
  /// intentionally update every row.
  ///
  /// ```dart
  /// final affected = await db.table('users')
  ///   .where('id', WhereOp.eq, userId)
  ///   .update({'name': 'Ahmed Ali', 'updated_at': DateTime.now()});
  /// ```
  Future<int> update(Map<String, dynamic> data) async {
    if (_where.isEmpty) {
      throw const DangerousOperationException(
        'update() without a WHERE clause would affect ALL rows. '
        'Add at least one where() condition, or call updateAll() explicitly.',
      );
    }
    final compiled = SqlCompiler.compileUpdate(_tableName, data, _where);
    _log(compiled);
    return _db.rawUpdate(compiled.sql, compiled.bindings);
  }

  /// Update every row in the table (no WHERE clause).
  ///
  /// This is the explicit, intentional counterpart to [update].
  Future<int> updateAll(Map<String, dynamic> data) async {
    final compiled = SqlCompiler.compileUpdate(_tableName, data, []);
    _log(compiled);
    return _db.rawUpdate(compiled.sql, compiled.bindings);
  }

  /// Increment a numeric column by [by] (default: 1).
  ///
  /// Additional columns can be updated at the same time via [extra].
  ///
  /// ```dart
  /// await db.table('posts')
  ///   .where('id', WhereOp.eq, postId)
  ///   .increment('views');
  ///
  /// await db.table('products')
  ///   .where('id', WhereOp.eq, id)
  ///   .increment('stock', by: 5, extra: {'updated_at': DateTime.now()});
  /// ```
  Future<int> increment(
    String column, {
    num by = 1,
    Map<String, dynamic>? extra,
  }) {
    final data = <String, dynamic>{
      column: RawValue('`$column` + $by'),
      ...?extra,
    };
    return update(data);
  }

  /// Decrement a numeric column by [by] (default: 1).
  ///
  /// ```dart
  /// await db.table('accounts')
  ///   .where('id', WhereOp.eq, accountId)
  ///   .decrement('balance', by: 100);
  /// ```
  Future<int> decrement(
    String column, {
    num by = 1,
    Map<String, dynamic>? extra,
  }) {
    final data = <String, dynamic>{
      column: RawValue('`$column` - $by'),
      ...?extra,
    };
    return update(data);
  }

  /// Delete matching rows. Returns the number of rows deleted.
  ///
  /// **Requires at least one WHERE clause** — throws
  /// [DangerousOperationException] otherwise. Use [truncate] to
  /// intentionally delete all rows.
  ///
  /// ```dart
  /// await db.table('users')
  ///   .where('id', WhereOp.eq, userId)
  ///   .delete();
  /// ```
  Future<int> delete() async {
    if (_where.isEmpty) {
      throw const DangerousOperationException(
        'delete() without a WHERE clause would delete ALL rows. '
        'Add at least one where() condition, or call truncate() explicitly.',
      );
    }
    final compiled = SqlCompiler.compileDelete(_tableName, _where);
    _log(compiled);
    return _db.rawDelete(compiled.sql, compiled.bindings);
  }

  /// Delete every row in the table (no WHERE clause).
  ///
  /// This is the explicit, intentional counterpart to [delete].
  Future<int> truncate() async {
    return _db.rawDelete('DELETE FROM `$_tableName`');
  }

  // ══════════════════════════════════════════════════════════════════════════
  // DEBUG
  // ══════════════════════════════════════════════════════════════════════════

  /// Returns the compiled SQL string (without bindings) for inspection.
  ///
  /// ```dart
  /// print(db.table('users').where('age', WhereOp.gt, 18).toSql());
  /// // SELECT * FROM `users` WHERE `age` > ?
  /// ```
  String toSql() => SqlCompiler.compileSelect(this).sql;

  /// Returns a debug string showing both the SQL and its bindings.
  ///
  /// String values are quoted in the output for clarity.
  ///
  /// ```dart
  /// print(db.table('users').where('age', WhereOp.gt, 18).toSqlWithBindings());
  /// // SELECT * FROM `users` WHERE `age` > ? | bindings: [18]
  ///
  /// print(db.table('users').whereIn('role', ['admin', 'user']).toSqlWithBindings());
  /// // SELECT * FROM `users` WHERE `role` IN (?, ?) | bindings: ['admin', 'user']
  /// ```
  String toSqlWithBindings() {
    final c = SqlCompiler.compileSelect(this);
    final formatted = c.bindings.map((v) => v is String ? "'$v'" : '$v').toList();
    return '${c.sql} | bindings: $formatted';
  }

  // ══════════════════════════════════════════════════════════════════════════
  // INTERNAL — Exposed to compiler (package-internal)
  // ══════════════════════════════════════════════════════════════════════════

  @internal
  String get tableName => _tableName;

  @internal
  List<String> get columns => List.unmodifiable(_columns);

  @internal
  bool get distinct => _distinct;

  @internal
  List<WhereClause> get whereClauses => List.unmodifiable(_where);

  @internal
  List<JoinClause> get joins => List.unmodifiable(_joins);

  @internal
  List<OrderClause> get orders => List.unmodifiable(_orders);

  @internal
  String? get groupByColumn => _groupBy;

  @internal
  String? get havingClause => _having;

  @internal
  int? get limitCount => _limit;

  @internal
  int? get offsetCount => _offset;

  // ── Private helpers ───────────────────────────────────────────────────────

  void _assertValidOperator(String op) {
    if (!WhereOp.isValid(op)) {
      throw InvalidOperatorException(
        'Invalid operator: "$op". '
        'Valid operators: ${WhereOp.all.join(', ')}',
      );
    }
  }

  void _assertNonEmpty(List<dynamic> values, String method) {
    if (values.isEmpty) {
      throw SqlBuilderException(
        '$method() requires at least one value.',
      );
    }
  }

  void _log(CompiledQuery compiled) {
    // Import is via sql_compiler.dart which imports logger
    // Logger call happens here lazily
    // ignore: avoid_print (logger does its own assert guard)
    assert(() {
      if (true) {} // logger called inside SqlCompiler / QueryBuilder methods
      return true;
    }());
  }

  /// Creates a shallow copy of this builder (used by [chunk]).
  QueryBuilder _clone() {
    final copy = QueryBuilder(database: _db, tableName: _tableName);
    copy._columns = List.of(_columns);
    copy._distinct = _distinct;
    copy._where.addAll(_where);
    copy._joins.addAll(_joins);
    copy._orders.addAll(_orders);
    copy._groupBy = _groupBy;
    copy._having = _having;
    copy._limit = _limit;
    copy._offset = _offset;
    return copy;
  }
}
