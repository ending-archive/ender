import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../core/app_exception.dart';
import '../../core/constants.dart';
import '../models/book.dart';

/// Downloads book files once and serves them from local storage afterwards,
/// so opened books work offline.
class BookFileService {
  BookFileService({required this._client});

  final http.Client _client;

  Future<Uint8List> load(Book book) async {
    final file = await _localFile(book);

    if (await file.exists()) {
      final cached = await file.readAsBytes();
      if (cached.isNotEmpty) return cached;
    }

    final bytes = await _download(book.fileUrl);

    // Write to a temp file first so an interrupted write never leaves a
    // truncated book behind.
    final temp = File('${file.path}.part');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path);
    return bytes;
  }

  /// Deletes the local copy (used when a cached file turns out to be corrupt).
  Future<void> evict(Book book) async {
    final file = await _localFile(book);
    if (await file.exists()) await file.delete();
  }

  /// Returns the total size of completed downloads in bytes.
  Future<int> getStorageUsage() async {
    final directory = await _booksDirectory();
    if (!await directory.exists()) return 0;

    var totalBytes = 0;
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is File && !entity.path.endsWith('.part')) {
        totalBytes += await entity.length();
      }
    }
    return totalBytes;
  }

  /// Removes cached download files and returns the number of files removed.
  Future<int> removeDownloads() async {
    final directory = await _booksDirectory();
    if (!await directory.exists()) return 0;

    var removedFiles = 0;
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is File || entity is Link) {
        await entity.delete();
        removedFiles++;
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

  Future<File> _localFile(Book book) async {
    final directory = await _booksDirectory(create: true);

    final name = book.fileUrl.pathSegments.isEmpty
        ? 'book'
        : book.fileUrl.pathSegments.last;
    final safeName = name.replaceAll(RegExp(r'[^\w.\-]'), '_');
    return File('${directory.path}/${book.id}_$safeName');
  }

  Future<Directory> _booksDirectory({bool create = false}) async {
    final root = await getApplicationSupportDirectory();
    final directory = Directory('${root.path}/books');
    if (create) await directory.create(recursive: true);
    return directory;
  }
}
