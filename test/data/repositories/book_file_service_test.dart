import 'dart:io';

import 'package:ender/core/app_exception.dart';
import 'package:ender/data/models/book.dart';
import 'package:ender/data/repositories/book_file_service.dart';
import 'package:ender/data/repositories/parsed_book_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../models/parsed_book_test.dart' show sampleParsedBook;

final Book _book = Book(
  id: 1,
  title: 'Title',
  author: 'Author',
  added: '2024-01-01',
  fileUrl: Uri.parse('https://example.com/one.epub'),
);

void main() {
  late Directory root;

  List<File> storedFiles() {
    final directory = Directory('${root.path}/books');
    if (!directory.existsSync()) return const [];
    return directory.listSync().whereType<File>().toList();
  }

  BookFileService serviceFor(
    Stream<List<int>> Function() body, {
    int status = 200,
    int? contentLength,
    Duration idleTimeout = const Duration(seconds: 5),
    ParsedBookCache? parsedCache,
  }) {
    return BookFileService(
      client: MockClient.streaming(
        (request, _) async =>
            http.StreamedResponse(body(), status, contentLength: contentLength),
      ),
      supportDirectory: () async => root,
      idleTimeout: idleTimeout,
      parsedCache: parsedCache,
    );
  }

  setUp(() => root = Directory.systemTemp.createTempSync('file_service_test'));
  tearDown(() => root.deleteSync(recursive: true));

  test('streams the body to disk and reports progress', () async {
    final progress = <String>[];
    final service = serviceFor(
      () => Stream.fromIterable([
        [1, 2, 3],
        [4, 5],
      ]),
      contentLength: 5,
    );

    await service.download(
      _book,
      onProgress: (received, total) => progress.add('$received/$total'),
    );

    expect(progress, ['3/5', '5/5']);
    final files = storedFiles();
    expect(files, hasLength(1));
    expect(files.single.path.endsWith('.part'), isFalse);
    expect(files.single.readAsBytesSync(), [1, 2, 3, 4, 5]);
    expect(await service.isDownloaded(_book), isTrue);
  });

  test('fails on an HTTP error and leaves nothing behind', () async {
    final service = serviceFor(() => Stream.value([1]), status: 404);

    await expectLater(service.download(_book), throwsA(isA<AppException>()));
    expect(storedFiles(), isEmpty);
  });

  test('fails on an empty body and leaves nothing behind', () async {
    final service = serviceFor(() => const Stream<List<int>>.empty());

    await expectLater(service.download(_book), throwsA(isA<AppException>()));
    expect(storedFiles(), isEmpty);
  });

  test('removes the partial file when the stream fails midway', () async {
    final service = serviceFor(() async* {
      yield [1, 2];
      throw const SocketException('connection lost');
    });

    await expectLater(service.download(_book), throwsA(isA<AppException>()));
    expect(storedFiles(), isEmpty);
  });

  test('gives up when the stream stalls for longer than the idle timeout', () {
    final service = serviceFor(() async* {
      yield [1];
      await Future<void>.delayed(const Duration(seconds: 3));
      yield [2];
    }, idleTimeout: const Duration(milliseconds: 100));

    return expectLater(
      service.download(_book),
      throwsA(isA<AppException>()),
    ).then((_) => expect(storedFiles(), isEmpty));
  });

  test('a slow but steady download is not cut off', () async {
    final service = serviceFor(() async* {
      for (var i = 0; i < 4; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        yield [i];
      }
    }, idleTimeout: const Duration(milliseconds: 200));

    await service.download(_book);

    expect(storedFiles().single.readAsBytesSync(), [0, 1, 2, 3]);
  });

  test('evicting or removing downloads also drops the parsed cache', () async {
    final cache = ParsedBookCache(supportDirectory: () async => root);
    final service = serviceFor(
      () => Stream.value([1, 2, 3]),
      parsedCache: cache,
    );
    await service.download(_book);

    await cache.write(_book, sampleParsedBook);
    await service.evict(_book);
    expect(await cache.read(_book), isNull);

    await cache.write(_book, sampleParsedBook);
    await service.removeDownloads();
    expect(await cache.read(_book), isNull);
    expect(storedFiles(), isEmpty);
  });
}
