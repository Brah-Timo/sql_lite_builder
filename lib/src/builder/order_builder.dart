/// Represents a single ORDER BY expression.
///
/// Created by [QueryBuilder.orderBy] and [QueryBuilder.inRandomOrder].
/// You do not instantiate [OrderClause] directly.
///
/// ```dart
/// db.table('users')
///   .orderBy('name')                        // → ORDER BY `name` ASC
///   .orderBy('created_at', descending: true) // → ORDER BY `created_at` DESC
///   .get();
/// ```
class OrderClause {
  /// The column name or raw SQL expression.
  final String column;

  /// Whether to sort in descending order.
  final bool descending;

  /// If `true`, [column] is used as-is (a raw SQL expression).
  ///
  /// Used by [QueryBuilder.inRandomOrder] which produces `RANDOM()`.
  final bool raw;

  const OrderClause({
    required this.column,
    required this.descending,
    this.raw = false,
  });

  /// Compiles this clause into a SQL fragment.
  String toSql() {
    if (raw) return column;
    return descending ? '$column DESC' : '$column ASC';
  }

  @override
  String toString() => 'OrderClause($column ${descending ? 'DESC' : 'ASC'})';
}
