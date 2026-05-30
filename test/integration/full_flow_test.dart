/// Full integration test simulating a real-world blog app database.
///
/// This test exercises the complete lifecycle:
///   - Schema definition
///   - Migration setup
///   - CRUD operations
///   - Relationships (JOIN)
///   - Aggregates
///   - Transactions
///   - Pagination
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sql_lite_builder/sql_lite_builder.dart';

// ─── Schemas ─────────────────────────────────────────────────────────────────

class _UsersTable extends TableSchema {
  const _UsersTable();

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
      ];
}

class _PostsTable extends TableSchema {
  const _PostsTable();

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
        IndexDefinition.on(name, ['published', 'created_at']),
      ];
}

// ─── Models ───────────────────────────────────────────────────────────────────

class User {
  final int id;
  final String name;
  final String email;
  final int age;
  final bool isActive;

  const User({
    required this.id,
    required this.name,
    required this.email,
    required this.age,
    required this.isActive,
  });

  factory User.fromMap(Map<String, dynamic> m) => User(
        id: m['id'] as int,
        name: m['name'] as String,
        email: m['email'] as String,
        age: m['age'] as int,
        isActive: TypeConverter.toBool(m['is_active']) ?? false,
      );

  @override
  String toString() => 'User($id: $name)';
}

class Post {
  final int id;
  final int userId;
  final String title;
  final int views;
  final bool published;

  const Post({
    required this.id,
    required this.userId,
    required this.title,
    required this.views,
    required this.published,
  });

  factory Post.fromMap(Map<String, dynamic> m) => Post(
        id: m['id'] as int,
        userId: m['user_id'] as int,
        title: m['title'] as String,
        views: m['views'] as int,
        published: TypeConverter.toBool(m['published']) ?? false,
      );
}

// ─── Test ─────────────────────────────────────────────────────────────────────

