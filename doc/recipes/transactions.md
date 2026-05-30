# Recipe: Transactions

## Basic Transaction

```dart
await (db as Database).transaction((txn) async {
  // All operations share the same transaction
  final userId = await txn.table('users').insert({
    'name': 'Ahmed',
    'email': 'ahmed@example.com',
  });

  await txn.table('profiles').insert({
    'user_id': userId,
    'bio': 'Hello world',
  });
});
// Both inserts committed, or both rolled back if an exception is thrown
```

---

## Safe Transaction Wrapper (sql_lite_builder Helper)

```dart
// db.transactionSafe wraps the standard transaction with better error handling
await db.transactionSafe((txn) async {
  await txn.table('accounts')
      .where('id', WhereOp.eq, fromAccountId)
      .decrement('balance', by: amount);

  await txn.table('accounts')
      .where('id', WhereOp.eq, toAccountId)
      .increment('balance', by: amount);
});
```

If either operation fails, the entire transaction is rolled back automatically.

---

## Transfer Funds with Validation

```dart
Future<void> transferFunds({
  required Database db,
  required int fromId,
  required int toId,
  required double amount,
}) async {
  await db.transaction((txn) async {
    // Check sufficient balance
    final balance = await txn.table('accounts')
        .where('id', WhereOp.eq, fromId)
        .value('balance');

    if ((balance as double) < amount) {
      throw InsufficientFundsException('Balance too low');
    }

    await txn.table('accounts')
        .where('id', WhereOp.eq, fromId)
        .decrement('balance', by: amount);

    await txn.table('accounts')
        .where('id', WhereOp.eq, toId)
        .increment('balance', by: amount);

    await txn.table('transactions').insert({
      'from_account': fromId,
      'to_account': toId,
      'amount': amount,
      'created_at': DateTime.now().toIso8601String(),
    });
  });
}
```

---

## Batch Insert Inside Transaction

```dart
await (db as Database).transaction((txn) async {
  final batch = txn.batch();
  for (final item in items) {
    final compiled = SqlCompiler.compileInsert('inventory', {
      'sku': item.sku,
      'qty': item.quantity,
    });
    batch.rawInsert(compiled.sql, compiled.bindings);
  }
  await batch.commit(noResult: true);
});
```

For simpler batch inserts without transactions, use `QueryBuilder.insertMany()`:

```dart
await db.table('inventory').insertMany(items.map((i) => {
  'sku': i.sku,
  'qty': i.quantity,
}).toList());
```

---

## Read-only Transaction (DEFERRED)

```dart
await (db as Database).transaction((txn) async {
  final users = await txn.table('users').where('is_active', WhereOp.eq, true).get();
  final posts = await txn.table('posts').where('published', WhereOp.eq, true).get();
  // Both reads see a consistent snapshot
}, exclusive: false);
```

---

## Rollback on Condition

```dart
await db.transaction((txn) async {
  final rows = await txn.table('items')
      .where('order_id', WhereOp.eq, orderId)
      .get();

  if (rows.isEmpty) {
    // Throw to trigger rollback
    throw const InvalidQueryStateException('Order has no items');
  }

  await txn.table('orders')
      .where('id', WhereOp.eq, orderId)
      .update({'status': 'confirmed'});
});
```
