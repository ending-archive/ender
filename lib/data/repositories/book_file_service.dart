import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../core/app_exception.dart';
import '../../core/constants.dart';
import '../models/book.dart';
import 'parsed_book_cache.dart';

/// Reports download progress. [total] is null when the server does not send a
/// usable content length.
typedef DownloadProgress = void Function(int received, int? total);

class BookFileService {
  BookFileService({
    required this._client,
    ParsedBookCache? parsedCache,
    Future<Directory> Function()? supportDirectory,
    Duration connectTimeout = AppConstants.connectTimeout,
    Duration idleTimeout = AppConstants.idleTimeout,
  }) : _parsedCache = parsedCache,
       _supportDirectory = supportDirectory ?? getApplicationSupportDirectory,
       _connectTimeout = connectTimeout,
       _idleTimeout = idleTimeout;

  static const String _partialSuffix = '.part';

  final http.Client _client;
  final ParsedBookCache? _parsedCache;
  final Future<Directory> Function() _supportDirectory;
  final Duration _connectTimeout;
  final Duration _idleTimeout;
  final Map<String, Future<File>> _pendingDownloads = {};

  /// Returns the book's bytes, downloading it first if needed.
  ///
  /// If the same book is already being downloaded, this joins that download
  /// and [onProgress] is not called.
  Future<Uint8List> load(Book book, {DownloadProgress? onProgress}) async {
    final file = await _ensureDownloaded(book, onProgress);
    return file.readAsBytes();
  }

  /// Downloads the book if it is not stored on this device yet.
  Future<void> download(Book book, {DownloadProgress? onProgress}) async {
    await _ensureDownloaded(book, onProgress);
  }

  Future<bool> isDownloaded(Book book) async {
    final file = await _localFile(book, createDirectory: false);
    return await file.exists() && await file.length() > 0;
  }

  Future<File> _ensureDownloaded(
    Book book,
    DownloadProgress? onProgress,
  ) async {
    final file = await _localFile(book);
    final pending = _pendingDownloads[file.path];
    if (pending != null) return pending;

    final download = _downloadToFile(book, file, onProgress);
    _pendingDownloads[file.path] = download;
    try {
      return await download;
    } finally {
      if (identical(_pendingDownloads[file.path], download)) {
        _pendingDownloads.remove(file.path);
      }
    }
  }

  Future<File> _downloadToFile(
    Book book,
    File file,
    DownloadProgress? onProgress,
  ) async {
    if (await file.exists() && await file.length() > 0) return file;

    final temp = File('${file.path}$_partialSuffix');
    try {
      await _download(book.fileUrl, temp, onProgress);
      await temp.rename(file.path);
    } on Object {
      await _deleteQuietly(temp);
      rethrow;
    }
    // Anything parsed from an older copy of this book is now out of date.
    await _parsedCache?.evict(book.id);
    await _deleteStaleVariants(book, file);
    return file;
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on Object {
      // Best effort; a leftover .part file is overwritten by the next try.
    }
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
    await _parsedCache?.evict(book.id);
  }

  Future<int> getStorageUsage() async {
    var totalBytes = (await _parsedCache?.usage()) ?? 0;
    final directory = await _booksDirectory();
    if (!await directory.exists()) return totalBytes;

    await for (final entity in directory.list(followLinks: false)) {
      if (entity is File && !entity.path.endsWith(_partialSuffix)) {
        totalBytes += await entity.length();
      }
    }
    return totalBytes;
  }

  Future<int> removeDownloads() async {
    // Parsed copies are derived from the downloads, so they go too.
    await _parsedCache?.clear();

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

  /// Streams [url] into [target] without holding the whole book in memory.
  ///
  /// Fails if the server does not answer within the connect timeout, or if
  /// the stream goes quiet for longer than the idle timeout. The caller is
  /// responsible for deleting [target] when this throws.
  Future<void> _download(
    Uri url,
    File target,
    DownloadProgress? onProgress,
  ) async {
    IOSink? sink;
    try {
      final response = await _client
          .send(http.Request('GET', url))
          .timeout(_connectTimeout);
      if (response.statusCode != 200) {
        // Release the connection without reading the error body.
        await response.stream.listen(null).cancel();
        throw AppException(
          'The book could not be downloaded (HTTP ${response.statusCode}).',
        );
      }

      final total = response.contentLength;
      sink = target.openWrite();
      var received = 0;
      await for (final chunk in response.stream.timeout(_idleTimeout)) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (received == 0) {
        throw const AppException('The downloaded book was empty.');
      }
    } on AppException {
      rethrow;
    } on Object catch (error) {
      throw AppException(
        'The book could not be downloaded. Check your connection and try again.',
        cause: error,
      );
    } finally {
      final open = sink;
      if (open != null) {
        try {
          await open.close();
        } on Object {
          // The original error (if any) is what matters.
        }
      }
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
    final root = await _supportDirectory();
    final directory = Directory('${root.path}/books');
    if (create) await directory.create(recursive: true);
    return directory;
  }
}
