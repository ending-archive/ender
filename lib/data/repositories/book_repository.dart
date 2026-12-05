import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_exception.dart';
import '../../core/constants.dart';
import '../models/book.dart';

@immutable
class CatalogResult {
  const CatalogResult(this.books, {required this.fromCache});

  final List<Book> books;

  /// True when the network failed and the last saved catalog was used.
  final bool fromCache;
}

class BookRepository {
  BookRepository({required this._client, required this._prefs, Uri? catalogUrl})
    : _catalogUrl =
          catalogUrl ??
          Uri.parse(AppConstants.baseUrl).resolve(AppConstants.catalogPath);

  static const String _cacheKey = 'catalog_cache_v1';

  final http.Client _client;
  final SharedPreferences _prefs;
  final Uri _catalogUrl;

  Future<CatalogResult> fetchBooks() async {
    try {
      final response = await _client
          .get(_catalogUrl)
          .timeout(AppConstants.catalogTimeout);
      if (response.statusCode != 200) {
        throw AppException('Server responded with ${response.statusCode}.');
      }
      final body = utf8.decode(response.bodyBytes);
      final books = _parse(body);
      try {
        await _prefs.setString(_cacheKey, body);
      } on Object {
        // Caching is best-effort; fresh data is still valid.
      }
      return CatalogResult(books, fromCache: false);
    } on Object catch (error) {
      final cached = _readCache();
      if (cached != null) return CatalogResult(cached, fromCache: true);
      throw AppException(
        'Could not load the library. Check your connection and try again.',
        cause: error,
      );
    }
  }

  List<Book>? _readCache() {
    final raw = _prefs.getString(_cacheKey);
    if (raw == null) return null;
    try {
      return _parse(raw);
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
    for (final item in decoded) {
      if (item is! Map<String, dynamic>) continue;
      try {
        books.add(Book.fromJson(item, baseUri: _catalogUrl));
      } on FormatException {
        // Skip a single malformed entry instead of failing the whole library.
      }
    }
    return books;
  }
}
