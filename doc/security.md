# Security — sql_lite_builder

How sql_lite_builder protects against SQL Injection and other database threats.

---

## The Problem: SQL Injection

SQL Injection is the #1 database vulnerability. It occurs when user-supplied data is concatenated directly into a SQL string:

```dart
// ❌ DANGEROUS — if userId = "1 OR 1=1" all rows are returned
final rows = await db.rawQuery(
  "SELECT * FROM users WHERE id = $userId",
);

// ❌ DANGEROUS — if name contains ' OR '1'='1', attacker bypasses login
final rows = await db.rawQuery(
  "SELECT * FROM users WHERE name = '$name' AND active = 1",
);
```

---

## How sql_lite_builder Eliminates the Risk

### 1. Values are Always Bound as Parameters

Every value you pass to the builder goes through `ParameterBinder.bind()`, which:

1. Converts the value to its SQLite-compatible form (`TypeConverter`).
2. Appends it to a separate `List<dynamic> bindings`.
3. Returns the literal string `'?'` to embed in the SQL.

The resulting call to `sqflite` is always:

```dart
db.rawQuery(sql, bindings)
// e.g.:
// sql = "SELECT * FROM `users` WHERE `name` = ? AND `active` = ?"
// bindings = ["o'hara", 1]
```

SQLite receives the query via its native C prepared-statement API. The bindings are transmitted separately and are **never interpreted as SQL** — no matter what they contain.

```dart
// ✅ SAFE — "o'hara" is a binding, not SQL
final rows = await db.table('users')
    .where('name', WhereOp.eq, "o'hara")
    .where('active', WhereOp.eq, true)
    .get();
```

### 2. Identifier Escaping

Table and column names cannot be bound as `?` parameters (SQLite doesn't support that). Instead, `Sanitizer.escapeIdentifier()` wraps them in backticks and validates the character set:

```dart
// Allowed: letters, digits, underscores, hyphens
Sanitizer.escapeIdentifier('users')     // → '`users`'
Sanitizer.escapeIdentifier('user-id')   // → '`user-id`'

// ❌ Throws SqlBuilderException
Sanitizer.escapeIdentifier("users; DROP TABLE users--")
```

The validation regex is `^[a-zA-Z_][a-zA-Z0-9_\-]*$`. Any identifier that doesn't match throws a `SqlBuilderException` before the SQL is even constructed.

### 3. Operator Allow-list

The `where()` method validates operators against `WhereOp.all`:

```dart
// ❌ Throws InvalidOperatorException — not an allowed operator
.where('age', 'UNION SELECT * FROM passwords--', 18)
```

Only the operators in `WhereOp.all` are accepted: `=`, `!=`, `<>`, `>`, `<`, `>=`, `<=`, `LIKE`, `NOT LIKE`, `GLOB`.

### 4. Dangerous-Operation Guards

`update()` and `delete()` require at least one `where()` clause. Attempting a full-table update/delete throws `DangerousOperationException`:

```dart
// ❌ Throws DangerousOperationException
await db.table('users').delete();

// ✅ Explicit intent required
await db.table('users').truncate();
```

---

## Safe Usage of Raw Escapes

Sometimes you need raw SQL fragments (complex expressions, SQLite functions). Use these only with **hard-coded** strings:

```dart
// ✅ SAFE — expression is a string literal, not user input
.selectRaw('COUNT(*) AS total, MAX(age) AS oldest')

// ✅ SAFE — expression is a string literal; user value is bound
.whereRaw("strftime('%Y', created_at) = ?", [userYear])

// ❌ UNSAFE — never put user input in the raw expression
.whereRaw("name = '$userName'") // SQL injection!
```

**Rule:** `selectRaw()`, `whereRaw()`, `havingRaw()`, `orderByRaw()` accept only hard-coded SQL fragments. User data must always go in the `bindings` list or via the typed builder methods.

---

## Summary: What Is and Isn't Safe

| Input path | Injection safe? | Notes |
|------------|----------------|-------|
| `where('col', op, value)` | ✅ Yes | `value` is a `?` binding |
| `whereIn('col', [v1, v2])` | ✅ Yes | Each item is a `?` binding |
| `insert({'col': value})` | ✅ Yes | All values are `?` bindings |
| `update({'col': value})` | ✅ Yes | All values are `?` bindings |
| `selectRaw(expr)` | ⚠️ Only if `expr` is a literal | Never put user input here |
| `whereRaw(sql, bindings)` | ⚠️ `sql` must be literal; `bindings` is safe | Put user data in `bindings` |
| `db.table(name)` | ✅ Yes | `name` is backtick-escaped |
| `select(['col'])` | ✅ Yes | Column names are backtick-escaped |

---

## Testing Your Queries

Use `toSql()` and `toSqlWithBindings()` to inspect the compiled output:

```dart
final q = db.table('users')
    .where('name', WhereOp.eq, "o'hara")
    .whereIn('role', ['admin', 'user']);

print(q.toSql());
// SELECT * FROM `users` WHERE `name` = ? AND `role` IN (?, ?)

print(q.toSqlWithBindings());
// SELECT * FROM `users` WHERE `name` = ? AND `role` IN (?, ?) | bindings: ['o'hara', 'admin', 'user']
```

Notice the SQL contains only `?` — never the actual value. The bindings are listed separately and will never be interpreted as SQL by SQLite.
