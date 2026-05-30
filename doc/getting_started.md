# Getting Started with sql_lite_builder

## Prerequisites

- Flutter ≥ 3.10
- Dart ≥ 3.0
- sqflite ≥ 2.3.3

## Installation

```yaml
# pubspec.yaml
dependencies:
  sql_lite_builder: ^1.0.0
  sqflite: ^2.3.3+1
  path: ^1.9.0
```

```bash
flutter pub get
```

## Basic Setup

### Step 1 — Define your schema

```dart
// lib/database/schemas.dart
import 'package:sql_lite_builder/sql_lite_builder.dart';

class UsersTable extends TableSchema {
  @override
  String get name => 'users';

  @override
  List<ColumnDefinition> get columns => [
    ColumnDefinition.integer('id').primaryKey().autoIncrement(),
    ColumnDefinition.text('name').notNull(),
    ColumnDefinition.text('email').notNull().unique(),
    ColumnDefinition.boolean('is_active').notNull().withDefault(true),
    ColumnDefinition.dateTime('created_at').defaultNow(),
  ];
}
```

### Step 2 — Define migrations

```dart
// lib/database/migrations.dart
import 'package:sql_lite_builder/sql_lite_builder.dart';
import 'schemas.dart';

final List<Migration> appMigrations = [
  Migration(
    version: 1,
    description: 'Create users table',
    up: (db) async {
      for (final sql in UsersTable().allCreateStatements()) {
        await db.execute(sql);
      }
    },
  ),
];
```

### Step 3 — Open the database

```dart
// lib/database/database.dart
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:sql_lite_builder/sql_lite_builder.dart';
import 'migrations.dart';

Database? _db;

Future<Database> getDatabase() async {
  if (_db != null) return _db!;

  final path = join(await getDatabasesPath(), 'app.db');
  _db = await openDatabase(
    path,
    version: 1,
    onCreate: (db, _) async {
      await db.migrations.runAll(appMigrations);
      await db.setForeignKeys(enabled: true);
    },
    onOpen: (db) async {
      await db.migrations.runAll(appMigrations);
      await db.setForeignKeys(enabled: true);
    },
  );
  return _db!;
}
```

### Step 4 — Use the builder

```dart
final db = await getDatabase();

// Create
final id = await db.table('users').insert({
  'name': 'Ahmed',
  'email': 'ahmed@example.com',
});

// Read
final users = await db.table('users')
  .where('is_active', WhereOp.eq, true)
  .orderBy('name')
  .get();

// Update
await db.table('users')
  .where('id', WhereOp.eq, id)
  .update({'name': 'Ahmed Ali'});

// Delete
await db.table('users')
  .where('id', WhereOp.eq, id)
  .delete();
```

## Configuring Logging

```dart
// In main():
void main() {
  SqlLiteBuilderConfig.configure(
    logging: true,         // show queries in debug mode
    showBindings: true,    // show parameter values
    showDuration: true,    // show execution time
  );
  runApp(const MyApp());
}
```

## Next Steps

- See [api_reference.md](api_reference.md) for the full API
- See [recipes/](recipes/) for common patterns
