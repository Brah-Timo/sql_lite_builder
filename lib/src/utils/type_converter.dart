/// Bidirectional type converter between Dart types and SQLite storage types.
///
/// SQLite only has 5 storage classes: NULL, INTEGER, REAL, TEXT, BLOB.
/// Dart has many more types that need mapping:
///
/// | Dart Type        | SQLite Storage  | Notes                              |
/// |------------------|-----------------|------------------------------------|
/// | `null`           | NULL            |                                    |
/// | `bool`           | INTEGER (0/1)   | SQLite has no native BOOLEAN       |
/// | `int`            | INTEGER         | Direct mapping                     |
/// | `double`         | REAL            | Direct mapping                     |
/// | `String`         | TEXT            | Direct mapping                     |
/// | `DateTime`       | TEXT            | ISO 8601 format                    |
/// | `Enum`           | TEXT            | Stores `.name` property            |
/// | `List` (JSON)    | TEXT            | JSON-encoded string                |
/// | `Map` (JSON)     | TEXT            | JSON-encoded string                |
/// | `Uint8List`      | BLOB            | Direct mapping                     |
abstract class TypeConverter {
  TypeConverter._();

  // ── Dart → SQLite ──────────────────────────────────────────────────────

  /// Converts a Dart [value] into its SQLite-compatible storage form.
  ///
  /// This is called by [ParameterBinder] for every bound value, ensuring
  /// consistent and safe type handling throughout the package.
  static dynamic toSqlite(dynamic value) {
    if (value == null) return null;

    // bool → INTEGER (0 / 1)
    if (value is bool) return value ? 1 : 0;

    // DateTime → TEXT (ISO 8601)
    if (value is DateTime) return value.toUtc().toIso8601String();

    // Enum → TEXT (enum.name)
    if (value is Enum) return value.name;

    // int, double, String, Uint8List → direct pass-through
    return value;
  }

  // ── SQLite → Dart ──────────────────────────────────────────────────────

  /// Converts a SQLite column value back to a Dart [bool].
  ///
  /// Accepts INTEGER (0/1), String ('true'/'false'), or null.
  static bool? toBool(dynamic value) {
    if (value == null) return null;
    if (value is bool) return value;
    if (value is int) return value != 0;
    if (value is String) {
      final lower = value.toLowerCase();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    throw ArgumentError('Cannot convert "$value" to bool');
  }

  /// Converts a SQLite TEXT column value to a Dart [DateTime].
  ///
  /// Supports ISO 8601 strings. Returns null if [value] is null.
  static DateTime? toDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) return DateTime.parse(value);
    throw ArgumentError('Cannot convert "$value" to DateTime');
  }

  /// Converts a SQLite value to a specific [Enum] value by name.
  ///
  /// ```dart
  /// final status = TypeConverter.toEnum(row['status'], Status.values);
  /// ```
  static T? toEnum<T extends Enum>(dynamic value, List<T> values) {
    if (value == null) return null;
    final name = value.toString();
    for (final v in values) {
      if (v.name == name) return v;
    }
    throw ArgumentError('No enum value "$name" found in $T');
  }

  /// Converts a SQLite INTEGER column to a Dart [int].
  static int? toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  /// Converts a SQLite REAL column to a Dart [double].
  static double? toDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  /// Converts a SQLite TEXT column to a non-null [String].
  static String? toText(dynamic value) {
    if (value == null) return null;
    return value.toString();
  }
}
