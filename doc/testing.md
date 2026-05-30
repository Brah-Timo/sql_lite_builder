# Testing — sql_lite_builder

How to test code that uses sql_lite_builder.

---

## Overview

sql_lite_builder is designed for testability. Because it targets `sqflite`, which has an FFI variant (`sqflite_common_ffi`), you can run real queries against an in-memory SQLite database in any Dart or Flutter test — no mocking required.

---

## Setup

### Dependencies

```yaml
# pubspec.yaml
dev_dependencies:
  flutter_test:
    sdk: flutter
  sqflite_common_ffi: ^2.3.3+1
  mocktail: ^1.0.4   # optional — for pure unit tests
```

### One-time Initialisation

```dart
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  // ...
}
```

---

## Integration Tests (Recommended)

The fastest way to test database logic is with an in-memory database per test:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sql_lite_builder/sql_lite_builder.dart';

void main() {
  late Database db;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = await openDatabase(
      inMemoryDatabasePath,
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE users (
            id        INTEGER PRIMARY KEY AUTOINCREMENT,
            name      TEXT NOT NULL,
            email     TEXT UNIQUE,
            is_active INTEGER DEFAULT 1
          )
        ''');
        // Seed test data
        await db.execute(
          "INSERT INTO users (name, email) VALUES "
          "('Alice', 'alice@t.com'), "
          "('Bob', 'bob@t.com')",
        );
      },
    );
  });

  tearDown(() async => db.close());

  test('finds user by email', () async {
    final user = await db.table('users')
        .where('email', WhereOp.eq, 'alice@t.com')
        .first();
    expect(user, isNotNull);
    expect(user!['name'], equals('Alice'));
  });

  test('counts active users', () async {
    final n = await db.table('users')
        .where('is_active', WhereOp.eq, true)
        .count();
    expect(n, equals(2));
  });
}
```

Each `setUp` / `tearDown` pair gives you a fresh, isolated in-memory database for every test — no shared state between tests.

---

## SQL Generation Tests (Unit Tests)

For pure builder logic you can test without a real database using `toSql()` / `toSqlWithBindings()`. These don't execute any query:

```dart
test('SELECT with WHERE IN generates correct SQL', () {
  // Note: db must exist to construct QueryBuilder, but no query is executed
  final q = db.table('users').whereIn('role', ['admin', 'mod']);
  expect(q.toSql(), contains('IN (?, ?)'));
  expect(q.toSqlWithBindings(), contains("['admin', 'mod']"));
});

test('paginate generates correct LIMIT and OFFSET', () {
  final sql = db.table('users').paginate(page: 3, perPage: 10).toSql();
  expect(sql, contains('LIMIT 10'));
  expect(sql, contains('OFFSET 20'));
});
```

---

## Testing Error Cases

```dart
test('update() without WHERE throws DangerousOperationException', () async {
  expect(
    () async => db.table('users').update({'name': 'Eve'}),
    throwsA(isA<DangerousOperationException>()),
  );
});

test('firstOrFail() throws RecordNotFoundException when not found', () async {
  expect(
    () async => db.table('users')
        .where('email', WhereOp.eq, 'nobody@nowhere.com')
        .firstOrFail(),
    throwsA(isA<RecordNotFoundException>()),
  );
});
```

---

## Testing Migrations

```dart
test('all migrations apply without error', () async {
  final db = await openDatabase(
    inMemoryDatabasePath,
    version: 1,
    onCreate: (db, _) async {},
  );

  await db.migrations.runAll(appMigrations);

  for (final m in appMigrations) {
    expect(
      await db.migrations.isApplied(m.version),
      isTrue,
      reason: 'Migration v${m.version} should be applied',
    );
  }

  await db.close();
});

test('rollbackLast removes most recent migration record', () async {
  final db = await openDatabase(inMemoryDatabasePath, version: 1,
      onCreate: (db, _) async {});
  await db.migrations.runAll(appMigrations);
  await db.migrations.rollbackLast();

  expect(
    await db.migrations.isApplied(appMigrations.last.version),
    isFalse,
  );
  await db.close();
});
```

---

## Testing Transactions

```dart
test('transaction rolls back on error', () async {
  int initialCount = await db.table('users').count();

  try {
    await (db as Database).transaction((txn) async {
      await txn.table('users').insert({'name': 'Temp', 'email': 'temp@t.com'});
      throw Exception('rollback!');
    });
  } catch (_) {}

  final countAfter = await db.table('users').count();
  expect(countAfter, equals(initialCount)); // insert was rolled back
});
```

---

## Structuring Test Files

Recommended structure:

```
test/
├── builder/
│   ├── where_builder_test.dart   ← SQL generation tests (no DB calls)
│   ├── query_builder_test.dart   ← read/write/pagination tests
│   └── insert_update_delete_test.dart
├── schema/
│   └── migration_test.dart
└── integration/
    └── full_flow_test.dart       ← end-to-end with schema + data
```

---

## Tips

- **One `setUp` per test** — never share a database between tests; state bleeds.
- **Use `inMemoryDatabasePath`** — much faster than disk, isolated per `openDatabase` call.
- **Test SQL generation separately** from execution — fast, no I/O, great for CI.
- **Test error paths** — `DangerousOperationException`, `RecordNotFoundException`, `InvalidOperatorException` all have distinct types for precise assertions.
- **Seed minimal data** — each test should insert only what it needs; avoid large shared fixtures.
