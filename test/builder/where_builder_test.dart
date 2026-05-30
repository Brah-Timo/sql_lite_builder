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
          id       INTEGER PRIMARY KEY AUTOINCREMENT,
          name     TEXT    NOT NULL,
          email    TEXT    UNIQUE,
          age      INTEGER,
          role     TEXT    DEFAULT 'user',
          score    REAL,
          is_active INTEGER DEFAULT 1,
          country  TEXT,
          deleted_at TEXT
        )
      ''');
    });
  });

  tearDown(() async => db.close());

  // ══════════════════════════════════════════════════════════════════════════
  // SQL Generation (no DB calls)
  // ══════════════════════════════════════════════════════════════════════════

  group('toSqlWithBindings — SQL generation', () {
    test('SELECT * with no conditions', () {
      expect(
        db.table('users').toSqlWithBindings(),
        equals('SELECT * FROM `users` | bindings: []'),
      );
    });

    test('SELECT specific columns', () {
      final sql = db.table('users').select(['id', 'name']).toSql();
      expect(sql, equals('SELECT id, name FROM `users`'));
    });

    test('SELECT DISTINCT', () {
      final sql = db.table('users').selectDistinct(['country']).toSql();
      expect(sql, contains('SELECT DISTINCT'));
      expect(sql, contains('country'));
    });

    test('WHERE basic equality', () {
      final q = db.table('users').where('age', WhereOp.gt, 18);
      expect(q.toSql(), contains('WHERE `age` > ?'));
      expect(q.toSqlWithBindings(), contains('bindings: [18]'));
    });

    test('WHERE with OR', () {
      final sql = db.table('users')
          .where('role', WhereOp.eq, 'admin')
          .orWhere('role', WhereOp.eq, 'moderator')
          .toSql();
      expect(sql, contains('OR `role` = ?'));
    });

    test('WHERE IN', () {
      final q = db.table('users').whereIn('role', ['admin', 'mod', 'user']);
      expect(q.toSql(), contains('IN (?, ?, ?)'));
      expect(q.toSqlWithBindings(), contains("['admin', 'mod', 'user']"));
    });

    test('WHERE NOT IN', () {
      final sql = db.table('users').whereNotIn('role', ['banned']).toSql();
      expect(sql, contains('NOT IN (?)'));
    });

    test('WHERE BETWEEN', () {
      final q = db.table('users').whereBetween('age', 18, 65);
      expect(q.toSql(), contains('BETWEEN ? AND ?'));
      expect(q.toSqlWithBindings(), contains('[18, 65]'));
    });

    test('WHERE NOT BETWEEN', () {
      final sql = db.table('users').whereNotBetween('age', 0, 17).toSql();
      expect(sql, contains('NOT BETWEEN ? AND ?'));
    });

    test('WHERE IS NULL', () {
      final sql = db.table('users').whereNull('deleted_at').toSql();
      expect(sql, contains('`deleted_at` IS NULL'));
    });

    test('WHERE IS NOT NULL', () {
      final sql = db.table('users').whereNotNull('email').toSql();
      expect(sql, contains('`email` IS NOT NULL'));
    });

    test('WHERE NESTED with AND', () {
      final sql = db.table('users')
          .whereNested((q) => q
              .where('age', WhereOp.lt, 18)
              .orWhere('age', WhereOp.gt, 65))
          .where('is_active', WhereOp.eq, true)
          .toSql();
      expect(sql, contains('(`age` < ? OR `age` > ?)'));
      expect(sql, contains('AND `is_active` = ?'));
    });

    test('WHERE NESTED with OR prefix', () {
      final sql = db.table('users')
          .where('is_active', WhereOp.eq, true)
          .orWhereNested((q) => q
              .where('role', WhereOp.eq, 'admin')
              .where('age', WhereOp.gte, 18))
          .toSql();
      expect(sql, contains('OR ('));
    });

    test('WHERE RAW with bindings', () {
      final sql = db.table('users')
          .whereRaw("strftime('%Y', created_at) = ?", ['2024'])
          .toSql();
      expect(sql, contains("strftime('%Y', created_at) = ?"));
    });

    test('ORDER BY ASC default', () {
      expect(
        db.table('users').orderBy('name').toSql(),
        contains('ORDER BY name ASC'),
      );
    });

    test('ORDER BY DESC', () {
      expect(
        db.table('users').orderBy('created_at', descending: true).toSql(),
        contains('ORDER BY created_at DESC'),
      );
    });

    test('ORDER BY multiple columns', () {
      final sql = db.table('users')
          .orderBy('age', descending: true)
          .orderBy('name')
          .toSql();
      expect(sql, contains('ORDER BY age DESC, name ASC'));
    });

    test('inRandomOrder generates RANDOM()', () {
      final sql = db.table('users').inRandomOrder().toSql();
      expect(sql, contains('ORDER BY RANDOM()'));
    });

    test('LIMIT only', () {
      expect(db.table('users').limit(10).toSql(), contains('LIMIT 10'));
    });

    test('LIMIT and OFFSET', () {
      final sql = db.table('users').limit(10).offset(20).toSql();
      expect(sql, contains('LIMIT 10'));
      expect(sql, contains('OFFSET 20'));
    });

    test('paginate generates correct LIMIT and OFFSET', () {
      final sql = db.table('users').paginate(page: 3, perPage: 10).toSql();
      expect(sql, contains('LIMIT 10'));
      expect(sql, contains('OFFSET 20'));
    });

    test('paginate page 1 has OFFSET 0', () {
      final sql = db.table('users').paginate(page: 1, perPage: 15).toSql();
      expect(sql, contains('LIMIT 15'));
      expect(sql, contains('OFFSET 0'));
    });

    test('GROUP BY and HAVING', () {
      final sql = db.table('users')
          .selectRaw('role, COUNT(*) AS cnt')
          .groupBy('role')
          .havingRaw('COUNT(*) > 1')
          .toSql();
      expect(sql, contains('GROUP BY role'));
      expect(sql, contains('HAVING COUNT(*) > 1'));
    });

    test('INNER JOIN', () {
      final sql = db.table('orders')
          .join('users', 'orders.user_id', '=', 'users.id')
          .toSql();
      expect(sql, contains('INNER JOIN users ON orders.user_id = users.id'));
    });

    test('LEFT JOIN', () {
      final sql = db.table('orders')
          .leftJoin('users', 'orders.user_id', '=', 'users.id')
          .toSql();
      expect(sql, contains('LEFT JOIN users ON'));
    });

    test('CROSS JOIN', () {
      final sql = db.table('colors').crossJoin('sizes').toSql();
      expect(sql, contains('CROSS JOIN sizes'));
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // Validation / Error cases
  // ══════════════════════════════════════════════════════════════════════════

  group('Validation errors', () {
    test('invalid operator throws InvalidOperatorException', () {
      expect(
        () => db.table('users').where('age', '???', 18).toSql(),
        throwsA(isA<InvalidOperatorException>()),
      );
    });

    test('whereIn with empty list throws SqlBuilderException', () {
      expect(
        () => db.table('users').whereIn('role', []),
        throwsA(isA<SqlBuilderException>()),
      );
    });

    test('paginate with page < 1 throws', () {
      expect(
        () => db.table('users').paginate(page: 0),
        throwsA(isA<SqlBuilderException>()),
      );
    });

    test('having without groupBy throws InvalidQueryStateException', () {
      expect(
        () => db.table('users').havingRaw('COUNT(*) > 1').toSql(),
        throwsA(isA<InvalidQueryStateException>()),
      );
    });
  });
}
