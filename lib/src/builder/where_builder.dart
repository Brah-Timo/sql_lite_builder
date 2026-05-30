/// Type-safe SQL operator constants used in WHERE clauses.
///
/// Using [WhereOp] prevents typos in operator strings and makes queries
/// more readable and IDE-discoverable.
///
/// ```dart
/// // ✅ Type-safe
/// .where('age', WhereOp.gt, 18)
///
/// // ✅ Also accepted (string shorthand)
/// .where('age', '>', 18)
/// ```
abstract class WhereOp {
  WhereOp._();

  // ── Comparison ────────────────────────────────────────────────────────────

  /// Equal to (`=`)
  static const String eq = '=';

  /// Not equal to (`!=`)
  static const String ne = '!=';

  /// Not equal to (SQL standard: `<>`)
  static const String neAlt = '<>';

  /// Greater than (`>`)
  static const String gt = '>';

  /// Less than (`<`)
  static const String lt = '<';

  /// Greater than or equal to (`>=`)
  static const String gte = '>=';

  /// Less than or equal to (`<=`)
  static const String lte = '<=';

  // ── Pattern matching ──────────────────────────────────────────────────────

  /// Case-insensitive pattern matching (`LIKE`)
  ///
  /// Use `%` as wildcard: `'%ahmed%'`, `'ahmed%'`, `'%ahmed'`
  static const String like = 'LIKE';

  /// Negated LIKE (`NOT LIKE`)
  static const String notLike = 'NOT LIKE';

  /// Case-sensitive glob pattern matching (`GLOB`)
  ///
  /// Use `*` as wildcard: `'*ahmed*'`
  static const String glob = 'GLOB';

  // ── Full set for validation ───────────────────────────────────────────────

  /// All valid operator strings.
  static const Set<String> all = {
    eq, ne, neAlt, gt, lt, gte, lte, like, notLike, glob,
  };

  /// Returns `true` if [op] is a recognised operator.
  static bool isValid(String op) => all.contains(op.toUpperCase());
}

// ─────────────────────────────────────────────────────────────────────────────

/// The type of a WHERE clause — determines how the compiler processes it.
enum WhereType {
  /// `column op value` — the most common form.
  basic,

  /// `column IN (?, ?, ...)`
  whereIn,

  /// `column NOT IN (?, ?, ...)`
  whereNotIn,

  /// `column BETWEEN ? AND ?`
  between,

  /// `column NOT BETWEEN ? AND ?`
  notBetween,

  /// `column IS NULL`
  isNull,

  /// `column IS NOT NULL`
  isNotNull,

  /// `(nested conditions...)`
  nested,

  /// Raw SQL expression with manual bindings.
  raw,
}

// ─────────────────────────────────────────────────────────────────────────────

/// How this clause is joined to the previous one.
enum WhereConjunction {
  /// `AND` — the default.
  and,

  /// `OR`
  or,
}

// ─────────────────────────────────────────────────────────────────────────────

/// Represents a single condition in a WHERE clause.
///
/// [WhereClause] objects are immutable data containers. They are created
/// by [QueryBuilder] methods and consumed by [SqlCompiler] to produce SQL.
///
/// You do not create [WhereClause] objects directly — use the builder API.
class WhereClause {
  /// The column name (or raw SQL for [WhereType.raw]).
  final String column;

  /// The operator string (e.g. `'='`, `'>'`, `'LIKE'`).
  final String operator;

  /// The bound value(s).
  ///
  /// - [WhereType.basic] → single value
  /// - [WhereType.whereIn] / [WhereType.whereNotIn] → `List<dynamic>`
  /// - [WhereType.between] / [WhereType.notBetween] → `List<dynamic>` with 2 elements
  /// - [WhereType.isNull] / [WhereType.isNotNull] → `null`
  /// - [WhereType.nested] → `List<WhereClause>`
  /// - [WhereType.raw] → `List<dynamic>` (bindings for the raw SQL)
  final dynamic value;

  /// Whether this clause is joined with AND or OR.
  final WhereConjunction conjunction;

  /// How the compiler should interpret this clause.
  final WhereType type;

  const WhereClause({
    required this.column,
    required this.operator,
    required this.value,
    required this.conjunction,
    required this.type,
  });

  @override
  String toString() =>
      'WhereClause(${conjunction.name.toUpperCase()} $column $operator $value [${type.name}])';
}
