# API Reference — sql_lite_builder

Complete reference for every public class and method.

---

## `QueryBuilder`

The central class. Created via `db.table('tableName')`.

### Selection

| Method | SQL produced | Notes |
|--------|-------------|-------|
| `select(List<String> columns)` | `SELECT col1, col2 …` | Default: `['*']` |
| `selectDistinct(List<String> columns)` | `SELECT DISTINCT …` | Deduplicates rows |
| `selectRaw(String expression)` | `SELECT <raw>` | ⚠️ Never put user input here |

### Filtering (WHERE)

| Method | SQL produced |
|--------|-------------|
| `where(column, operator, value)` | `AND column op ?` |
| `orWhere(column, operator, value)` | `OR column op ?` |
| `whereIn(column, List values)` | `AND column IN (?, …)` |
| `whereNotIn(column, List values)` | `AND column NOT IN (?, …)` |
| `whereBetween(column, start, end)` | `AND column BETWEEN ? AND ?` |
| `whereNotBetween(column, start, end)` | `AND column NOT BETWEEN ? AND ?` |
| `whereNull(column)` | `AND column IS NULL` |
| `whereNotNull(column)` | `AND column IS NOT NULL` |
| `whereNested(callback)` | `AND (nested conditions)` |
| `orWhereNested(callback)` | `OR (nested conditions)` |
| `whereRaw(sql, [bindings])` | Raw SQL fragment with `?` bindings |
| `orWhereRaw(sql, [bindings])` | OR raw SQL fragment |

**Valid operators** (`WhereOp`):

```
=   !=   <>   >   <   >=   <=   LIKE   NOT LIKE   GLOB
```

### Joining

| Method | SQL produced |
|--------|-------------|
| `join(table, first, op, second)` | `INNER JOIN table ON first op second` |
| `leftJoin(table, first, op, second)` | `LEFT JOIN table ON first op second` |
| `crossJoin(table)` | `CROSS JOIN table` |

### Ordering

| Method | SQL produced |
|--------|-------------|
| `orderBy(column, {descending: false})` | `ORDER BY column ASC/DESC` |
| `orderByDesc(column)` | `ORDER BY column DESC` |
| `inRandomOrder()` | `ORDER BY RANDOM()` |

### Grouping

| Method | SQL produced |
|--------|-------------|
| `groupBy(column)` | `GROUP BY column` |
| `having(expression, operator, value)` | `HAVING expression op value` |
| `havingRaw(expression)` | `HAVING <raw expression>` |

> ⚠️ `having()` / `havingRaw()` must follow `groupBy()` — throws `InvalidQueryStateException` otherwise.

### Pagination

| Method | SQL produced | Notes |
|--------|-------------|-------|
| `limit(count)` | `LIMIT count` | count ≥ 0 |
| `offset(count)` | `OFFSET count` | SQLite auto-adds `LIMIT -1` if no limit |
| `paginate({page, perPage: 15})` | `LIMIT perPage OFFSET (page-1)*perPage` | page ≥ 1 |
| `forPage({page, perPage: 15})` | Same as `paginate` | Alias |

### Read Terminals

| Method | Returns | Description |
|--------|---------|-------------|
| `get()` | `Future<List<Map>>` | All matching rows |
| `getAs<T>(mapper)` | `Future<List<T>>` | Rows mapped through `mapper` |
| `first()` | `Future<Map?>` | First row or `null` (auto `LIMIT 1`) |
| `firstAs<T>(mapper)` | `Future<T?>` | First row mapped or `null` |
| `firstOrFail()` | `Future<Map>` | First row or throws `RecordNotFoundException` |
| `firstOrFailAs<T>(mapper)` | `Future<T>` | First row mapped or throws |
| `value(column)` | `Future<dynamic>` | Single column value from first row |
| `pluck(column)` | `Future<List<dynamic>>` | Column values from all rows |
| `chunk(size, callback)` | `Future<void>` | Process rows in batches |

### Aggregate Terminals

| Method | SQL | Returns |
|--------|-----|---------|
| `count([column='*'])` | `SELECT COUNT(…)` | `Future<int>` |
| `max(column)` | `SELECT MAX(…)` | `Future<num?>` |
| `min(column)` | `SELECT MIN(…)` | `Future<num?>` |
| `avg(column)` | `SELECT AVG(…)` | `Future<num?>` |
| `sum(column)` | `SELECT SUM(…)` | `Future<num?>` |
| `exists()` | `SELECT COUNT(*)` | `Future<bool>` |
| `doesntExist()` | `SELECT COUNT(*)` | `Future<bool>` |

### Write Terminals

