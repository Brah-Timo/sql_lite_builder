import 'package:sql_lite_builder/sql_lite_builder.dart';

/// User model — maps to the `users` table.
class User {
  final int id;
  final String name;
  final String email;
  final int age;
  final bool isActive;
  final DateTime createdAt;

  const User({
    required this.id,
    required this.name,
    required this.email,
    required this.age,
    required this.isActive,
    required this.createdAt,
  });

  // ── Mapping ───────────────────────────────────────────────────────────────

  /// Create a [User] from a database row.
  factory User.fromMap(Map<String, dynamic> map) => User(
        id: map['id'] as int,
        name: map['name'] as String,
        email: map['email'] as String,
        age: map['age'] as int,
        isActive: TypeConverter.toBool(map['is_active']) ?? true,
        createdAt: TypeConverter.toDateTime(map['created_at']) ?? DateTime.now(),
      );

  /// Convert to a map suitable for database insertion.
  Map<String, dynamic> toInsertMap() => {
        'name': name,
        'email': email,
        'age': age,
        'is_active': isActive,
        'created_at': createdAt.toUtc().toIso8601String(),
      };

  User copyWith({
    int? id,
    String? name,
    String? email,
    int? age,
    bool? isActive,
    DateTime? createdAt,
  }) =>
      User(
        id: id ?? this.id,
        name: name ?? this.name,
        email: email ?? this.email,
        age: age ?? this.age,
        isActive: isActive ?? this.isActive,
        createdAt: createdAt ?? this.createdAt,
      );

  @override
  String toString() => 'User($id: $name <$email>, age: $age)';

  @override
  bool operator ==(Object other) =>
      other is User && other.id == id && other.email == email;

  @override
  int get hashCode => Object.hash(id, email);
}