void main() {
  late Database db;
  late int user1Id;
  late int user2Id;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = await openDatabase(inMemoryDatabasePath);

    // Run migrations
    await db.migrations.runAll([
      Migration(
        version: 1,
        description: 'Create users table',
        up: (db) async {
          for (final sql in const _UsersTable().allCreateStatements()) {
            await db.execute(sql);
          }
        },
      ),
      Migration(
        version: 2,
        description: 'Create posts table',
        up: (db) async {
          for (final sql in const _PostsTable().allCreateStatements()) {
            await db.execute(sql);
          }
        },
      ),
    ]);

    // Enable foreign keys
    await db.setForeignKeys(enabled: true);

    // Seed users
    user1Id = await db.table('users').insert({
      'name': 'Ahmed',
      'email': 'ahmed@blog.com',
      'age': 28,
      'is_active': true,
      'created_at': '2024-01-01T00:00:00.000Z',
    });

    user2Id = await db.table('users').insert({
      'name': 'Sara',
      'email': 'sara@blog.com',
      'age': 24,
      'is_active': true,
      'created_at': '2024-01-15T00:00:00.000Z',
    });

    await db.table('users').insert({
      'name': 'Inactive',
      'email': 'inactive@blog.com',
      'age': 30,
      'is_active': false,
    });

    // Seed posts
    await db.table('posts').insertMany([
      {
        'user_id': user1Id,
        'title': 'Intro to Flutter',
        'views': 1200,
        'published': true,
      },
      {
        'user_id': user1Id,
        'title': 'Advanced Dart',
        'views': 800,
        'published': true,
      },
      {
        'user_id': user1Id,
        'title': 'Draft Post',
        'views': 0,
        'published': false,
      },
      {
        'user_id': user2Id,
        'title': 'State Management',
        'views': 3000,
        'published': true,
      },
      {
        'user_id': user2Id,
        'title': 'Animations Guide',
        'views': 500,
        'published': true,
      },
    ]);
  });

  tearDown(() async => db.close());

  // ── Schema verification ───────────────────────────────────────────────────

  test('tables and indexes are created', () async {
    expect(await db.tableExists('users'), isTrue);
    expect(await db.tableExists('posts'), isTrue);
    expect(await db.columnExists('users', 'is_active'), isTrue);
    expect(await db.columnExists('posts', 'views'), isTrue);
  });

  // ── Basic CRUD ────────────────────────────────────────────────────────────

  test('reads all active users as typed models', () async {
    final users = await db.table('users')
        .where('is_active', WhereOp.eq, true)
        .orderBy('name')
        .getAs(User.fromMap);

    expect(users.length, equals(2));
    expect(users.first.name, equals('Ahmed'));
    expect(users.every((u) => u.isActive), isTrue);
  });

  test('reads published posts with most views first', () async {
    final posts = await db.table('posts')
        .where('published', WhereOp.eq, true)
        .orderByDesc('views')
        .getAs(Post.fromMap);

    expect(posts.length, equals(4));
    expect(posts.first.title, equals('State Management'));
    expect(posts.first.views, equals(3000));
  });

  // ── JOIN ──────────────────────────────────────────────────────────────────

  test('join returns posts with user names', () async {
    final rows = await db.table('posts')
        .select(['posts.id', 'posts.title', 'users.name AS author', 'posts.views'])
        .join('users', 'posts.user_id', '=', 'users.id')
        .where('posts.published', WhereOp.eq, true)
        .orderByDesc('posts.views')
        .get();

    expect(rows.length, equals(4));
    expect(rows.first['author'], equals('Sara'));
    expect(rows.first['views'], equals(3000));
  });

  test('left join includes users with no posts', () async {
    // Add user with no posts
    await db.table('users').insert({
      'name': 'NoPost',
      'email': 'nopost@t.com',
      'age': 20,
    });

    final rows = await db.table('users')
        .select(['users.name', 'posts.title'])
        .leftJoin('posts', 'users.id', '=', 'posts.user_id')
        .where('users.name', WhereOp.eq, 'NoPost')
        .get();

    expect(rows.length, equals(1));
    expect(rows.first['title'], isNull);
  });

  // ── Aggregates ────────────────────────────────────────────────────────────

  test('total published post count', () async {
    expect(
      await db.table('posts').where('published', WhereOp.eq, true).count(),
      equals(4),
    );
  });

  test('max views among published posts', () async {
    final maxViews = await db.table('posts')
        .where('published', WhereOp.eq, true)
        .max('views');
    expect(maxViews, equals(3000));
  });

  test('average age of active users', () async {
    final avg = await db.table('users')
        .where('is_active', WhereOp.eq, true)
        .avg('age');
    // (28 + 24) / 2 = 26
    expect(avg, closeTo(26.0, 0.01));
  });

  // ── Transaction ───────────────────────────────────────────────────────────

  test('transactionSafe: increment views on publish', () async {
    await db.transactionSafe((txn) async {
      // Publish the draft post
      await txn.table('posts')
          .where('title', WhereOp.eq, 'Draft Post')
          .update({'published': true});
      // Give it some initial views
      await txn.table('posts')
          .where('title', WhereOp.eq, 'Draft Post')
          .increment('views', by: 100);
    });

    final post = await db.table('posts')
        .where('title', WhereOp.eq, 'Draft Post')
        .first();

    expect(TypeConverter.toBool(post!['published']), isTrue);
    expect(post['views'], equals(100));
  });

  test('transactionSafe rolls back on error', () async {
    final beforeCount = await db.table('posts').count();

    try {
      await db.transactionSafe((txn) async {
        await txn.table('posts').insert({
          'user_id': user1Id,
          'title': 'Rollback Test',
          'views': 0,
          'published': false,
        });
        throw Exception('forced rollback');
      });
    } catch (_) {}

    expect(await db.table('posts').count(), equals(beforeCount));
  });

  // ── Pagination ────────────────────────────────────────────────────────────

  test('paginateAs returns correct metadata', () async {
    final page1 = await db.table('posts')
        .where('published', WhereOp.eq, true)
        .orderByDesc('views')
        .paginateAs(page: 1, perPage: 2, mapper: Post.fromMap);

    expect(page1.data.length, equals(2));
    expect(page1.total, equals(4));
    expect(page1.lastPage, equals(2));
    expect(page1.hasNextPage, isTrue);
    expect(page1.hasPrevPage, isFalse);

    final page2 = await db.table('posts')
        .where('published', WhereOp.eq, true)
        .orderByDesc('views')
        .paginateAs(page: 2, perPage: 2, mapper: Post.fromMap);

    expect(page2.data.length, equals(2));
    expect(page2.hasNextPage, isFalse);
    expect(page2.hasPrevPage, isTrue);
  });

  // ── Nested WHERE ──────────────────────────────────────────────────────────

  test('nested WHERE filters correctly', () async {
    // Find active users aged < 25 OR > 35 — should be only Sara (24)
    final users = await db.table('users')
        .where('is_active', WhereOp.eq, true)
        .whereNested((q) => q
            .where('age', WhereOp.lt, 25)
            .orWhere('age', WhereOp.gt, 35))
        .getAs(User.fromMap);

    expect(users.length, equals(1));
    expect(users.first.name, equals('Sara'));
  });

  // ── Chunk processing ─────────────────────────────────────────────────────

  test('chunk processes all posts in batches', () async {
    final titles = <String>[];
    await db.table('posts').orderBy('id').chunk(2, (rows) async {
      titles.addAll(rows.map((r) => r['title'] as String));
      return true;
    });
    expect(titles.length, equals(5));
  });

  // ── pluck + exists ────────────────────────────────────────────────────────

  test('pluck emails of all active users', () async {
    final emails = await db.table('users')
        .where('is_active', WhereOp.eq, true)
        .orderBy('email')
        .pluck('email');
    expect(emails, containsAll(['ahmed@blog.com', 'sara@blog.com']));
  });

  test('exists returns false for non-existent email', () async {
    expect(
      await db.table('users')
          .where('email', WhereOp.eq, 'ghost@nowhere.com')
          .exists(),
      isFalse,
    );
  });

  // ── groupedBy extension ───────────────────────────────────────────────────

  test('groupedBy groups posts by published flag', () async {
    final grouped = await db.table('posts').groupedBy<int, Post>(
      keyColumn: 'published',
      mapper: Post.fromMap,
      keyMapper: (v) => v as int,
    );
    expect(grouped[1]!.length, equals(4)); // 4 published
    expect(grouped[0]!.length, equals(1)); // 1 draft
  });
}
