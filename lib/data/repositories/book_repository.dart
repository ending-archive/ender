import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_exception.dart';
import '../../core/constants.dart';
import '../models/book.dart';

@immutable
class CatalogResult {
  const CatalogResult(this.books, {required this.fromCache});

  final List<Book> books;
  final bool fromCache;
}

class BookRepository {
  BookRepository({
    required this._client,
    required this._prefs,
    Uri? catalogUrl,
    this._cacheDirectory,
  }) : _catalogUrl =
           catalogUrl ??
           Uri.parse(AppConstants.baseUrl).resolve(AppConstants.catalogPath);

  static const String _cacheKey = 'catalog_cache_v1';
  static const int _sharedPreferencesCacheLimitBytes = 256 * 1024;
  static const String _cacheFileName = 'catalog_cache_v1.json';

  final http.Client _client;
  final SharedPreferences _prefs;
  final Directory? _cacheDirectory;
  final Uri _catalogUrl;

  Future<CatalogResult> fetchBooks() async {
    final abortTrigger = Completer<void>();
    var completed = false;
    try {
      final request = http.AbortableRequest(
        'GET',
        _catalogUrl,
        abortTrigger: abortTrigger.future,
      );
      final response = await _client
          .send(request)
          .timeout(AppConstants.catalogIdleTimeout);
      if (response.statusCode != 200) {
        await response.stream.listen(null).cancel();
        throw AppException('Server responded with ${response.statusCode}.');
      }
      final bodyBytes = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(
        AppConstants.catalogIdleTimeout,
      )) {
        bodyBytes.add(chunk);
      }
      final responseBytes = bodyBytes.takeBytes();
      final body = utf8.decode(responseBytes);
      final books = _parse(body);
      completed = true;
      if (books.isNotEmpty) {
        try {
          if (responseBytes.length > _sharedPreferencesCacheLimitBytes) {
            await _writeFileCache(body);
            await _prefs.remove(_cacheKey);
          } else {
            final file = await _catalogCacheFile();
            if (await file.exists()) await file.delete();
            await _prefs.setString(_cacheKey, body);
          }
        } on Object {
          // Caching is best-effort; fresh data is still valid.
        }
      }
      return CatalogResult(books, fromCache: false);
    } on Object catch (error) {
      final cached = await _readCache();
      if (cached != null) return CatalogResult(cached, fromCache: true);
      throw AppException(
        'Could not load the library. Check your connection and try again.',
        cause: error,
      );
    } finally {
      if (!completed) abortTrigger.complete();
    }
  }

  Future<List<Book>?> _readCache() async {
    try {
      final file = await _catalogCacheFile();
      if (await file.exists()) {
        final books = _parseCache(await file.readAsString());
        if (books != null) return books;
      }
    } on Object catch (error) {
      debugPrint('Could not read catalog file cache: $error');
    }

    final raw = _prefs.getString(_cacheKey);
    if (raw == null) return null;
    return _parseCache(raw);
  }

  List<Book>? _parseCache(String raw) {
    try {
      final books = _parse(raw);
      return books.isEmpty ? null : books;
    } on FormatException {
      return null;
    }
  }

  List<Book> _parse(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! List) {
      throw const FormatException('Catalog must be a JSON array');
    }

    final books = <Book>[];
    final ids = <int>{};
    for (final item in decoded) {
      if (item is! Map<String, dynamic>) continue;
      try {
        final book = Book.fromJson(item, baseUri: _catalogUrl);
        if (ids.add(book.id)) books.add(book);
      } on FormatException {
        // Skip a single malformed entry instead of failing the whole library.
      }
    }
    return books;
  }

  Future<File> _catalogCacheFile() async {
    final directory = _cacheDirectory ?? await getApplicationSupportDirectory();
    return File('${directory.path}/$_cacheFileName');
  }

  Future<void> _writeFileCache(String body) async {
    final file = await _catalogCacheFile();
    await file.parent.create(recursive: true);

    final temporary = File(
      '${file.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.part',
    );
    try {
      await temporary.writeAsString(body, flush: true);
      await temporary.rename(file.path);
    } catch (error, stackTrace) {
      if (await temporary.exists()) await temporary.delete();
      Error.throwWithStackTrace(error, stackTrace);
    }
  }
}
