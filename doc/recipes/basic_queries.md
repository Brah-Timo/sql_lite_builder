# Recipe: Basic Queries

## Find by ID

```dart
final user = await db.table('users')
  .where('id', WhereOp.eq, userId)
  .first();
```

## Find or throw

```dart
// Throws RecordNotFoundException if not found
final user = await db.table('users')
  .where('id', WhereOp.eq, userId)
  .firstOrFail();
```

## Check email availability

```dart
final taken = await db.table('users')
  .where('email', WhereOp.eq, email)
  .exists();
```

## Paginate with metadata

```dart
final page = await db.table('users')
  .where('is_active', WhereOp.eq, true)
  .orderBy('name')
  .paginateAs(page: 1, perPage: 20, mapper: User.fromMap);

// page.total, page.lastPage, page.hasNextPage
```

## Soft delete pattern

```dart
// "Delete" — just mark deleted_at
await db.table('users')
  .where('id', WhereOp.eq, userId)
  .update({'deleted_at': DateTime.now().toIso8601String()});

// Query only non-deleted rows
final active = await db.table('users')
  .whereNull('deleted_at')
  .get();
```

## Update-or-create (upsert)

```dart
await db.table('settings').upsert({
  'key': 'theme',
  'value': 'dark',
});
```

## Increment a counter atomically

```dart
// Safe — no race conditions
await db.table('posts')
  .where('id', WhereOp.eq, postId)
  .increment('views');
```

## Pluck email list for notifications

```dart
final emails = await db.table('users')
  .where('is_active', WhereOp.eq, true)
  .whereNotNull('email')
  .pluck('email');
// → ['ahmed@t.com', 'sara@t.com', ...]
```
