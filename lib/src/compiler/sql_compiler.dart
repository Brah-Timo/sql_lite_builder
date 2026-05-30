import '../builder/where_builder.dart';
import '../builder/query_builder.dart';
import '../core/exceptions.dart';
import '../utils/sanitizer.dart';
import 'parameter_binder.dart';

/// The result of a [SqlCompiler] compilation pass.
///
/// Contains the final SQL string and its ordered parameter bindings,
/// ready to be passed to sqflite's `rawQuery` / `rawInsert` / etc.
class CompiledQuery {
  /// The SQL string with `?` placeholders.
  final String sql;

  /// Ordered list of values corresponding to each `?` placeholder.
  final List<dynamic> bindings;

  const CompiledQuery(this.sql, this.bindings);

  @override
  String toString() => 'SQL: $sql\nBindings: $bindings';
}

// ─────────────────────────────────────────────────────────────────────────────

/// Transforms a [QueryBuilder]'s accumulated state into safe, executable SQL.
///
/// ## Design Principles
///
/// 1. **Values are never interpolated** — every runtime value goes through
///    [ParameterBinder] and becomes a `?` placeholder.
///
/// 2. **Identifiers are escaped** — table/column names are wrapped in
///    backticks via [Sanitizer.escapeIdentifier].
///
/// 3. **All methods are static** — [SqlCompiler] is a pure function library
///    with no mutable state; safe to call concurrently.
///
/// 4. **WHERE compilation is recursive** — nested groups (`whereNested`)
///    are handled by re-entrant calls to [_compileWhereClauses].
abstract class SqlCompiler {
  SqlCompiler._();

  // ══════════════════════════════════════════════════════════════════════════
  // SELECT
  // ══════════════════════════════════════════════════════════════════════════

  /// Compiles a SELECT query from [builder].
  static CompiledQuery compileSelect(QueryBuilder builder) {
    final binder = ParameterBinder();
    final buf = StringBuffer();

    // SELECT [DISTINCT] columns
    buf.write('SELECT ');
    if (builder.distinct) buf.write('DISTINCT ');
    buf.write(builder.columns.join(', '));

    // FROM table
    buf.write(' FROM ${Sanitizer.escapeIdentifier(builder.tableName)}');

    // JOINs
    for (final join in builder.joins) {
      buf.write(' ${join.toSql()}');
    }

    // WHERE
    final where = _compileWhereClauses(builder.whereClauses, binder);
    if (where.isNotEmpty) buf.write(' WHERE $where');

    // GROUP BY
    if (builder.groupByColumn != null) {
      buf.write(' GROUP BY ${builder.groupByColumn}');
      if (builder.havingClause != null) {
        buf.write(' HAVING ${builder.havingClause}');
      }
    }

    // ORDER BY
    if (builder.orders.isNotEmpty) {
      buf.write(' ORDER BY ${builder.orders.map((o) => o.toSql()).join(', ')}');
    }

    // LIMIT
    if (builder.limitCount != null) {
      buf.write(' LIMIT ${builder.limitCount}');
    }

    // OFFSET (only valid with LIMIT in SQLite)
    if (builder.offsetCount != null) {
      if (builder.limitCount == null) {
        // SQLite requires LIMIT when using OFFSET; use -1 for unlimited
        buf.write(' LIMIT -1');
      }
      buf.write(' OFFSET ${builder.offsetCount}');
    }

    return CompiledQuery(buf.toString(), binder.bindings);
  }

  // ══════════════════════════════════════════════════════════════════════════
  // AGGREGATE  (COUNT, MAX, MIN, AVG, SUM)
  // ══════════════════════════════════════════════════════════════════════════

  /// Compiles an aggregate query (e.g. `SELECT COUNT(*) as aggregate`).
  static CompiledQuery compileAggregate(
    QueryBuilder builder,
    String function,
    String column,
  ) {
    final binder = ParameterBinder();
    final buf = StringBuffer();

    // COUNT(*) gets no escaping; named columns do
    final col = column == '*' ? '*' : Sanitizer.escapeIdentifier(column);
    buf.write('SELECT $function($col) AS aggregate');
    buf.write(' FROM ${Sanitizer.escapeIdentifier(builder.tableName)}');

    for (final join in builder.joins) {
      buf.write(' ${join.toSql()}');
    }

    final where = _compileWhereClauses(builder.whereClauses, binder);
    if (where.isNotEmpty) buf.write(' WHERE $where');

    if (builder.groupByColumn != null) {
      buf.write(' GROUP BY ${builder.groupByColumn}');
      if (builder.havingClause != null) {
        buf.write(' HAVING ${builder.havingClause}');
      }
    }

    return CompiledQuery(buf.toString(), binder.bindings);
  }

  // ══════════════════════════════════════════════════════════════════════════
  // INSERT
  // ══════════════════════════════════════════════════════════════════════════

