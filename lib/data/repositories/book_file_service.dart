import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../core/app_exception.dart';
import '../../core/constants.dart';
import '../models/book.dart';

class BookFileService {
  BookFileService({required this._client});

  static const String _partialSuffix = '.part';

  final http.Client _client;
  final Map<String, Future<File>> _pendingDownloads = {};

  Future<Uint8List> load(Book book) async {
    final file = await _ensureDownloaded(book);
    return file.readAsBytes();
  }

  Future<void> download(Book book) async {
    await _ensureDownloaded(book);
  }

  Future<bool> isDownloaded(Book book) async {
    final file = await _localFile(book, createDirectory: false);
    return await file.exists() && await file.length() > 0;
  }

  Future<File> _ensureDownloaded(Book book) async {
    final file = await _localFile(book);
    final pending = _pendingDownloads[file.path];
    if (pending != null) return pending;

    final download = _downloadToFile(book, file);
    _pendingDownloads[file.path] = download;
    try {
      return await download;
    } finally {
      if (identical(_pendingDownloads[file.path], download)) {
        _pendingDownloads.remove(file.path);
      }
    }
  }

  Future<File> _downloadToFile(Book book, File file) async {
    if (await file.exists() && await file.length() > 0) return file;

    final bytes = await _download(book.fileUrl);
    final temp = File('${file.path}$_partialSuffix');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path);
    await _deleteStaleVariants(book, file);
    return file;
  }

  Future<void> _deleteStaleVariants(Book book, File current) async {
    try {
      final prefix = '${book.id}_';
      final currentName = current.uri.pathSegments.last;

      await for (final entity in current.parent.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (!name.startsWith(prefix)) continue;
        if (name == currentName || name == '$currentName$_partialSuffix') {
          continue;
        }
        try {
          await entity.delete();
        } on FileSystemException {
          // Already gone or locked; the next download will retry the cleanup.
        }
      }
    } on Object {
      // Cleanup is best-effort; the fresh download is already valid.
    }
  }

  Future<void> evict(Book book) async {
    final file = await _localFile(book, createDirectory: false);
    if (await file.exists()) await file.delete();
  }

  Future<int> getStorageUsage() async {
    final directory = await _booksDirectory();
    if (!await directory.exists()) return 0;

    var totalBytes = 0;
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is File && !entity.path.endsWith(_partialSuffix)) {
        totalBytes += await entity.length();
      }
    }
    return totalBytes;
  }

  Future<int> removeDownloads() async {
    final directory = await _booksDirectory();
    if (!await directory.exists()) return 0;

    final hasActiveDownloads = _pendingDownloads.isNotEmpty;
    var removedFiles = 0;
    await for (final entity in directory.list(followLinks: false)) {
      if (hasActiveDownloads && entity.path.endsWith(_partialSuffix)) continue;
      if (entity is File || entity is Link) {
        try {
          await entity.delete();
          removedFiles++;
        } on PathNotFoundException {
          // Already gone, e.g. a download finished and was renamed meanwhile.
        }
      }
    }
    return removedFiles;
  }

  Future<Uint8List> _download(Uri url) async {
    try {
      final response = await _client
          .get(url)
          .timeout(AppConstants.downloadTimeout);
      if (response.statusCode != 200) {
        throw AppException(
          'The book could not be downloaded (HTTP ${response.statusCode}).',
        );
      }
      if (response.bodyBytes.isEmpty) {
        throw const AppException('The downloaded book was empty.');
      }
      return response.bodyBytes;
    } on AppException {
      rethrow;
    } on Object catch (error) {
      throw AppException(
        'The book could not be downloaded. Check your connection and try again.',
        cause: error,
      );
    }
  }

  Future<File> _localFile(Book book, {bool createDirectory = true}) async {
    final directory = await _booksDirectory(create: createDirectory);

    final name = book.fileUrl.pathSegments.isEmpty
        ? 'book'
        : book.fileUrl.pathSegments.last;
    final safeName = _sanitize(name);
    final version = book.version;
    final versionTag = version == null ? '' : 'v${_sanitize(version)}_';
    return File('${directory.path}/${book.id}_$versionTag$safeName');
  }

  static String _sanitize(String value) =>
      value.replaceAll(RegExp(r'[^\w.\-]'), '_');

  Future<Directory> _booksDirectory({bool create = false}) async {
    final root = await getApplicationSupportDirectory();
    final directory = Directory('${root.path}/books');
    if (create) await directory.create(recursive: true);
    return directory;
  }
}
