import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sql_lite_builder/sql_lite_builder.dart';

// ─── Table Schemas ────────────────────────────────────────────────────────────

/// Schema definition for the `users` table.
class UsersTable extends TableSchema {
  const UsersTable();

  @override
  String get name => 'users';

  @override
  List<ColumnDefinition> get columns => [
        ColumnDefinition.integer('id').primaryKey().autoIncrement(),
        ColumnDefinition.text('name').notNull(),
        ColumnDefinition.text('email').notNull().unique(),
        ColumnDefinition.integer('age').notNull(),
        ColumnDefinition.boolean('is_active').notNull().withDefault(true),
        ColumnDefinition.dateTime('created_at').defaultNow(),
      ];

  @override
  List<IndexDefinition> get indexes => [
        IndexDefinition.on(name, ['email']),
        IndexDefinition.on(name, ['created_at']),
      ];
}

/// Schema definition for the `posts` table.
class PostsTable extends TableSchema {
  const PostsTable();

  @override
  String get name => 'posts';

  @override
  List<ColumnDefinition> get columns => [
        ColumnDefinition.integer('id').primaryKey().autoIncrement(),
        ColumnDefinition.integer('user_id')
            .notNull()
            .references('users', 'id', onDelete: 'CASCADE'),
        ColumnDefinition.text('title').notNull(),
        ColumnDefinition.text('content').nullable(),
        ColumnDefinition.integer('views').notNull().withDefault(0),
        ColumnDefinition.boolean('published').notNull().withDefault(false),
        ColumnDefinition.dateTime('created_at').defaultNow(),
      ];

  @override
  List<IndexDefinition> get indexes => [
        IndexDefinition.on(name, ['user_id']),
        IndexDefinition.on(name, ['published']),
      ];
}

// ─── Migration List ───────────────────────────────────────────────────────────

/// All application migrations in order.
///
/// Never delete or reorder existing migrations — only append new ones.
final List<Migration> appMigrations = [
  Migration(
    version: 1,
    description: 'Create users table',
    up: (db) async {
      for (final sql in const UsersTable().allCreateStatements()) {
        await db.execute(sql);
      }
    },
    down: (db) async {
      await db.execute(const UsersTable().toDropSql());
    },
  ),
  Migration(
    version: 2,
    description: 'Create posts table',
    up: (db) async {
      for (final sql in const PostsTable().allCreateStatements()) {
        await db.execute(sql);
      }
    },
    down: (db) async {
      await db.execute(const PostsTable().toDropSql());
    },
  ),
  Migration(
    version: 3,
    description: 'Add phone column to users',
    up: (db) async {
      await db.execute('ALTER TABLE users ADD COLUMN phone TEXT');
    },
  ),
];

// ─── Database Factory ─────────────────────────────────────────────────────────

/// Opens (or creates) the application database and runs all pending migrations.
Future<Database> openAppDatabase({String? name}) async {
  final dbPath = await getDatabasesPath();
  final path = join(dbPath, name ?? 'app.db');

  // Configure logging (disable in production)
  SqlLiteBuilderConfig.configure(
    logging: true,
    showBindings: true,
    showDuration: true,
  );

  final db = await openDatabase(
    path,
    // sqflite version is used for native onUpgrade — we manage our own
    // migration history inside MigrationRunner, so version stays at 1.
    version: 1,
    onCreate: (db, _) async {
      await db.migrations.runAll(appMigrations);
      await db.setForeignKeys(enabled: true);
    },
    onOpen: (db) async {
      // Run any pending migrations each time the db is opened.
      // MigrationRunner skips already-applied versions automatically.
      await db.migrations.runAll(appMigrations);
      await db.setForeignKeys(enabled: true);
    },
  );

  return db;
}

/// Opens an in-memory database for tests / previews.
Future<Database> openInMemoryDatabase() async {
  final db = await openDatabase(
    inMemoryDatabasePath,
    version: 1,
    onCreate: (db, _) async {
      await db.migrations.runAll(appMigrations);
      await db.setForeignKeys(enabled: true);
    },
  );
  return db;
}
