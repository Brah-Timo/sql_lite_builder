import '../core/exceptions.dart';

/// The type of SQL JOIN operation.
enum JoinType {
  /// `INNER JOIN` — returns rows with matching keys in both tables.
  inner,

  /// `LEFT JOIN` — returns all left-table rows plus matching right-table rows.
  left,

  /// `CROSS JOIN` — cartesian product of both tables (no ON clause).
  cross,

  /// `RIGHT JOIN` — **not supported by SQLite**.
  /// Attempting to use this will throw [UnsupportedDialectFeatureException].
  right,
}

// ─────────────────────────────────────────────────────────────────────────────

/// Represents a single JOIN clause in a SELECT query.
///
/// Created by [QueryBuilder.join], [QueryBuilder.leftJoin], etc.
/// You do not create [JoinClause] instances directly.
///
/// ```dart
/// db.table('orders')
///   .select(['orders.id', 'users.name'])
///   .join('users', 'orders.user_id', '=', 'users.id')
///   .get();
/// // → INNER JOIN users ON orders.user_id = users.id
/// ```
class JoinClause {
  /// The table to join.
  final String table;

  /// Left side of the ON condition (e.g. `'orders.user_id'`).
  final String first;

  /// Operator in the ON condition (usually `'='`).
  final String operator;

  /// Right side of the ON condition (e.g. `'users.id'`).
  final String second;

  /// The join type.
  final JoinType type;

  const JoinClause({
    required this.table,
    required this.first,
    required this.operator,
    required this.second,
    required this.type,
  });

  /// Compiles this join into a SQL fragment.
  ///
  /// Throws [UnsupportedDialectFeatureException] if [type] is [JoinType.right],
  /// which SQLite does not support.
  String toSql() {
    switch (type) {
      case JoinType.inner:
        return 'INNER JOIN $table ON $first $operator $second';
      case JoinType.left:
        return 'LEFT JOIN $table ON $first $operator $second';
      case JoinType.cross:
        return 'CROSS JOIN $table';
      case JoinType.right:
        throw const UnsupportedDialectFeatureException(
          'RIGHT JOIN is not supported by SQLite. '
          'Use LEFT JOIN with reversed table order instead.',
        );
    }
  }

  @override
  String toString() => 'JoinClause(${type.name.toUpperCase()} JOIN $table)';
}
