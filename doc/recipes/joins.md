# Recipe: Joins

## INNER JOIN — Posts with their Authors

```dart
final postsWithAuthors = await db.table('posts')
    .select(['posts.id', 'posts.title', 'users.name AS author_name'])
    .join('users', 'posts.user_id', '=', 'users.id')
    .where('posts.published', WhereOp.eq, true)
    .orderBy('posts.created_at', descending: true)
    .get();
```

Produces:
```sql
SELECT posts.id, posts.title, users.name AS author_name
FROM `posts`
INNER JOIN users ON posts.user_id = users.id
WHERE `published` = ?
ORDER BY posts.created_at DESC
```

---

## LEFT JOIN — Users with Optional Post Count

```dart
final usersWithCounts = await db.table('users')
    .select(['users.id', 'users.name', 'COUNT(posts.id) AS post_count'])
    .leftJoin('posts', 'users.id', '=', 'posts.user_id')
    .groupBy('users.id')
    .orderBy('post_count', descending: true)
    .get();
```

Users without posts are still included (with `post_count = 0`).

---

## CROSS JOIN — All Combinations

```dart
// All size–color combinations for a product catalog
final combinations = await db.table('colors')
    .select(['colors.name AS color', 'sizes.label AS size'])
    .crossJoin('sizes')
    .get();
```

---

## Multiple Joins

```dart
// Posts → users → categories
final result = await db.table('posts')
    .select(['posts.title', 'users.name', 'categories.label'])
    .join('users', 'posts.user_id', '=', 'users.id')
    .join('categories', 'posts.category_id', '=', 'categories.id')
    .where('posts.published', WhereOp.eq, true)
    .get();
```

---

## Self-Join — Manager → Reports

```dart
final hierarchy = await db.table('employees')
    .select(['e.name AS employee', 'm.name AS manager'])
    .leftJoin('employees AS m', 'e.manager_id', '=', 'm.id')
    .get();
```
