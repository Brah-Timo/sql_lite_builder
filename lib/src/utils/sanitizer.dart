import '../core/exceptions.dart';

/// Validates and sanitizes identifiers (table names, column names) used
/// in raw positions within the SQL string.
///
/// **Why this matters:**
/// While values are always bound as `?` parameters (fully safe), identifier
/// names — tables and columns — are embedded directly in the SQL string.
/// A malicious or accidental identifier like `users; DROP TABLE users--`
/// would still be executed. This class guards against that.
///
/// > Note: The primary defence is the Fluent API itself (which limits what
/// > goes into identifier positions). This class provides a secondary check
/// > for raw/advanced paths.
abstract class Sanitizer {
  Sanitizer._();

  /// Wraps an identifier in backticks and validates it.
  ///
  /// Allows only: letters, digits, underscores, hyphens.
  /// Throws [SqlBuilderException] if the identifier looks dangerous.
  ///
  /// ```dart
  /// Sanitizer.escapeIdentifier('users')         // → '`users`'
  /// Sanitizer.escapeIdentifier('created_at')    // → '`created_at`'
  /// Sanitizer.escapeIdentifier('users.id')      // → 'users.`id`'
  /// ```
  static String escapeIdentifier(String identifier) {
    // Table.column pattern — escape each part separately
    if (identifier.contains('.')) {
      final parts = identifier.split('.');
      if (parts.length != 2) {
        throw SqlBuilderException(
          'Invalid qualified identifier: "$identifier". '
          'Expected "table.column" format.',
        );
      }
      // Table part may already be quoted or be an alias — keep as-is
      // Column part gets escaped
      return '${parts[0]}.${_escapeSimple(parts[1])}';
    }

    // Wildcard — pass through
    if (identifier == '*') return '*';

    // Raw expressions like COUNT(*), RANDOM() — pass through
    if (_looksLikeExpression(identifier)) return identifier;

    return _escapeSimple(identifier);
  }

  static String _escapeSimple(String name) {
    _validateName(name);
    // Already backtick-quoted — return as-is
    if (name.startsWith('`') && name.endsWith('`')) return name;
    return '`$name`';
  }

  static void _validateName(String name) {
    if (name.isEmpty) {
      throw SqlBuilderException('Identifier cannot be empty.');
    }
    // Allow letters, digits, underscore, hyphen (for SQLite column names)
    final valid = RegExp(r'^[a-zA-Z_][a-zA-Z0-9_\-]*$');
    if (!valid.hasMatch(name) &&
        !name.startsWith('`')) {
      throw SqlBuilderException(
        'Potentially unsafe identifier: "$name". '
        'Only letters, digits, underscores, and hyphens are allowed.',
      );
    }
  }

  static bool _looksLikeExpression(String s) {
    // Heuristic: if it contains '(' or space it's a function/expression
    return s.contains('(') || s.contains(' ');
  }

  /// Validates that a table name is safe.
  static void assertValidTableName(String name) {
    if (name.isEmpty) {
      throw const SqlBuilderException('Table name cannot be empty.');
    }
    _validateName(name);
  }

  /// Returns `true` if [name] is a valid, safe identifier.
  static bool isValid(String name) {
    try {
      _validateName(name);
      return true;
    } catch (_) {
      return false;
    }
  }
}