  /// Compiles an INSERT statement.
  ///
  /// [orIgnore] → `INSERT OR IGNORE INTO ...`
  /// [orReplace] → `INSERT OR REPLACE INTO ...` (upsert)
  static CompiledQuery compileInsert(
    String table,
    Map<String, dynamic> data, {
    bool orIgnore = false,
    bool orReplace = false,
  }) {
    if (data.isEmpty) {
      throw const InvalidQueryStateException(
        'insert() requires at least one column-value pair.',
      );
    }

    final binder = ParameterBinder();

    final conflict = orIgnore
        ? 'OR IGNORE '
        : orReplace
            ? 'OR REPLACE '
            : '';

    final columns =
        data.keys.map(Sanitizer.escapeIdentifier).join(', ');

    final placeholders = data.values.map((v) {
      if (v is RawValue) return v.expression;
      return binder.bind(v);
    }).join(', ');

    final sql =
        'INSERT ${conflict}INTO ${Sanitizer.escapeIdentifier(table)} '
        '($columns) VALUES ($placeholders)';

    return CompiledQuery(sql, binder.bindings);
  }

  // ══════════════════════════════════════════════════════════════════════════
  // UPDATE
  // ══════════════════════════════════════════════════════════════════════════

  /// Compiles an UPDATE statement.
  static CompiledQuery compileUpdate(
    String table,
    Map<String, dynamic> data,
    List<WhereClause> whereClauses,
  ) {
    if (data.isEmpty) {
      throw const InvalidQueryStateException(
        'update() requires at least one column-value pair.',
      );
    }

    final binder = ParameterBinder();

    final setClauses = data.entries.map((entry) {
      final col = Sanitizer.escapeIdentifier(entry.key);
      if (entry.value is RawValue) {
        return '$col = ${(entry.value as RawValue).expression}';
      }
      return '$col = ${binder.bind(entry.value)}';
    }).join(', ');

    final buf =
        StringBuffer('UPDATE ${Sanitizer.escapeIdentifier(table)} SET $setClauses');

    final where = _compileWhereClauses(whereClauses, binder);
    if (where.isNotEmpty) buf.write(' WHERE $where');

    return CompiledQuery(buf.toString(), binder.bindings);
  }

  // ══════════════════════════════════════════════════════════════════════════
  // DELETE
  // ══════════════════════════════════════════════════════════════════════════

  /// Compiles a DELETE statement.
  static CompiledQuery compileDelete(
    String table,
    List<WhereClause> whereClauses,
  ) {
    final binder = ParameterBinder();
    final buf =
        StringBuffer('DELETE FROM ${Sanitizer.escapeIdentifier(table)}');

    final where = _compileWhereClauses(whereClauses, binder);
    if (where.isNotEmpty) buf.write(' WHERE $where');

    return CompiledQuery(buf.toString(), binder.bindings);
  }

  // ══════════════════════════════════════════════════════════════════════════
  // WHERE — private recursive compiler
  // ══════════════════════════════════════════════════════════════════════════

  static String _compileWhereClauses(
    List<WhereClause> clauses,
    ParameterBinder binder,
  ) {
    if (clauses.isEmpty) return '';

    final parts = <String>[];

    for (var i = 0; i < clauses.length; i++) {
      final clause = clauses[i];
      final prefix = i == 0 ? '' : '${clause.conjunction.name.toUpperCase()} ';
      final fragment = _compileSingleClause(clause, binder);
      parts.add('$prefix$fragment');
    }

    return parts.join(' ');
  }

  static String _compileSingleClause(
    WhereClause clause,
    ParameterBinder binder,
  ) {
    final col = clause.column.isNotEmpty
        ? Sanitizer.escapeIdentifier(clause.column)
        : '';

    switch (clause.type) {
      // ── basic: column op ? ────────────────────────────────────────────────
      case WhereType.basic:
        return '$col ${clause.operator} ${binder.bind(clause.value)}';

      // ── whereIn: column IN (?, ...) ───────────────────────────────────────
      case WhereType.whereIn:
        final values = clause.value as List<dynamic>;
        final placeholders = binder.bindMany(values);
        return '$col IN ($placeholders)';

      // ── whereNotIn: column NOT IN (?, ...) ────────────────────────────────
      case WhereType.whereNotIn:
        final values = clause.value as List<dynamic>;
        final placeholders = binder.bindMany(values);
        return '$col NOT IN ($placeholders)';

      // ── between: column BETWEEN ? AND ? ───────────────────────────────────
      case WhereType.between:
        final range = clause.value as List<dynamic>;
        return '$col BETWEEN ${binder.bind(range[0])} AND ${binder.bind(range[1])}';

      // ── notBetween: column NOT BETWEEN ? AND ? ────────────────────────────
      case WhereType.notBetween:
        final range = clause.value as List<dynamic>;
        return '$col NOT BETWEEN ${binder.bind(range[0])} AND ${binder.bind(range[1])}';

      // ── isNull: column IS NULL ────────────────────────────────────────────
      case WhereType.isNull:
        return '$col IS NULL';

      // ── isNotNull: column IS NOT NULL ─────────────────────────────────────
      case WhereType.isNotNull:
        return '$col IS NOT NULL';

      // ── nested: (sub-conditions) ──────────────────────────────────────────
      case WhereType.nested:
        final sub = clause.value as List<WhereClause>;
        if (sub.isEmpty) return '';
        final inner = _compileWhereClauses(sub, binder);
        return '($inner)';

      // ── raw: verbatim SQL with manual bindings ────────────────────────────
      case WhereType.raw:
        final rawBindings = clause.value as List<dynamic>;
        for (final b in rawBindings) binder.bind(b);
        return clause.column; // column field holds the raw SQL
    }
  }
}
