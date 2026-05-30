# Recipe: Aggregates

## COUNT

```dart
// Total row count
final total = await db.table('users').count();

// Count with filter
final active = await db.table('users')
    .where('is_active', WhereOp.eq, true)
    .count();

// COUNT on a specific column (counts non-null values)
final withEmails = await db.table('users').count('email');
```

---

## MAX / MIN

```dart
final maxAge = await db.table('users').max('age');     // → num?
final minAge = await db.table('users').min('age');     // → num?
final newest = await db.table('posts').max('created_at'); // ISO-8601 date
```

---

## AVG / SUM

```dart
final avgAge  = await db.table('users').avg('age');    // → num?
final revenue = await db.table('orders').sum('total'); // → num?
```

---

## EXISTS / DOESNT EXIST

```dart
final emailTaken = await db.table('users')
    .where('email', WhereOp.eq, inputEmail)
    .exists();

if (emailTaken) {
  throw EmailAlreadyRegisteredException();
}

final isAvailable = await db.table('usernames')
    .where('handle', WhereOp.eq, desiredHandle)
    .doesntExist();
```

---

## GROUP BY + HAVING

```dart
// Posts per user, only users with more than 5 posts
final prolific = await db.table('posts')
    .select(['user_id', 'COUNT(*) AS post_count'])
    .groupBy('user_id')
    .havingRaw('COUNT(*) > 5')
    .orderBy('post_count', descending: true)
    .get();
```

```dart
// Average score per role
final avgByRole = await db.table('users')
    .select(['role', 'AVG(score) AS avg_score'])
    .groupBy('role')
    .having('AVG(score)', '>', 70)
    .get();
```

---

## Subquery Aggregates (via `selectRaw`)

```dart
// Inline count per user alongside user data
final usersWithPostCount = await db.table('users')
    .select([
      'users.*',
      '(SELECT COUNT(*) FROM posts WHERE posts.user_id = users.id) AS post_count',
    ])
    .orderBy('post_count', descending: true)
    .get();
```

---

## Conditional Counting (CASE + COUNT)

```dart
final breakdown = await db.table('orders')
    .selectRaw('''
      SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
      SUM(CASE WHEN status = 'pending' THEN 1 ELSE 0 END) AS pending,
      SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled
    ''')
    .first();
// → {'completed': 42, 'pending': 7, 'cancelled': 3}
```
