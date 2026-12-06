import 'dart:convert';

import 'package:ender/core/app_exception.dart';
import 'package:ender/data/repositories/book_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object> _entry(int id, String title) => {
  'id': id,
  'title': title,
  'file': '$id.epub',
};

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  BookRepository repositoryReturning(Object body, {int status = 200}) {
    return BookRepository(
      client: MockClient(
        (_) async => http.Response(jsonEncode(body), status),
      ),
      prefs: prefs,
      catalogUrl: Uri.parse('https://example.com/books.json'),
    );
  }

  test('keeps only the first entry for a duplicated id', () async {
    final result = await repositoryReturning([
      _entry(1, 'First'),
      _entry(2, 'Other'),
      _entry(1, 'Duplicate'),
    ]).fetchBooks();

    expect(result.books.map((book) => book.id), [1, 2]);
    expect(result.books.first.title, 'First');
  });

  test('an empty catalog does not replace a good cache', () async {
    await repositoryReturning([_entry(1, 'One')]).fetchBooks();

    final empty = await repositoryReturning(<Object>[]).fetchBooks();
    expect(empty.books, isEmpty);
    expect(empty.fromCache, isFalse);

    final offline = await repositoryReturning(
      <Object>[],
      status: 500,
    ).fetchBooks();
    expect(offline.fromCache, isTrue);
    expect(offline.books.map((book) => book.id), [1]);
  });

  test('a catalog with no valid entries falls back to the cache', () async {
    await repositoryReturning([_entry(1, 'One')]).fetchBooks();

    final result = await repositoryReturning([
      {'id': 'not-an-int', 'title': 'Broken', 'file': 'x.epub'},
      {'id': 2, 'title': '', 'file': 'y.epub'},
    ]).fetchBooks();

    expect(result.fromCache, isTrue);
    expect(result.books.map((book) => book.id), [1]);
  });

  test('a catalog with no valid entries and no cache is an error', () async {
    final repository = repositoryReturning([
      {'id': 'not-an-int', 'title': 'Broken', 'file': 'x.epub'},
    ]);

    await expectLater(repository.fetchBooks(), throwsA(isA<AppException>()));
    expect(prefs.getString('catalog_cache_v1'), isNull);
  });
}
