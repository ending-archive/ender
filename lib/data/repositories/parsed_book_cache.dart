import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path_provider/path_provider.dart';

import '../models/book.dart';
import '../models/parsed_book.dart';
import '../parser/book_parser.dart';

/// Stores parsed books on disk so reopening one skips the (slow) parse.
///
/// An entry is only used when it was made from the same book version and by
/// the same [BookParser.version]; anything else is discarded. All operations
/// are best effort: a failure is treated as a cache miss and never surfaces.
class ParsedBookCache {
  ParsedBookCache({
    Future<Directory> Function()? supportDirectory,
    int parserVersion = BookParser.version,
  }) : _supportDirectory = supportDirectory ?? getApplicationSupportDirectory,
       _parserVersion = parserVersion;

  static const String _tempSuffix = '.tmp';

  final Future<Directory> Function() _supportDirectory;
  final int _parserVersion;

  /// Returns the cached parse of [book], or null on a miss.
  Future<ParsedBook?> read(Book book) async {
    try {
      final file = await _file(book, create: false);
      if (!await file.exists()) return null;

      final parsed = await _decodeInIsolate(
        file.path,
        _parserVersion,
        book.version,
      );
      if (parsed == null) await _deleteQuietly(file);
      return parsed;
    } on Object {
      return null;
    }
  }

  /// Saves [parsed] as the cached parse of [book], replacing older entries
  /// for the same book.
  Future<void> write(Book book, ParsedBook parsed) async {
    File? temp;
    try {
      final file = await _file(book, create: true);
      temp = File('${file.path}$_tempSuffix');
      await _encodeInIsolate(temp.path, parsed, _parserVersion, book.version);
      await temp.rename(file.path);
      await _deleteEntries(book.id, keepName: _name(file));
    } on Object {
      if (temp != null) await _deleteQuietly(temp);
    }
  }

  /// Removes every cached entry of the book with [bookId].
  Future<void> evict(int bookId) => _deleteEntries(bookId);

  /// Removes every cached entry.
  Future<void> clear() async {
    try {
      final directory = await _directory(create: false);
      if (!await directory.exists()) return;
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is File) await _deleteQuietly(entity);
      }
    } on Object {
      // Best effort.
    }
  }

  /// Total size in bytes of the cached entries.
  Future<int> usage() async {
    try {
      final directory = await _directory(create: false);
      if (!await directory.exists()) return 0;
      var total = 0;
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is File && !entity.path.endsWith(_tempSuffix)) {
          total += await entity.length();
        }
      }
      return total;
    } on Object {
      return 0;
    }
  }

  Future<void> _deleteEntries(int bookId, {String? keepName}) async {
    try {
      final directory = await _directory(create: false);
      if (!await directory.exists()) return;
      final prefix = '${bookId}_';
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = _name(entity);
        if (!name.startsWith(prefix)) continue;
        if (name == keepName || name == '$keepName$_tempSuffix') continue;
        await _deleteQuietly(entity);
      }
    } on Object {
      // Best effort.
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on Object {
      // Best effort.
    }
  }

  String _name(File file) => file.uri.pathSegments.last;

  Future<File> _file(Book book, {required bool create}) async {
    final directory = await _directory(create: create);
    final version = book.version;
    final versionTag = version == null ? '' : 'v${_sanitize(version)}_';
    final name = '${book.id}_${versionTag}p$_parserVersion.json';
    return File('${directory.path}/$name');
  }

  Future<Directory> _directory({required bool create}) async {
    final root = await _supportDirectory();
    final directory = Directory('${root.path}/parsed_books');
    if (create) await directory.create(recursive: true);
    return directory;
  }

  static String _sanitize(String value) =>
      value.replaceAll(RegExp(r'[^\w.\-]'), '_');
}

/// Bump if the layout of the cache file itself changes.
const int _formatVersion = 1;

// The isolate entry points are top-level functions whose closures capture
// only plain values, so nothing but data is sent between isolates.

Future<ParsedBook?> _decodeInIsolate(
  String path,
  int parserVersion,
  String? bookVersion,
) {
  return Isolate.run(() => _decodeFile(path, parserVersion, bookVersion));
}

ParsedBook? _decodeFile(String path, int parserVersion, String? bookVersion) {
  try {
    final decoded = jsonDecode(File(path).readAsStringSync());
    if (decoded is! Map) return null;
    if (decoded['format'] != _formatVersion ||
        decoded['parser'] != parserVersion ||
        decoded['book'] != bookVersion) {
      return null;
    }
    return ParsedBook.fromJson(decoded['data']);
  } on Object {
    return null;
  }
}

Future<void> _encodeInIsolate(
  String path,
  ParsedBook parsed,
  int parserVersion,
  String? bookVersion,
) {
  return Isolate.run(() {
    final json = jsonEncode({
      'format': _formatVersion,
      'parser': parserVersion,
      'book': bookVersion,
      'data': parsed.toJson(),
    });
    File(path).writeAsStringSync(json, flush: true);
  });
}
