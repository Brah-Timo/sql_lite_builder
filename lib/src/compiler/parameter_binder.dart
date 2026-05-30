import '../utils/type_converter.dart';

/// The security backbone of sql_lite_builder.
///
/// [ParameterBinder] collects every user-supplied value into a separate
/// [bindings] list instead of interpolating them into the SQL string.
/// When sqflite receives `(sql, bindings)`, it uses SQLite's native
/// **prepared statements**, which guarantee that no value — however
/// malicious — can alter the SQL structure.
///
/// ## How it works
///
/// Every time the [SqlCompiler] needs to place a value in the query it calls
/// [bind], which:
///   1. Converts the Dart value to its SQLite-compatible form.
///   2. Appends it to the internal [_bindings] list.
///   3. Returns `'?'` — the placeholder that goes into the SQL string.
///
/// ```dart
/// final binder = ParameterBinder();
/// final placeholder = binder.bind(42);   // → '?'
/// final placeholder2 = binder.bind(true); // → '?'
/// print(binder.bindings); // [42, 1]
/// ```
///
/// The caller assembles SQL like `"age > ?"` and keeps the actual values
/// in `binder.bindings`, passing both to sqflite together.
class ParameterBinder {
  final List<dynamic> _bindings = [];

  /// Converts [value], appends it to [bindings], and returns `'?'`.
  ///
  /// This is the **only** method the [SqlCompiler] should call when
  /// embedding a runtime value into a query.
  String bind(dynamic value) {
    _bindings.add(TypeConverter.toSqlite(value));
    return '?';
  }

  /// Binds multiple values at once and returns a comma-separated
  /// `'?, ?, ?'` placeholder string, ready for `IN (...)` clauses.
  ///
  /// ```dart
  /// final placeholders = binder.bindMany([1, 2, 3]);
  /// // placeholders == '?, ?, ?'
  /// // binder.bindings == [1, 2, 3]
  /// ```
  String bindMany(List<dynamic> values) {
    return values.map(bind).join(', ');
  }

  /// The ordered list of converted values to pass alongside the SQL string.
  ///
  /// This list is **unmodifiable** — access it after all [bind] calls.
  List<dynamic> get bindings => List.unmodifiable(_bindings);

  /// Number of bound parameters so far.
  int get length => _bindings.length;

  /// Whether any parameters have been bound.
  bool get isEmpty => _bindings.isEmpty;

  /// Resets the binder so it can be reused (rarely needed).
  void clear() => _bindings.clear();

  @override
  String toString() => 'ParameterBinder(${_bindings.length} bindings: $_bindings)';
}
