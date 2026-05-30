# Migrations — sql_lite_builder

A complete guide to versioned schema migrations.

---

## What Are Migrations?

Migrations are versioned, ordered database schema changes. Each migration has:

- A **version number** (integer, monotonically increasing)
- A **description** (human-readable label)
- An **`up` callback** that applies the change

The `MigrationRunner` tracks which migrations have already been applied (in a `_migrations` meta-table) and skips those on subsequent runs. This makes it safe to call `runAll()` on every app start.

---

## Defining Migrations

```dart
import 'package:sql_lite_builder/sql_lite_builder.dart';

final List<Migration> appMigrations = [
  Migration(
    version: 1,
    description: 'Create users table',
    up: (db) async {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS users (
          id         INTEGER PRIMARY KEY AUTOINCREMENT,
          name       TEXT    NOT NULL,
          email      TEXT    UNIQUE,
          is_active  INTEGER NOT NULL DEFAULT 1,
          created_at TEXT    NOT NULL DEFAULT (datetime('now'))
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_users_email ON users(email)',
      );
    },
  ),

  Migration(
    version: 2,
    description: 'Add profile_picture to users',
    up: (db) async {
      await db.execute(
        'ALTER TABLE users ADD COLUMN profile_picture TEXT',
      );
    },
  ),

  Migration(
    version: 3,
    description: 'Create posts table',
    up: (db) async {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS posts (
          id         INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
          title      TEXT    NOT NULL,
          body       TEXT,
          published  INTEGER NOT NULL DEFAULT 0,
          views      INTEGER NOT NULL DEFAULT 0,
          created_at TEXT    NOT NULL DEFAULT (datetime('now'))
        )
      ''');
    },
  ),
];
```

> **Rule:** Never edit an existing migration after it has been deployed. Add a new migration instead.

---

## Running Migrations

### Automatic (recommended)

Call `runAll()` in your database open callback:

```dart
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:sql_lite_builder/sql_lite_builder.dart';
import 'migrations.dart';

Future<Database> openAppDatabase() async {
  final path = join(await getDatabasesPath(), 'app.db');

  return openDatabase(
    path,
    // Set version to the highest migration version
    version: appMigrations.last.version,
    onCreate: (db, _) async {
      // Fresh install — run every migration
      await db.migrations.runAll(appMigrations);
    },
    onUpgrade: (db, oldVersion, newVersion) async {
      // App update — run only new migrations
      await db.migrations.runAll(appMigrations);
    },
  );
}
```

### Manual

```dart
final runner = db.migrations;

// Run all pending migrations
await runner.runAll(appMigrations);

// Check if a specific version was applied
final applied = await runner.isApplied(2);

// Roll back the most recently applied migration
await runner.rollbackLast();
```

---

## Using `TableSchema`

For type-safe DDL generation, define your table as a `TableSchema`:

```dart
class UsersTable extends TableSchema {
  @override
  String get name => 'users';

  @override
  List<ColumnDefinition> get columns => [
    ColumnDefinition.integer('id')
        .primaryKey()
        .autoIncrement(),
    ColumnDefinition.text('name')
        .notNull(),
    ColumnDefinition.text('email')
        .notNull()
        .unique(),
    ColumnDefinition.boolean('is_active')
        .notNull()
        .withDefault(true),
    ColumnDefinition.dateTime('created_at')
        .notNull()
        .defaultNow(),
  ];
}
```

Then use it in a migration:

```dart
Migration(
  version: 1,
  description: 'Create users table',
  up: (db) async {
    for (final sql in UsersTable().allCreateStatements()) {
      await db.execute(sql);
    }
  },
),
```

`allCreateStatements()` returns the `CREATE TABLE` statement plus any index statements derived from `.unique()` columns.

---

## Migration Meta-Table

`MigrationRunner` creates a `_migrations` table on first use:

```sql
CREATE TABLE IF NOT EXISTS _migrations (
  version     INTEGER PRIMARY KEY,
  description TEXT,
  applied_at  TEXT NOT NULL
)
```

You can inspect it directly:

```sql
SELECT * FROM _migrations ORDER BY version;
```

---

## Rollback

`rollbackLast()` removes the most recent entry from `_migrations`. It does **not** reverse the structural change (SQLite does not support `ALTER TABLE DROP COLUMN` in older versions). Use it during development to re-run a migration after editing it:

```dart
// In a test or dev helper:
await db.migrations.rollbackLast();
await db.migrations.runAll(appMigrations); // re-runs the last one
```

---

## Best Practices

### ✅ Do

- Keep migrations **small and focused** — one concern per migration.
- Use `IF NOT EXISTS` / `IF EXISTS` in DDL to make migrations idempotent.
- Increment version numbers sequentially: 1, 2, 3 …
- Test every migration in isolation with an in-memory database.

### ❌ Don't

- Edit a migration that has already been deployed to production.
- Use version numbers that skip values (e.g., 1, 3 — skip 2).
- Perform data migrations in the same migration as structural changes (harder to roll back and test).

---

## Testing Migrations

```dart
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';
import 'package:sql_lite_builder/sql_lite_builder.dart';
import '../lib/migrations.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('all migrations run without error', () async {
    final db = await openDatabase(
      inMemoryDatabasePath,
      version: 1,
      onCreate: (db, _) async {},
    );
    await db.migrations.runAll(appMigrations);

    // Check that each version was applied
    for (final m in appMigrations) {
      expect(await db.migrations.isApplied(m.version), isTrue);
    }

    await db.close();
  });
}
```
