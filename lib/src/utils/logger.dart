/// Debug logger for sql_lite_builder.
///
/// Prints generated SQL and its bindings during development.
/// All logging is guarded by `assert(...)` so it is **completely stripped**
/// in release/profile builds — zero overhead in production.
///
/// ## Usage
///
/// Logging is enabled by default in debug mode. Disable it globally:
///
/// ```dart
/// SqlLiteLogger.enabled = false;
/// ```
///
/// Or disable binding output to show SQL only:
///
/// ```dart
/// SqlLiteLogger.showBindings = false;
/// ```
///
/// ## Sample Output
/// ```
/// 🗄️  [sql_lite_builder] SELECT `id`, `name` FROM `users` WHERE `age` > ? ORDER BY `name` ASC LIMIT 20
///    ↳ Bindings: [18]
///    ↳ Duration: 2ms
/// ```
class SqlLiteLogger {
  SqlLiteLogger._();

  /// Whether to print queries. Defaults to `true` in debug mode.
  static bool enabled = true;

  /// Whether to include bindings in the log output.
  static bool showBindings = true;

  /// Whether to show query execution duration.
  static bool showDuration = true;

  /// Custom log sink. Override to redirect output (e.g. to a file or service).
  ///
  /// ```dart
  /// SqlLiteLogger.sink = (message) => myLogger.debug(message);
  /// ```
  static void Function(String message) sink = _defaultSink;

  static void _defaultSink(String message) => print(message);

  // ── Internal API (used by QueryBuilder) ──────────────────────────────────

  /// Logs a compiled query before execution.
  static void logQuery(String sql, List<dynamic> bindings) {
    assert(() {
      if (!enabled) return true;
      final bindingsStr =
          showBindings ? '\n   ↳ Bindings: $bindings' : '';
      sink('🗄️  [sql_lite_builder] $sql$bindingsStr');
      return true;
    }());
  }

  /// Logs a query alongside its execution duration in milliseconds.
  static void logQueryWithDuration(
    String sql,
    List<dynamic> bindings,
    Duration duration,
  ) {
    assert(() {
      if (!enabled) return true;
      final bindingsStr =
          showBindings ? '\n   ↳ Bindings: $bindings' : '';
      final durationStr =
          showDuration ? '\n   ↳ Duration: ${duration.inMilliseconds}ms' : '';
      sink('🗄️  [sql_lite_builder] $sql$bindingsStr$durationStr');
      return true;
    }());
  }

  /// Logs a migration event.
  static void logMigration(int version, String description) {
    assert(() {
      if (!enabled) return true;
      sink('🔄 [sql_lite_builder] Migration v$version applied: $description');
      return true;
    }());
  }

  /// Logs a warning (e.g. missing index, deprecated usage).
  static void warn(String message) {
    assert(() {
      if (!enabled) return true;
      sink('⚠️  [sql_lite_builder] WARNING: $message');
      return true;
    }());
  }
}