| Method | SQL | Returns |
|--------|-----|---------|
| `insert(data)` | `INSERT INTO …` | `Future<int>` (new row id) |
| `insertMany(rows)` | Batched inserts | `Future<void>` |
| `insertOrIgnore(data)` | `INSERT OR IGNORE` | `Future<int>` |
| `upsert(data)` | `INSERT OR REPLACE` | `Future<int>` |
| `update(data)` | `UPDATE … SET …` | `Future<int>` (rows affected) |
| `updateAll(data)` | `UPDATE … SET …` (no WHERE) | `Future<int>` |
| `increment(column, {by: 1, extra})` | `col = col + by` | `Future<int>` |
| `decrement(column, {by: 1, extra})` | `col = col - by` | `Future<int>` |
| `delete()` | `DELETE FROM …` | `Future<int>` (rows deleted) |
| `truncate()` | `DELETE FROM …` (no WHERE) | `Future<int>` |

> ⚠️ `update()` and `delete()` require at least one `where()` clause. Use `updateAll()`/`truncate()` for intentional full-table operations.

### Debug

| Method | Returns |
|--------|---------|
| `toSql()` | `String` — the SQL string with `?` placeholders |
| `toSqlWithBindings()` | `String` — SQL + formatted bindings list |

---

## `WhereOp`

Compile-time constants for WHERE operators.

```dart
WhereOp.eq      // '='
WhereOp.ne      // '!='
WhereOp.neAlt   // '<>'
WhereOp.gt      // '>'
WhereOp.lt      // '<'
WhereOp.gte     // '>='
WhereOp.lte     // '<='
WhereOp.like    // 'LIKE'
WhereOp.notLike // 'NOT LIKE'
WhereOp.glob    // 'GLOB'
```

---

## `DatabaseExtension`

The `db.table(name)` shortcut comes from this extension on `DatabaseExecutor`.

```dart
extension DatabaseExtension on DatabaseExecutor {
  QueryBuilder table(String tableName);
  // Also exposes: db.migrations (MigrationRunner)
  // And: db.setForeignKeys(enabled: bool)
}
```

---

## `TableSchema`

Abstract base for type-safe table definitions.

```dart
class UsersTable extends TableSchema {
  @override
  String get name => 'users';

  @override
  List<ColumnDefinition> get columns => [
    ColumnDefinition.integer('id').primaryKey().autoIncrement(),
    ColumnDefinition.text('name').notNull(),
    ColumnDefinition.text('email').unique(),
    ColumnDefinition.boolean('is_active').withDefault(true),
    ColumnDefinition.dateTime('created_at').defaultNow(),
  ];
}

// Generate CREATE TABLE SQL:
final ddl = UsersTable().allCreateStatements();
```

### `ColumnDefinition` Factory Methods

| Factory | SQLite type |
|---------|------------|
| `.integer(name)` | `INTEGER` |
| `.text(name)` | `TEXT` |
| `.real(name)` | `REAL` |
| `.boolean(name)` | `INTEGER` (0/1) |
| `.dateTime(name)` | `TEXT` (ISO-8601) |
| `.blob(name)` | `BLOB` |

### `ColumnDefinition` Modifiers

`.primaryKey()` · `.autoIncrement()` · `.notNull()` · `.unique()` · `.withDefault(value)` · `.defaultNow()` · `.references(table, column)` · `.onDeleteCascade()`

---

## `MigrationRunner`

Tracks and runs versioned schema migrations.

```dart
db.migrations.runAll(migrations);  // run pending
db.migrations.isApplied(version);  // check status
db.migrations.rollbackLast();      // undo last migration
```

---

## Exceptions

| Class | Thrown when |
|-------|------------|
| `SqlBuilderException` | Base class — catch-all |
| `RecordNotFoundException` | `firstOrFail()` finds nothing |
| `DangerousOperationException` | `update()` / `delete()` without WHERE |
| `InvalidOperatorException` | Unknown operator string in `where()` |
| `InvalidQueryStateException` | `having()` without `groupBy()`, etc. |
| `MigrationException` | Invalid migration configuration |
| `SchemaValidationException` | Schema validation failure (debug mode) |

---

## `SqlCompiler`

Internal static class — not intended for direct use.
Transforms a `QueryBuilder` state into a `CompiledQuery(sql, bindings)`.

| Method | Purpose |
|--------|---------|
| `compileSelect(builder)` | SELECT |
| `compileAggregate(builder, fn, col)` | COUNT / MAX / MIN / AVG / SUM |
| `compileInsert(table, data, …)` | INSERT |
| `compileUpdate(table, data, where)` | UPDATE |
| `compileDelete(table, where)` | DELETE |

---

## `Sanitizer`

Internal identifier safety — escapes table/column names in backticks.

```dart
Sanitizer.escapeIdentifier('users')      // → '`users`'
Sanitizer.escapeIdentifier('users.id')   // → 'users.`id`'
Sanitizer.assertValidTableName('users'); // throws on bad name
Sanitizer.isValid('users')               // → true
```
