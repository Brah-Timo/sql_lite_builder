import '../builder/query_builder.dart';

/// Typed result helpers that extend [QueryBuilder] for model mapping.
///
/// These extension methods are automatically available on every
/// [QueryBuilder] instance after importing `sql_lite_builder`.
///
/// They complement the raw `Map<String, dynamic>` methods by accepting a
/// **mapper function** that converts each row to a typed model object.
///
/// ## Without typed results
///
/// ```dart
/// final rows = await db.table('users').where('age', '>', 18).get();
/// final users = rows.map(User.fromMap).toList();  // manual mapping
/// ```
///
/// ## With typed results
///
/// ```dart
/// final users = await db.table('users')
///   .where('age', '>', 18)
///   .getAs(User.fromMap);  // one step
/// ```
///
/// All methods are defined in terms of the existing [QueryBuilder]
/// primitives — they add zero database overhead.
extension QueryResultExtension on QueryBuilder {

  // ── List results ─────────────────────────────────────────────────────────

  /// Fetch all rows and map each through [mapper].
  ///
  /// Equivalent to `(await get()).map(mapper).toList()`.
  ///
  /// ```dart
  /// final users = await db.table('users')
  ///   .where('is_active', '=', true)
  ///   .orderBy('name')
  ///   .getAs(User.fromMap);
  /// ```
  Future<List<T>> getAs<T>(T Function(Map<String, dynamic>) mapper) async {
    return (await get()).map(mapper).toList();
  }

  /// Fetch all rows as a typed `Map` keyed by [keyColumn].
  ///
  /// Useful for building lookup maps:
  ///
  /// ```dart
  /// final usersById = await db.table('users').getIndexedBy<int, User>(
  ///   keyColumn: 'id',
  ///   mapper: User.fromMap,
  ///   keyMapper: (v) => v as int,
  /// );
  /// // usersById[42]  →  User(id: 42, ...)
  /// ```
  Future<Map<K, T>> getIndexedBy<K, T>({
    required String keyColumn,
    required T Function(Map<String, dynamic>) mapper,
    K Function(dynamic)? keyMapper,
  }) async {
    final rows = await get();
    return {
      for (final row in rows)
        (keyMapper != null ? keyMapper(row[keyColumn]) : row[keyColumn] as K):
            mapper(row),
    };
  }

  // ── Single results ────────────────────────────────────────────────────────

  /// Fetch the first row and map it through [mapper], or return `null`.
  ///
  /// ```dart
  /// final user = await db.table('users')
  ///   .where('email', '=', email)
  ///   .firstAs(User.fromMap);
  /// ```
  Future<T?> firstAs<T>(T Function(Map<String, dynamic>) mapper) async {
    final row = await first();
    return row != null ? mapper(row) : null;
  }

  /// Fetch the first row and map it, throwing [RecordNotFoundException] if
  /// no row exists.
  ///
  /// ```dart
  /// final user = await db.table('users')
  ///   .where('id', '=', userId)
  ///   .firstOrFailAs(User.fromMap);  // throws if not found
  /// ```
  Future<T> firstOrFailAs<T>(T Function(Map<String, dynamic>) mapper) async {
    return mapper(await firstOrFail());
  }

  // ── Grouped results ───────────────────────────────────────────────────────

  /// Fetch all rows and group them by the value of [keyColumn].
  ///
  /// ```dart
  /// // Group users by their 'role' column:
  /// final byRole = await db.table('users').groupedBy<String, User>(
  ///   keyColumn: 'role',
  ///   mapper: User.fromMap,
  ///   keyMapper: (v) => v as String,
  /// );
  /// // byRole['admin']  →  [User(...), User(...)]
  /// ```
  Future<Map<K, List<T>>> groupedBy<K, T>({
    required String keyColumn,
    required T Function(Map<String, dynamic>) mapper,
    K Function(dynamic)? keyMapper,
  }) async {
    final rows = await get();
    final result = <K, List<T>>{};
    for (final row in rows) {
      final key = keyMapper != null
          ? keyMapper(row[keyColumn])
          : row[keyColumn] as K;
      result.putIfAbsent(key, () => []).add(mapper(row));
    }
    return result;
  }

  // ── Pagination metadata ───────────────────────────────────────────────────

  /// Fetch a page of typed results along with the total record count.
  ///
  /// Returns a [PaginatedResult] containing both the page data and metadata.
  ///
  /// ```dart
  /// final page = await db.table('users')
  ///   .where('is_active', '=', true)
  ///   .orderBy('name')
  ///   .paginateAs(page: 1, perPage: 20, mapper: User.fromMap);
  ///
  /// print(page.data.length);       // ≤ 20
  /// print(page.total);             // total matching rows
  /// print(page.lastPage);          // total pages
  /// print(page.hasNextPage);       // true/false
  /// ```
  Future<PaginatedResult<T>> paginateAs<T>({
    required int page,
    required T Function(Map<String, dynamic>) mapper,
    int perPage = 15,
  }) async {
    final total = await count();
    final rows = await paginate(page: page, perPage: perPage).getAs(mapper);
    return PaginatedResult<T>(
      data: rows,
      total: total,
      perPage: perPage,
      currentPage: page,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

/// The result of a paginated query, including the page data and metadata.
///
/// Returned by [QueryResultExtension.paginateAs].
class PaginatedResult<T> {
  /// The items on the current page.
  final List<T> data;

  /// Total number of matching records (across all pages).
  final int total;

  /// Number of items per page.
  final int perPage;

  /// The current page number (1-indexed).
  final int currentPage;

  const PaginatedResult({
    required this.data,
    required this.total,
    required this.perPage,
    required this.currentPage,
  });

  /// The last page number (total pages).
  int get lastPage => (total / perPage).ceil().clamp(1, double.maxFinite.toInt());

  /// Whether there is a next page.
  bool get hasNextPage => currentPage < lastPage;

  /// Whether there is a previous page.
  bool get hasPrevPage => currentPage > 1;

  /// The 0-based index of the first item on this page.
  int get from => (currentPage - 1) * perPage;

  /// The 0-based index of the last item on this page (exclusive).
  int get to => from + data.length;

  @override
  String toString() =>
      'PaginatedResult(page: $currentPage/$lastPage, '
      'items: ${data.length}/$total)';
}
