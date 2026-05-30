/// Base exception for all sql_lite_builder errors.
///
/// All package-specific exceptions extend this class, allowing you to catch
/// every builder-related error with a single `on SqlBuilderException` clause.
///
/// ```dart
/// try {
///   await db.table('users').delete(); // Missing WHERE
/// } on DangerousOperationException catch (e) {
///   print('Safety guard: $e');
/// } on SqlBuilderException catch (e) {
///   print('General builder error: $e');
/// }
/// ```
class SqlBuilderException implements Exception {
  /// Human-readable explanation of what went wrong.
  final String message;

  /// Optional original error that triggered this exception.
  final Object? cause;

  const SqlBuilderException(this.message, {this.cause});

  @override
  String toString() => '[SqlBuilderException] $message'
      '${cause != null ? '\n  Caused by: $cause' : ''}';
}

// ─────────────────────────────────────────────────────────────────────────────

/// Thrown when [QueryBuilder.first] or [QueryBuilder.firstOrFail] finds
/// no matching record.
///
/// ```dart
/// try {
///   final user = await db.table('users')
///     .where('id', WhereOp.eq, 9999)
///     .firstOrFail();
/// } on RecordNotFoundException catch (e) {
///   print('Not found: $e');
/// }
/// ```
class RecordNotFoundException extends SqlBuilderException {
  const RecordNotFoundException(super.message, {super.cause});

  @override
  String toString() => '[RecordNotFoundException] $message';
}

// ─────────────────────────────────────────────────────────────────────────────

/// Thrown when a destructive operation (DELETE or UPDATE) is attempted
/// without any WHERE clause, which would affect every row in the table.
///
/// This is a safety guard. If you really want to affect all rows, use
/// [QueryBuilder.truncate] or [QueryBuilder.updateAll] explicitly.
///
/// ```dart
/// // ❌ Throws DangerousOperationException
/// await db.table('users').delete();
///
/// // ✅ Explicit full-table delete
/// await db.table('users').truncate();
/// ```
class DangerousOperationException extends SqlBuilderException {
  const DangerousOperationException(super.message, {super.cause});

  @override
  String toString() => '[DangerousOperationException] $message';
}

// ─────────────────────────────────────────────────────────────────────────────

/// Thrown when an invalid or unsupported SQL operator is used.
///
/// ```dart
/// // ❌ Throws InvalidOperatorException
/// .where('age', '???', 18)
/// ```
class InvalidOperatorException extends SqlBuilderException {
  const InvalidOperatorException(super.message, {super.cause});

  @override
  String toString() => '[InvalidOperatorException] $message';
}

// ─────────────────────────────────────────────────────────────────────────────

/// Thrown when a SQLite-unsupported feature is requested.
///
/// Example: SQLite does not support RIGHT JOIN or FULL OUTER JOIN.
///
/// ```dart
/// // ❌ Throws UnsupportedDialectFeatureException
/// db.table('orders').rightJoin('users', 'orders.user_id', '=', 'users.id')
/// ```
class UnsupportedDialectFeatureException extends SqlBuilderException {
  const UnsupportedDialectFeatureException(super.message, {super.cause});

  @override
  String toString() => '[UnsupportedDialectFeatureException] $message';
}

// ─────────────────────────────────────────────────────────────────────────────

/// Thrown when an invalid migration configuration is detected.
///
/// Examples: duplicate version numbers, missing `up` callbacks,
/// or version ordering violations.
class MigrationException extends SqlBuilderException {
  const MigrationException(super.message, {super.cause});

  @override
  String toString() => '[MigrationException] $message';
}

// ─────────────────────────────────────────────────────────────────────────────

/// Thrown when schema validation fails during debug mode.
///
/// This is only active when [SqlLiteBuilderConfig.validateSchema] is true.
/// It is never thrown in release builds.
class SchemaValidationException extends SqlBuilderException {
  const SchemaValidationException(super.message, {super.cause});

  @override
  String toString() => '[SchemaValidationException] $message';
}

// ─────────────────────────────────────────────────────────────────────────────

/// Thrown when a [QueryBuilder] method is called in an inconsistent state.
///
/// Example: calling `.having()` without a prior `.groupBy()`.
class InvalidQueryStateException extends SqlBuilderException {
  const InvalidQueryStateException(super.message, {super.cause});

  @override
  String toString() => '[InvalidQueryStateException] $message';
}
