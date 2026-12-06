import 'dart:io';

import 'package:ender/data/models/book.dart';
import 'package:ender/data/repositories/parsed_book_cache.dart';
import 'package:flutter_test/flutter_test.dart';

import '../models/parsed_book_test.dart' show sampleParsedBook;

Book _book({int id = 1, String? version = '2'}) => Book(
  id: id,
  title: 'Title',
  author: 'Author',
  added: '2024-01-01',
  fileUrl: Uri.parse('https://example.com/$id.epub'),
  version: version,
);

void main() {
  late Directory root;
  late ParsedBookCache cache;

  Directory cacheDirectory() => Directory('${root.path}/parsed_books');
  List<File> cacheFiles() =>
      cacheDirectory().listSync().whereType<File>().toList();

  setUp(() {
    root = Directory.systemTemp.createTempSync('parsed_cache_test');
    cache = ParsedBookCache(supportDirectory: () async => root);
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('returns what was written', () async {
    await cache.write(_book(), sampleParsedBook);

    final restored = await cache.read(_book());

    expect(restored, isNotNull);
    expect(restored!.toJson(), sampleParsedBook.toJson());
  });

  test('misses for a book that was never cached', () async {
    expect(await cache.read(_book()), isNull);
  });

  test('misses when the book version changed', () async {
    await cache.write(_book(version: '2'), sampleParsedBook);

    expect(await cache.read(_book(version: '3')), isNull);
  });

  test('misses when the parser version changed', () async {
    await cache.write(_book(), sampleParsedBook);
    final newerParser = ParsedBookCache(
      supportDirectory: () async => root,
      parserVersion: 99,
    );

    expect(await newerParser.read(_book()), isNull);
  });

  test('writing a new version removes the old entry of the same book', () async {
    await cache.write(_book(version: '2'), sampleParsedBook);
    await cache.write(_book(version: '3'), sampleParsedBook);
    await cache.write(_book(id: 10, version: '1'), sampleParsedBook);

    final names = cacheFiles().map((f) => f.uri.pathSegments.last).toList()
      ..sort();
    expect(names, hasLength(2));
    expect(names.any((n) => n.startsWith('1_v3_')), isTrue);
    expect(names.any((n) => n.startsWith('10_')), isTrue);
  });

  test('discards a corrupt entry', () async {
    await cache.write(_book(), sampleParsedBook);
    for (final file in cacheFiles()) {
      file.writeAsStringSync('not json');
    }

    expect(await cache.read(_book()), isNull);
    expect(cacheFiles(), isEmpty);
  });

  test('evict removes only the given book', () async {
    await cache.write(_book(id: 1), sampleParsedBook);
    await cache.write(_book(id: 10), sampleParsedBook);

    await cache.evict(1);

    expect(await cache.read(_book(id: 1)), isNull);
    expect(await cache.read(_book(id: 10)), isNotNull);
  });

  test('clear removes everything and usage reflects it', () async {
    await cache.write(_book(), sampleParsedBook);
    expect(await cache.usage(), greaterThan(0));

    await cache.clear();

    expect(await cache.usage(), 0);
    expect(await cache.read(_book()), isNull);
  });
}
