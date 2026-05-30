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
          age       INTEGER DEFAULT 0,
          score     REAL    DEFAULT 0.0,
          is_active INTEGER DEFAULT 1
        )
      ''');
    });
  });

  tearDown(() async => db.close());

  // ══════════════════════════════════════════════════════════════════════════
  // INSERT
  // ══════════════════════════════════════════════════════════════════════════

  group('insert()', () {
    test('inserts a row and returns the new id', () async {
      final id = await db.table('users').insert({
        'name': 'Ahmed',
        'email': 'ahmed@test.com',
        'age': 25,
      });
      expect(id, greaterThan(0));
    });

    test('auto-increments ids sequentially', () async {
      final id1 = await db.table('users').insert({'name': 'A', 'email': 'a@t.com'});
      final id2 = await db.table('users').insert({'name': 'B', 'email': 'b@t.com'});
      expect(id2, equals(id1 + 1));
    });

    test('inserts bool as 0/1', () async {
      await db.table('users').insert({
        'name': 'Test',
        'email': 'test@t.com',
        'is_active': true,
      });
      final row = await db.table('users').where('email', '=', 'test@t.com').first();
      expect(row!['is_active'], equals(1));
    });
  });

  group('insertOrIgnore()', () {
    test('ignores duplicate unique constraint violation', () async {
      await db.table('users').insert({'name': 'A', 'email': 'dup@t.com'});
      // Should not throw:
      final id =
          await db.table('users').insertOrIgnore({'name': 'B', 'email': 'dup@t.com'});
      expect(id, equals(0)); // sqflite returns 0 when ignored
      final count = await db.table('users').count();
      expect(count, equals(1));
    });
  });

  group('upsert()', () {
    test('replaces on conflict', () async {
      await db.table('users').insert({'name': 'Old', 'email': 'upsert@t.com'});
      await db.table('users').upsert({'name': 'New', 'email': 'upsert@t.com'});
      final name = await db.table('users')
          .where('email', '=', 'upsert@t.com')
          .value('name');
      expect(name, equals('New'));
    });
  });

  group('insertMany()', () {
    test('inserts multiple rows', () async {
      await db.table('users').insertMany([
        {'name': 'X', 'email': 'x@t.com'},
        {'name': 'Y', 'email': 'y@t.com'},
        {'name': 'Z', 'email': 'z@t.com'},
      ]);
      expect(await db.table('users').count(), equals(3));
    });

    test('insertMany with empty list does nothing', () async {
      await db.table('users').insertMany([]);
      expect(await db.table('users').count(), equals(0));
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // UPDATE
  // ══════════════════════════════════════════════════════════════════════════

  group('update()', () {
    late int userId;

    setUp(() async {
      userId = await db.table('users').insert({
        'name': 'Ahmed',
        'email': 'ahmed@t.com',
        'age': 25,
      });
    });

    test('updates matching rows and returns affected count', () async {
      final affected = await db.table('users')
          .where('id', WhereOp.eq, userId)
          .update({'name': 'Ahmed Ali', 'age': 30});
      expect(affected, equals(1));
    });

    test('modified value is persisted', () async {
      await db.table('users')
          .where('id', WhereOp.eq, userId)
          .update({'age': 99});
      final age =
          await db.table('users').where('id', WhereOp.eq, userId).value('age');
      expect(age, equals(99));
    });

    test('update with non-matching WHERE affects 0 rows', () async {
      final affected = await db.table('users')
          .where('id', WhereOp.eq, 9999)
          .update({'name': 'Ghost'});
      expect(affected, equals(0));
    });

    test('update without WHERE throws DangerousOperationException', () async {
      expect(
        () => db.table('users').update({'name': 'All'}),
        throwsA(isA<DangerousOperationException>()),
      );
    });
  });

  group('updateAll()', () {
    test('updates every row without requiring WHERE', () async {
      await db.table('users').insert({'name': 'A', 'email': 'a@t.com'});
      await db.table('users').insert({'name': 'B', 'email': 'b@t.com'});
      final affected = await db.table('users').updateAll({'is_active': false});
      expect(affected, equals(2));
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // INCREMENT / DECREMENT
  // ══════════════════════════════════════════════════════════════════════════

  group('increment() / decrement()', () {
    late int userId;

    setUp(() async {
      userId = await db.table('users').insert({
        'name': 'Counter',
        'email': 'counter@t.com',
        'age': 10,
        'score': 100.0,
      });
    });

    test('increment by 1 (default)', () async {
      await db.table('users').where('id', WhereOp.eq, userId).increment('age');
      final age =
          await db.table('users').where('id', WhereOp.eq, userId).value('age');
      expect(age, equals(11));
    });

    test('increment by custom amount', () async {
      await db.table('users')
          .where('id', WhereOp.eq, userId)
          .increment('age', by: 5);
      final age =
          await db.table('users').where('id', WhereOp.eq, userId).value('age');
      expect(age, equals(15));
    });

    test('decrement by 1 (default)', () async {
      await db.table('users').where('id', WhereOp.eq, userId).decrement('age');
      final age =
          await db.table('users').where('id', WhereOp.eq, userId).value('age');
      expect(age, equals(9));
    });

    test('decrement by custom amount', () async {
      await db.table('users')
          .where('id', WhereOp.eq, userId)
          .decrement('score', by: 25);
      final score =
          await db.table('users').where('id', WhereOp.eq, userId).value('score');
      expect(score, equals(75.0));
    });

    test('increment with extra fields', () async {
      await db.table('users').where('id', WhereOp.eq, userId).increment(
        'age',
        by: 2,
        extra: {'name': 'UpdatedName'},
      );
      final row =
          await db.table('users').where('id', WhereOp.eq, userId).first();
      expect(row!['age'], equals(12));
      expect(row['name'], equals('UpdatedName'));
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // DELETE
  // ══════════════════════════════════════════════════════════════════════════

  group('delete()', () {
    setUp(() async {
      await db.table('users').insertMany([
        {'name': 'A', 'email': 'a@t.com', 'is_active': 1},
        {'name': 'B', 'email': 'b@t.com', 'is_active': 0},
        {'name': 'C', 'email': 'c@t.com', 'is_active': 0},
      ]);
    });

    test('deletes matching rows and returns count', () async {
      final deleted =
          await db.table('users').where('is_active', WhereOp.eq, false).delete();
      expect(deleted, equals(2));
    });

    test('remaining rows are correct', () async {
      await db.table('users').where('is_active', WhereOp.eq, false).delete();
      final count = await db.table('users').count();
      expect(count, equals(1));
    });

    test('delete without WHERE throws DangerousOperationException', () async {
      expect(
        () => db.table('users').delete(),
        throwsA(isA<DangerousOperationException>()),
      );
    });
  });

  group('truncate()', () {
    test('deletes all rows without requiring WHERE', () async {
      await db.table('users').insert({'name': 'A', 'email': 'a@t.com'});
      await db.table('users').truncate();
      expect(await db.table('users').count(), equals(0));
    });
  });
}
