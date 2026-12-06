import 'dart:convert';
import 'dart:io';

import 'package:ender/core/app_exception.dart';
import 'package:ender/data/repositories/book_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const catalogUrl = 'https://example.com/books.json';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('keeps only the first valid book for each ID', () async {
    final prefs = await SharedPreferences.getInstance();
    final repository = BookRepository(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode([
            _book(1, title: 'First'),
            _book(1, title: 'Duplicate'),
            _book(2, title: 'Second'),
          ]),
          200,
        ),
      ),
      prefs: prefs,
      catalogUrl: Uri.parse(catalogUrl),
    );

    final result = await repository.fetchBooks();

    expect(result.books.map((book) => book.id), [1, 2]);
    expect(result.books.first.title, 'First');
  });

  test('does not cache an empty catalog', () async {
    final prefs = await SharedPreferences.getInstance();
    final repository = BookRepository(
      client: MockClient((_) async => http.Response('[]', 200)),
      prefs: prefs,
      catalogUrl: Uri.parse(catalogUrl),
    );

    final result = await repository.fetchBooks();

    expect(result.books, isEmpty);
    expect(prefs.getString('catalog_cache_v1'), isNull);
  });

  test('does not cache a catalog with no valid books', () async {
    final prefs = await SharedPreferences.getInstance();
    final repository = BookRepository(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode([
            {'id': 1},
          ]),
          200,
        ),
      ),
      prefs: prefs,
      catalogUrl: Uri.parse(catalogUrl),
    );

    final result = await repository.fetchBooks();

    expect(result.books, isEmpty);
    expect(prefs.getString('catalog_cache_v1'), isNull);
  });

  test('ignores a cached catalog with no valid books', () async {
    SharedPreferences.setMockInitialValues({'catalog_cache_v1': '[]'});
    final prefs = await SharedPreferences.getInstance();
    final cacheDirectory = await Directory.systemTemp.createTemp(
      'ender-catalog-cache-',
    );
    addTearDown(() => cacheDirectory.delete(recursive: true));
    final repository = BookRepository(
      client: MockClient((_) async => http.Response('', 500)),
      prefs: prefs,
      catalogUrl: Uri.parse(catalogUrl),
      cacheDirectory: cacheDirectory,
    );

    await expectLater(repository.fetchBooks(), throwsA(isA<AppException>()));
  });

  test('stores large catalogs in a file and reads them as fallback', () async {
    final prefs = await SharedPreferences.getInstance();
    final cacheDirectory = await Directory.systemTemp.createTemp(
      'ender-catalog-cache-',
    );
    addTearDown(() => cacheDirectory.delete(recursive: true));

    final body = jsonEncode([
      {..._book(1), 'unused': 'x' * (300 * 1024)},
    ]);
    final repository = BookRepository(
      client: MockClient((_) async => http.Response(body, 200)),
      prefs: prefs,
      catalogUrl: Uri.parse(catalogUrl),
      cacheDirectory: cacheDirectory,
    );

    final result = await repository.fetchBooks();

    expect(result.books, hasLength(1));
    expect(prefs.getString('catalog_cache_v1'), isNull);
    expect(
      await File('${cacheDirectory.path}/catalog_cache_v1.json').readAsString(),
      body,
    );

    final fallbackRepository = BookRepository(
      client: MockClient((_) async => http.Response('', 500)),
      prefs: prefs,
      catalogUrl: Uri.parse(catalogUrl),
      cacheDirectory: cacheDirectory,
    );
    final cached = await fallbackRepository.fetchBooks();

    expect(cached.fromCache, isTrue);
    expect(cached.books.single.id, 1);
  });
}

Map<String, Object> _book(int id, {String title = 'Book'}) => {
  'id': id,
  'title': title,
  'file': 'books/$id.epub',
};
