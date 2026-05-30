# Architecture — sql_lite_builder

How the library is designed internally and why.

---

## Overview

```
User Code
    │
    ▼
DatabaseExtension.table('users')
    │  creates
    ▼
QueryBuilder          ← accumulates state (fluent API)
    │  passes state to
    ▼
SqlCompiler           ← transforms state into SQL + bindings
    │  uses
    ├─ ParameterBinder   ← collects values as '?' placeholders
    ├─ Sanitizer         ← escapes identifiers (table/column names)
    └─ WhereClause list  ← recursive WHERE compilation
    │
    ▼
sqflite (rawQuery / rawInsert / rawUpdate / rawDelete)
    │
    ▼
SQLite engine
```

---

## Key Design Decisions

### 1. Immutable Compilation

`SqlCompiler` is a pure static class with zero mutable state. Every `compile*` call is side-effect-free and thread-safe. The `QueryBuilder` holds mutable state during the build phase; once a terminal method is called, the state is snapshotted via `SqlCompiler` into an immutable `CompiledQuery`.

### 2. Values Never Interpolated

Every runtime value goes through `ParameterBinder.bind()`, which:

1. Converts the Dart value to its SQLite-compatible form (`TypeConverter`).
2. Appends it to the `_bindings` list.
3. Returns `'?'` — a positional placeholder.

The SQL string contains only structure; all data travels separately. This is identical to how native prepared statements work and eliminates SQL injection by design.

```
"SELECT * FROM `users` WHERE `age` > ?"
                                      ↑ placeholder — not the value
Bindings: [18]
              ↑ value — passed to SQLite's native C API
```

### 3. Identifier Escaping

Table and column names occupy structural positions in the SQL string (not bound as `?`). `Sanitizer.escapeIdentifier()` wraps them in backticks and validates the character set. This guards against identifier-injection attacks like `table'; DROP TABLE users--`.

### 4. Recursive WHERE Compilation

`whereNested()` stores a `List<WhereClause>` as the value of a `WhereType.nested` clause. `SqlCompiler._compileWhereClauses()` recursively calls itself for nested groups, producing parenthesised sub-expressions:

```
WHERE (age < ? OR age > ?) AND is_active = ?
      └─ nested ────────┘     └─ basic ──┘
```

### 5. Two-Phase Query Life-cycle

```
Build phase  →  Terminal phase
─────────────   ───────────────
.select()       .get()
.where()        .first()
.orderBy()      .count()
.limit()        .insert()
…               …
              (calls SqlCompiler, then sqflite)
```

Nothing touches the database until a terminal method is called. This makes it safe to build, clone, and inspect queries without side effects.

### 6. Clone for Chunk Processing

`QueryBuilder._clone()` creates a shallow copy for internal operations like `chunk()`. Each page iteration creates a fresh paginated clone so the original builder's state is never mutated.

---

## File Structure

```
lib/
├── sql_lite_builder.dart       ← public barrel export
└── src/
    ├── builder/
    │   ├── query_builder.dart  ← fluent API (QueryBuilder class)
    │   ├── where_builder.dart  ← WhereClause, WhereType, WhereOp
    │   ├── join_builder.dart   ← JoinClause, JoinType
    │   └── order_builder.dart  ← OrderClause
    ├── compiler/
    │   ├── sql_compiler.dart   ← SqlCompiler (static compilation)
    │   └── parameter_binder.dart ← ParameterBinder
    ├── core/
    │   ├── database_extension.dart ← db.table() extension
    │   ├── exceptions.dart     ← exception hierarchy
    │   └── query_result.dart   ← PaginatedResult, etc.
    ├── schema/
    │   ├── column_definition.dart ← ColumnDefinition builder
    │   ├── table_schema.dart   ← TableSchema abstract base
    │   └── migration_runner.dart  ← MigrationRunner
    └── utils/
        ├── sanitizer.dart      ← identifier escaping
        ├── type_converter.dart ← Dart → SQLite type conversion
        └── logger.dart         ← optional query logging
```

---

## Type Conversion

`TypeConverter.toSqlite()` converts Dart types to SQLite-compatible values:

| Dart type | SQLite value |
|-----------|-------------|
| `bool` | `1` or `0` |
| `DateTime` | ISO-8601 string |
| `null` | `null` |
| `int`, `double`, `String` | Pass-through |
| `List`, `Map` | JSON string |

---

## Security Model

| Threat | Mitigation |
|--------|-----------|
| SQL Injection via values | `ParameterBinder` — values never interpolated |
| SQL Injection via identifiers | `Sanitizer.escapeIdentifier()` — backtick wrapping + allowlist regex |
| Accidental full-table UPDATE/DELETE | `DangerousOperationException` if no WHERE clause |
| Typos in operators | `WhereOp.isValid()` validation in `where()` |
| Column/table name typos | Caught at test time via compile + execute |

---

## Extension Points

### Custom WHERE logic

Use `whereRaw()` for SQLite-specific expressions:

```dart
.whereRaw("strftime('%Y', created_at) = ?", ['2024'])
.whereRaw("json_extract(meta, '$.role') = ?", ['admin'])
```

### Raw SELECT expressions

```dart
.selectRaw('COUNT(*) AS total, MAX(age) AS oldest')
```

### Raw HAVING

```dart
.groupBy('department')
.havingRaw('COUNT(*) >= 5 AND AVG(salary) > 50000')
```
