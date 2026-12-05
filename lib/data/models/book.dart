import 'package:flutter/foundation.dart';

enum BookFormat {
  epub,
  txt,
  unsupported;

  static BookFormat fromPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.epub')) return BookFormat.epub;
    if (lower.endsWith('.txt')) return BookFormat.txt;
    return BookFormat.unsupported;
  }
}

@immutable
class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.added,
    required this.fileUrl,
    this.coverUrl,
  });

  final int id;
  final String title;
  final String author;
  final String added;
  final Uri fileUrl;
  final Uri? coverUrl;

  BookFormat get format => BookFormat.fromPath(fileUrl.path);

  /// Builds a [Book], resolving relative `cover` / `file` paths against
  /// [baseUri]. Throws [FormatException] for malformed entries.
  factory Book.fromJson(Map<String, dynamic> json, {required Uri baseUri}) {
    final id = json['id'];
    final title = json['title'];
    final file = json['file'];
    if (id is! int ||
        title is! String ||
        title.trim().isEmpty ||
        file is! String ||
        file.trim().isEmpty) {
      throw const FormatException('Malformed book entry');
    }
    final cover = json['cover'];

    return Book(
      id: id,
      title: title.trim(),
      author: _string(json['author'], fallback: 'Unknown author'),
      added: _string(json['added']),
      fileUrl: baseUri.resolve(file.trim()),
      coverUrl: cover is String && cover.trim().isNotEmpty
          ? baseUri.resolve(cover.trim())
          : null,
    );
  }

  static String _string(Object? value, {String fallback = ''}) {
    return value is String && value.trim().isNotEmpty ? value.trim() : fallback;
  }
}
