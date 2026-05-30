/// # sql_lite_builder
///
/// A type-safe, fluent SQL query builder for Flutter + sqflite.
///
/// ## Philosophy
/// No raw SQL strings. No code generation. No ORM overhead.
/// Just clean, chainable, injection-safe query building.
///
/// ## Quick Start
/// ```dart
/// import 'package:sql_lite_builder/sql_lite_builder.dart';
///
/// // After opening your sqflite Database, use .table() directly:
/// final users = await db.table('users')
///   .select(['id', 'name', 'email'])
///   .where('age', WhereOp.gt, 18)
///   .where('is_active', WhereOp.eq, true)
///   .orderBy('name')
///   .limit(20)
///   .get();
///
/// // Insert
/// final newId = await db.table('users').insert({
///   'name': 'Ahmed',
///   'email': 'ahmed@example.com',
///   'age': 25,
/// });
///
/// // Update (safe — throws if no WHERE)
/// await db.table('users')
///   .where('id', WhereOp.eq, newId)
///   .update({'name': 'Ahmed Ali'});
///
/// // Delete (safe — throws if no WHERE)
/// await db.table('users')
///   .where('is_active', WhereOp.eq, false)
///   .delete();
/// ```
///
/// ## Security
/// All values are passed as `?` parameterized bindings — never interpolated
/// into the SQL string — providing complete protection against SQL Injection.
library sql_lite_builder;

// ── Core ────────────────────────────────────────────────────────────────────
export 'src/core/database_extension.dart'
    show
        SqlLiteBuilderExtension,
        QueryTransaction,
        SqlLiteBuilderConfig;
export 'src/core/query_result.dart'
    show QueryResultExtension, PaginatedResult;
export 'src/core/exceptions.dart';

// ── Builder ─────────────────────────────────────────────────────────────────
export 'src/builder/query_builder.dart';
export 'src/builder/where_builder.dart'
    show WhereOp, WhereClause, WhereType, WhereConjunction;
export 'src/builder/join_builder.dart' show JoinClause, JoinType;
export 'src/builder/order_builder.dart' show OrderClause;

// ── Schema ──────────────────────────────────────────────────────────────────
export 'src/schema/column_definition.dart';
export 'src/schema/table_schema.dart';
export 'src/schema/migration_runner.dart';

// ── Utils ───────────────────────────────────────────────────────────────────
export 'src/utils/type_converter.dart';
export 'src/utils/logger.dart';
