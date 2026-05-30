import 'package:sql_lite_builder/sql_lite_builder.dart';

/// Post model — maps to the `posts` table.
class Post {
  final int id;
  final int userId;
  final String title;
  final String? content;
  final int views;
  final bool published;
  final DateTime createdAt;

  /// Populated when fetched via JOIN with users table.
  final String? authorName;

  const Post({
    required this.id,
    required this.userId,
    required this.title,
    this.content,
    required this.views,
    required this.published,
    required this.createdAt,
    this.authorName,
  });

  factory Post.fromMap(Map<String, dynamic> map) => Post(
        id: map['id'] as int,
        userId: map['user_id'] as int,
        title: map['title'] as String,
        content: map['content'] as String?,
        views: map['views'] as int? ?? 0,
        published: TypeConverter.toBool(map['published']) ?? false,
        createdAt: TypeConverter.toDateTime(map['created_at']) ?? DateTime.now(),
        authorName: map['author_name'] as String?,
      );

  Map<String, dynamic> toInsertMap() => {
        'user_id': userId,
        'title': title,
        'content': content,
        'views': views,
        'published': published,
        'created_at': createdAt.toUtc().toIso8601String(),
      };

  @override
  String toString() =>
      'Post($id: "$title" by user $userId, views: $views)';
}
