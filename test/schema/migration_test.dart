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
    db = await openDatabase(inMemoryDatabasePath);
  });

  tearDown(() async => db.close());

  // ══════════════════════════════════════════════════════════════════════════
  // ColumnDefinition
  // ══════════════════════════════════════════════════════════════════════════

  group('ColumnDefinition — SQL generation', () {
    test('integer primary key autoincrement', () {
      final sql = ColumnDefinition.integer('id')
          .primaryKey()
          .autoIncrement()
          .toSql();
      expect(sql, equals('`id` INTEGER PRIMARY KEY AUTOINCREMENT'));
    });

    test('text not null unique', () {
      expect(
        ColumnDefinition.text('email').notNull().unique().toSql(),
        equals('`email` TEXT NOT NULL UNIQUE'),
      );
    });

    test('boolean with default true', () {
      expect(
        ColumnDefinition.boolean('is_active').notNull().withDefault(true).toSql(),
        equals('`is_active` INTEGER NOT NULL DEFAULT 1'),
      );
    });

    test('boolean with default false', () {
      expect(
        ColumnDefinition.boolean('flag').withDefault(false).toSql(),
        contains('DEFAULT 0'),
      );
    });

    test('dateTime defaultNow', () {
      expect(
        ColumnDefinition.dateTime('created_at').defaultNow().toSql(),
        contains("DEFAULT (datetime('now'))"),
      );
    });

    test('text with string default', () {
      expect(
        ColumnDefinition.text('status').withDefault('pending').toSql(),
        contains("DEFAULT 'pending'"),
      );
    });

    test('integer with default 0', () {
      expect(
        ColumnDefinition.integer('count').withDefault(0).toSql(),
        contains('DEFAULT 0'),
      );
    });

    test('nullable column has no NOT NULL', () {
      final sql = ColumnDefinition.text('phone').nullable().toSql();
      expect(sql, isNot(contains('NOT NULL')));
    });

    test('references generates FOREIGN KEY', () {
      final sql = ColumnDefinition.integer('user_id')
          .notNull()
          .references('users', 'id', onDelete: 'CASCADE')
          .toSql();
      expect(sql, contains('REFERENCES `users`(`id`)'));
      expect(sql, contains('ON DELETE CASCADE'));
    });

    test('check constraint', () {
      final sql = ColumnDefinition.integer('age').check('age >= 0').toSql();
      expect(sql, contains('CHECK (age >= 0)'));
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // TableSchema
  // ══════════════════════════════════════════════════════════════════════════

  group('TableSchema — SQL generation', () {
    final schema = _TestUsersTable();

    test('toCreateSql includes IF NOT EXISTS by default', () {
      expect(schema.toCreateSql(), contains('IF NOT EXISTS'));
    });

    test('toCreateSql includes table name', () {
      expect(schema.toCreateSql(), contains('`test_users`'));
    });

    test('toCreateSql includes all columns', () {
      final sql = schema.toCreateSql();
      expect(sql, contains('`id` INTEGER PRIMARY KEY AUTOINCREMENT'));
      expect(sql, contains('`email` TEXT NOT NULL UNIQUE'));
    });

    test('toDropSql generates DROP TABLE', () {
      expect(schema.toDropSql(), equals('DROP TABLE IF EXISTS `test_users`'));
    });

    test('hasColumn returns correct results', () {
      expect(schema.hasColumn('id'), isTrue);
      expect(schema.hasColumn('non_existent'), isFalse);
    });

    test('primaryKeyColumn returns the PK', () {
      expect(schema.primaryKeyColumn?.name, equals('id'));
    });

    test('index toSql generates CREATE INDEX', () {
      final idx = IndexDefinition.on('test_users', ['email']);
      expect(idx.toSql(),
          contains('CREATE INDEX IF NOT EXISTS `idx_test_users_email`'));
    });

    test('unique index generates UNIQUE', () {
      final idx = IndexDefinition.unique('test_users', ['email', 'name']);
      expect(idx.toSql(), contains('CREATE UNIQUE INDEX'));
    });

    test('schema can be executed against real database', () async {
      await db.execute(schema.toCreateSql());
      expect(await db.tableExists('test_users'), isTrue);
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // MigrationRunner
  // ══════════════════════════════════════════════════════════════════════════

  group('MigrationRunner', () {
    test('runs pending migrations in order', () async {
      final log = <int>[];

      await db.migrations.runAll([
        Migration(
          version: 1,
          description: 'First',
          up: (db) async => log.add(1),
        ),
        Migration(
          version: 2,
          description: 'Second',
          up: (db) async => log.add(2),
        ),
        Migration(
          version: 3,
          description: 'Third',
          up: (db) async => log.add(3),
        ),
      ]);

      expect(log, equals([1, 2, 3]));
    });

    test('skips already-applied migrations', () async {
      final migrations = [
        Migration(version: 1, up: (db) async {}),
        Migration(version: 2, up: (db) async {}),
      ];

      await db.migrations.runAll(migrations);
      final log2 = <int>[];
      await db.migrations.runAll([
        ...migrations,
        Migration(version: 3, up: (db) async => log2.add(3)),
      ]);

      expect(log2, equals([3]));
    });

    test('isApplied returns true after migration runs', () async {
      await db.migrations.runAll([
        Migration(version: 1, up: (db) async {}),
      ]);
      expect(await db.migrations.isApplied(1), isTrue);
      expect(await db.migrations.isApplied(2), isFalse);
    });

    test('duplicate versions throw MigrationException', () async {
      expect(
        () => db.migrations.runAll([
          Migration(version: 1, up: (db) async {}),
          Migration(version: 1, up: (db) async {}), // duplicate!
        ]),
        throwsA(isA<MigrationException>()),
      );
    });

    test('version < 1 throws MigrationException', () async {
      expect(
        () => db.migrations.runAll([
          Migration(version: 0, up: (db) async {}),
        ]),
        throwsA(isA<MigrationException>()),
      );
    });

    test('actually creates table when migration runs', () async {
      await db.migrations.runAll([
        Migration(
          version: 1,
          description: 'Create products table',
          up: (db) => db.execute(
            'CREATE TABLE IF NOT EXISTS products '
            '(id INTEGER PRIMARY KEY, name TEXT)',
          ),
        ),
      ]);
      expect(await db.tableExists('products'), isTrue);
    });

    test('rollbackLast removes the meta record', () async {
      await db.migrations.runAll([
        Migration(version: 1, up: (db) async {}),
        Migration(version: 2, up: (db) async {}),
      ]);

      await db.migrations.rollbackLast();
      expect(await db.migrations.isApplied(2), isFalse);
      expect(await db.migrations.isApplied(1), isTrue);
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // TypeConverter
  // ══════════════════════════════════════════════════════════════════════════

  group('TypeConverter', () {
    test('toSqlite converts bool true to 1', () {
      expect(TypeConverter.toSqlite(true), equals(1));
    });

    test('toSqlite converts bool false to 0', () {
      expect(TypeConverter.toSqlite(false), equals(0));
    });

    test('toSqlite converts DateTime to ISO string', () {
      final dt = DateTime.utc(2024, 6, 15, 12, 0, 0);
      expect(TypeConverter.toSqlite(dt), equals('2024-06-15T12:00:00.000Z'));
    });

    test('toSqlite passes null through', () {
      expect(TypeConverter.toSqlite(null), isNull);
    });

    test('toSqlite passes int through', () {
      expect(TypeConverter.toSqlite(42), equals(42));
    });

    test('toBool converts 1 to true', () {
      expect(TypeConverter.toBool(1), isTrue);
    });

    test('toBool converts 0 to false', () {
      expect(TypeConverter.toBool(0), isFalse);
    });

    test('toBool converts null to null', () {
      expect(TypeConverter.toBool(null), isNull);
    });

    test('toDateTime parses ISO string', () {
      final dt = TypeConverter.toDateTime('2024-06-15T12:00:00.000Z');
      expect(dt?.year, equals(2024));
      expect(dt?.month, equals(6));
    });

    test('toEnum returns correct enum value', () {
      final role = TypeConverter.toEnum('admin', _Role.values);
      expect(role, equals(_Role.admin));
    });

    test('toEnum returns null for null input', () {
      expect(TypeConverter.toEnum(null, _Role.values), isNull);
    });
  });
}

// ─── Test helpers ────────────────────────────────────────────────────────────

class _TestUsersTable extends TableSchema {
  @override
  String get name => 'test_users';

  @override
  List<ColumnDefinition> get columns => [
        ColumnDefinition.integer('id').primaryKey().autoIncrement(),
        ColumnDefinition.text('name').notNull(),
        ColumnDefinition.text('email').notNull().unique(),
        ColumnDefinition.boolean('is_active').notNull().withDefault(true),
        ColumnDefinition.dateTime('created_at').defaultNow(),
      ];

  @override
  List<IndexDefinition> get indexes => [
        IndexDefinition.on(name, ['email']),
      ];
}

enum _Role { admin, moderator, user }
