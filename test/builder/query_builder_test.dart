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
    db = await openDatabase(inMemoryDatabasePath, version: 1,
        onCreate: (db, _) async {
      await db.execute('''
        CREATE TABLE users (
          id        INTEGER PRIMARY KEY AUTOINCREMENT,
          name      TEXT    NOT NULL,
          email     TEXT    UNIQUE,
          age       INTEGER DEFAULT 18,
          role      TEXT    DEFAULT 'user',
          is_active INTEGER DEFAULT 1,
          score     REAL    DEFAULT 0.0
        )
      ''');
      // Seed data
      await db.execute("INSERT INTO users (name,email,age,role,score,is_active) VALUES "
          "('Ahmed','ahmed@t.com',25,'admin',90.5,1),"
          "('Sara','sara@t.com',16,'user',75.0,1),"
          "('Omar','omar@t.com',40,'user',60.0,1),"
          "('Layla','layla@t.com',30,'moderator',85.0,0),"
          "('Zaid','zaid@t.com',22,'user',55.0,1)");
    });
  });

  tearDown(() async => db.close());

  // ══════════════════════════════════════════════════════════════════════════
  // READ — get / first / value / pluck
  // ══════════════════════════════════════════════════════════════════════════

  group('get()', () {
    test('returns all rows when no condition', () async {
      final rows = await db.table('users').get();
      expect(rows.length, equals(5));
    });

    test('filters with single WHERE', () async {
      final rows =
          await db.table('users').where('age', WhereOp.gte, 18).get();
      expect(rows.length, equals(4)); // Sara (16) excluded
    });

    test('filters with multiple WHERE (AND)', () async {
      final rows = await db.table('users')
          .where('age', WhereOp.gte, 18)
          .where('is_active', WhereOp.eq, true)
          .get();
      expect(rows.length, equals(3)); // Omar, Ahmed, Zaid
    });

    test('filters with OR WHERE', () async {
      final rows = await db.table('users')
          .where('role', WhereOp.eq, 'admin')
          .orWhere('role', WhereOp.eq, 'moderator')
          .get();
      expect(rows.length, equals(2));
    });

    test('filters with whereIn', () async {
      final rows = await db.table('users')
          .whereIn('name', ['Ahmed', 'Sara', 'Omar'])
          .get();
      expect(rows.length, equals(3));
    });

    test('filters with whereBetween', () async {
      final rows =
          await db.table('users').whereBetween('age', 20, 35).get();
      expect(rows.length, equals(3)); // Ahmed (25), Layla (30), Zaid (22)
    });

    test('filters with whereNull', () async {
      // All users have email, so 0 null emails
      final rows = await db.table('users').whereNull('email').get();
      expect(rows.length, equals(0));
    });

    test('filters with whereNotNull', () async {
      final rows = await db.table('users').whereNotNull('email').get();
      expect(rows.length, equals(5));
    });

    test('whereNested generates correct results', () async {
      final rows = await db.table('users')
          .whereNested((q) => q
              .where('age', WhereOp.lt, 18)
              .orWhere('age', WhereOp.gt, 35))
          .get();
      expect(rows.length, equals(2)); // Sara (16) and Omar (40)
    });
  });

  group('first()', () {
    test('returns first matching row', () async {
      final row = await db.table('users')
          .where('name', WhereOp.eq, 'Ahmed')
          .first();
      expect(row, isNotNull);
      expect(row!['name'], equals('Ahmed'));
    });

    test('returns null when no match', () async {
      final row = await db.table('users')
          .where('name', WhereOp.eq, 'NonExistent')
          .first();
      expect(row, isNull);
    });
  });

  group('firstOrFail()', () {
    test('returns row when found', () async {
      final row = await db.table('users')
          .where('name', WhereOp.eq, 'Ahmed')
          .firstOrFail();
      expect(row['name'], equals('Ahmed'));
    });

    test('throws RecordNotFoundException when not found', () async {
      expect(
        () => db.table('users')
            .where('name', WhereOp.eq, 'Ghost')
            .firstOrFail(),
        throwsA(isA<RecordNotFoundException>()),
      );
    });
  });

  group('value()', () {
    test('returns single column value', () async {
      final name = await db.table('users')
          .where('email', WhereOp.eq, 'ahmed@t.com')
          .value('name');
      expect(name, equals('Ahmed'));
    });

    test('returns null when no row found', () async {
      final name = await db.table('users')
          .where('email', WhereOp.eq, 'nobody@t.com')
          .value('name');
      expect(name, isNull);
    });
  });

  group('pluck()', () {
    test('returns flat list of column values', () async {
      final names =
          await db.table('users').orderBy('name').pluck('name');
      expect(names, equals(['Ahmed', 'Layla', 'Omar', 'Sara', 'Zaid']));
    });

    test('pluck with filter', () async {
      final roles = await db.table('users')
          .whereIn('name', ['Ahmed', 'Layla'])
          .pluck('role');
      expect(roles, containsAll(['admin', 'moderator']));
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // AGGREGATES
  // ══════════════════════════════════════════════════════════════════════════

  group('Aggregates', () {
    test('count() returns correct total', () async {
      expect(await db.table('users').count(), equals(5));
    });

    test('count() with filter', () async {
      expect(
        await db.table('users').where('is_active', WhereOp.eq, true).count(),
        equals(4),
      );
    });

    test('max() returns maximum value', () async {
      expect(await db.table('users').max('age'), equals(40));
    });

    test('min() returns minimum value', () async {
      expect(await db.table('users').min('age'), equals(16));
    });

    test('avg() returns average', () async {
      // (25+16+40+30+22) / 5 = 26.6
      final avg = await db.table('users').avg('age');
      expect(avg, closeTo(26.6, 0.1));
    });

    test('sum() returns correct sum', () async {
      // 25+16+40+30+22 = 133
      expect(await db.table('users').sum('age'), equals(133));
    });

    test('exists() returns true when record exists', () async {
      final exists = await db.table('users')
          .where('email', WhereOp.eq, 'ahmed@t.com')
          .exists();
      expect(exists, isTrue);
    });

    test('exists() returns false when no match', () async {
      final exists = await db.table('users')
          .where('email', WhereOp.eq, 'nobody@nowhere.com')
          .exists();
      expect(exists, isFalse);
    });

    test('doesntExist() is the inverse of exists()', () async {
      final no = await db.table('users')
          .where('email', WhereOp.eq, 'nobody@nowhere.com')
          .doesntExist();
      expect(no, isTrue);
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // ORDERING & PAGINATION
  // ══════════════════════════════════════════════════════════════════════════

  group('Order and pagination', () {
    test('orderBy ASC produces sorted results', () async {
      final names = await db.table('users').orderBy('age').pluck('age');
      expect(names, equals([16, 22, 25, 30, 40]));
    });

    test('orderByDesc produces reverse-sorted results', () async {
      final ages = await db.table('users').orderByDesc('age').pluck('age');
      expect(ages, equals([40, 30, 25, 22, 16]));
    });

    test('limit(2) returns at most 2 rows', () async {
      final rows = await db.table('users').limit(2).get();
      expect(rows.length, equals(2));
    });

    test('offset(3) skips first 3 rows', () async {
      final rows = await db.table('users').orderBy('age').offset(3).get();
      expect(rows.length, equals(2)); // only 2 remain after skipping 3
    });

    test('paginate page 1', () async {
      final rows = await db.table('users')
          .orderBy('age')
          .paginate(page: 1, perPage: 2)
          .get();
      expect(rows.length, equals(2));
      expect(rows.first['age'], equals(16));
    });

    test('paginate page 2', () async {
      final rows = await db.table('users')
          .orderBy('age')
          .paginate(page: 2, perPage: 2)
          .get();
      expect(rows.length, equals(2));
      // page=2, perPage=2 → OFFSET=(2-1)*2=2 → sorted ages [16,22,25,30,40]
      // → skips first 2 → rows [25, 30]; first row age = 25
      expect(rows.first['age'], equals(25));
    });

    test('paginate last page returns remaining rows', () async {
      final rows = await db.table('users')
          .orderBy('age')
          .paginate(page: 3, perPage: 2)
          .get();
      expect(rows.length, equals(1));
      expect(rows.first['age'], equals(40));
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // TYPED RESULTS (extension)
  // ══════════════════════════════════════════════════════════════════════════

  group('Typed result extensions', () {
    test('getAs maps rows through mapper', () async {
      final users = await db.table('users')
          .orderBy('name')
          .getAs((r) => r['name'] as String);
      expect(users, equals(['Ahmed', 'Layla', 'Omar', 'Sara', 'Zaid']));
    });

    test('firstAs returns mapped first row', () async {
      final name = await db.table('users')
          .where('email', WhereOp.eq, 'ahmed@t.com')
          .firstAs((r) => r['name'] as String);
      expect(name, equals('Ahmed'));
    });

    test('firstAs returns null when no row found', () async {
      final name = await db.table('users')
          .where('email', WhereOp.eq, 'nobody@t.com')
          .firstAs((r) => r['name'] as String);
      expect(name, isNull);
    });

    test('paginateAs returns PaginatedResult', () async {
      final page = await db.table('users').orderBy('age').paginateAs(
            page: 1,
            perPage: 2,
            mapper: (r) => r['name'] as String,
          );
      expect(page.data.length, equals(2));
      expect(page.total, equals(5));
      expect(page.lastPage, equals(3));
      expect(page.hasNextPage, isTrue);
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // CHUNK
  // ══════════════════════════════════════════════════════════════════════════

  group('chunk()', () {
    test('processes all rows in chunks', () async {
      final collected = <String>[];
      await db.table('users').orderBy('name').chunk(2, (rows) async {
        collected.addAll(rows.map((r) => r['name'] as String));
        return true;
      });
      expect(collected.length, equals(5));
    });

    test('stops early when callback returns false', () async {
      var chunkCount = 0;
      await db.table('users').orderBy('name').chunk(2, (rows) async {
        chunkCount++;
        return false; // stop after first chunk
      });
      expect(chunkCount, equals(1));
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // DATABASE EXTENSION HELPERS
  // ══════════════════════════════════════════════════════════════════════════

  group('DatabaseExtension helpers', () {
    test('tableExists returns true for existing table', () async {
      expect(await db.tableExists('users'), isTrue);
    });

    test('tableExists returns false for non-existent table', () async {
      expect(await db.tableExists('non_existent'), isFalse);
    });

    test('columnExists returns true for existing column', () async {
      expect(await db.columnExists('users', 'email'), isTrue);
    });

    test('columnExists returns false for missing column', () async {
      expect(await db.columnExists('users', 'phone'), isFalse);
    });

    test('rowCount returns correct count', () async {
      expect(await db.rowCount('users'), equals(5));
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // TRANSACTION
  // ══════════════════════════════════════════════════════════════════════════

  group('transactionSafe()', () {
    test('commits both operations on success', () async {
      await db.transactionSafe((txn) async {
        await txn.table('users')
            .where('name', WhereOp.eq, 'Ahmed')
            .update({'age': 99});
        await txn.table('users')
            .where('name', WhereOp.eq, 'Sara')
            .update({'age': 88});
      });
      final ahmed = await db.table('users')
          .where('name', WhereOp.eq, 'Ahmed')
          .value('age');
      expect(ahmed, equals(99));
    });

    test('rolls back all operations on exception', () async {
      final originalAge = await db.table('users')
          .where('name', WhereOp.eq, 'Ahmed')
          .value('age');

      try {
        await db.transactionSafe((txn) async {
          await txn.table('users')
              .where('name', WhereOp.eq, 'Ahmed')
              .update({'age': 999});
          throw Exception('Forced rollback');
        });
      } catch (_) {}

      final afterAge = await db.table('users')
          .where('name', WhereOp.eq, 'Ahmed')
          .value('age');
      expect(afterAge, equals(originalAge));
    });
  });
}
