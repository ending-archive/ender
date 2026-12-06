import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../core/app_exception.dart';
import '../../core/constants.dart';
import '../models/book.dart';
import '../models/parsed_book.dart';

typedef DownloadProgressCallback = void Function(
  int receivedBytes,
  int? totalBytes,
);

class BookFileService {
  BookFileService({required this._client});

  static const String _partialSuffix = '.part';

  final http.Client _client;
  final Map<String, Future<File>> _pendingDownloads = {};
  final Map<String, List<DownloadProgressCallback>> _progressListeners = {};

  Future<Uint8List> load(Book book) async {
    final file = await _ensureDownloaded(book);
    return file.readAsBytes();
  }

  Future<ParsedBook?> loadParsedBook(
    Book book, {
    required int parserVersion,
  }) async {
    final cache = await _parsedCacheFile(book, parserVersion);
    if (await cache.exists()) {
      final String raw;
      try {
        raw = utf8.decode(gzip.decode(await cache.readAsBytes()));
      } on FormatException {
        debugPrint('Ignoring malformed parsed-book cache: ${cache.path}');
        return null;
      }
      return _decodeParsedBook(raw, cache);
    }

    final legacyCache = await _legacyParsedCacheFile(book, parserVersion);
    if (!await legacyCache.exists()) return null;

    final parsed = _decodeParsedBook(
      await legacyCache.readAsString(),
      legacyCache,
    );
    if (parsed != null) {
      await saveParsedBook(book, parsed, parserVersion: parserVersion);
    }
    return parsed;
  }

  ParsedBook? _decodeParsedBook(String raw, File cache) {
    final ParsedBook? parsed;
    try {
      parsed = ParsedBook.tryFromJson(jsonDecode(raw));
    } on FormatException {
      debugPrint('Ignoring malformed parsed-book cache: ${cache.path}');
      return null;
    }
    if (parsed == null) {
      debugPrint('Ignoring invalid parsed-book cache: ${cache.path}');
    }
    return parsed;
  }

  Future<void> saveParsedBook(
    Book book,
    ParsedBook parsed, {
    required int parserVersion,
  }) async {
    final cache = await _parsedCacheFile(book, parserVersion);
    final legacyCache = await _legacyParsedCacheFile(book, parserVersion);
    await cache.parent.create(recursive: true);
    final temporary = File(
      '${cache.path}.$pid.${DateTime.now().microsecondsSinceEpoch}$_partialSuffix',
    );
    try {
      await temporary.writeAsBytes(
        gzip.encode(utf8.encode(jsonEncode(parsed.toJson()))),
        flush: true,
      );
      if (await cache.exists()) await cache.delete();
      await temporary.rename(cache.path);
      if (await legacyCache.exists()) await legacyCache.delete();
    } catch (error, stackTrace) {
      if (await temporary.exists()) await temporary.delete();
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<void> download(
    Book book, {
    DownloadProgressCallback? onProgress,
  }) async {
    await _ensureDownloaded(book, onProgress: onProgress);
  }

  Future<bool> isDownloaded(Book book) async {
    final file = await _localFile(book, createDirectory: false);
    return await file.exists() && await file.length() > 0;
  }

  Future<File> _ensureDownloaded(
    Book book, {
    DownloadProgressCallback? onProgress,
  }) async {
    final file = await _localFile(book);
    final pending = _pendingDownloads[file.path];
    if (pending != null) {
      if (onProgress != null) {
        _progressListeners[file.path]?.add(onProgress);
      }
      try {
        return await pending;
      } finally {
        if (onProgress != null) {
          _progressListeners[file.path]?.remove(onProgress);
        }
      }
    }

    final listeners = <DownloadProgressCallback>[];
    if (onProgress != null) listeners.add(onProgress);
    _progressListeners[file.path] = listeners;
    final download = _downloadToFile(book, file);
    _pendingDownloads[file.path] = download;
    try {
      return await download;
    } finally {
      _progressListeners.remove(file.path);
      if (identical(_pendingDownloads[file.path], download)) {
        _pendingDownloads.remove(file.path);
      }
    }
  }

  Future<File> _downloadToFile(Book book, File file) async {
    if (await file.exists() && await file.length() > 0) return file;

    final temp = File('${file.path}$_partialSuffix');
    try {
      await _download(book.fileUrl, temp, file.path);
      await temp.rename(file.path);
      await _deleteStaleVariants(book, file);
      return file;
    } catch (error, stackTrace) {
      if (await temp.exists()) await temp.delete();
      Error.throwWithStackTrace(error, stackTrace);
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

  Future<void> _download(Uri url, File file, String filePath) async {
    final abortTrigger = Completer<void>();
    var completed = false;
    try {
      final request = http.AbortableRequest(
        'GET',
        url,
        abortTrigger: abortTrigger.future,
      );
      final response = await _client
          .send(request)
          .timeout(AppConstants.downloadIdleTimeout);
      if (response.statusCode != 200) {
        await response.stream.listen(null).cancel();
        throw AppException(
          'The book could not be downloaded (HTTP ${response.statusCode}).',
        );
      }

      var receivedBytes = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in response.stream.timeout(
          AppConstants.downloadIdleTimeout,
        )) {
          sink.add(chunk);
          receivedBytes += chunk.length;
          for (final listener
              in _progressListeners[filePath]?.toList() ??
                  const <DownloadProgressCallback>[]) {
            listener(receivedBytes, response.contentLength);
          }
        }
      } finally {
        await sink.close();
      }

      if (receivedBytes == 0) {
        throw const AppException('The downloaded book was empty.');
      }

      completed = true;
    } on AppException {
      rethrow;
    } on Object catch (error) {
      throw AppException(
        'The book could not be downloaded. Check your connection and try again.',
        cause: error,
      );
    } finally {
      if (!completed) abortTrigger.complete();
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

  Future<File> _parsedCacheFile(Book book, int parserVersion) async {
    final directory = await _booksDirectory();
    final versionKey = book.version == null
        ? 'unversioned'
        : 'v${Uri.encodeComponent(book.version!)}';
    return File(
      '${directory.path}/${book.id}_$versionKey.parsed-v$parserVersion.json.gz',
    );
  }

  Future<File> _legacyParsedCacheFile(Book book, int parserVersion) async {
    final directory = await _booksDirectory();
    final versionKey = book.version == null
        ? 'unversioned'
        : 'v${Uri.encodeComponent(book.version!)}';
    return File(
      '${directory.path}/${book.id}_$versionKey.parsed-v$parserVersion.json',
    );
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
