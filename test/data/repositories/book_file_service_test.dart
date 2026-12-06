import 'dart:convert';
import 'dart:io';

import 'package:ender/data/models/book.dart';
import 'package:ender/data/models/parsed_book.dart';
import 'package:ender/data/repositories/book_file_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory supportDirectory;
  late http.Client client;
  late BookFileService files;
  late http.Response response;
  late int requestCount;
  final book = Book(
    id: 1,
    title: 'A Book',
    author: 'An Author',
    added: '',
    fileUrl: Uri.parse('https://example.com/book.epub'),
  );
  const blockText = 'Repeated book text in each block.';
  final parsed = ParsedBook(
    title: 'A Book',
    blocks: List.generate(
      12,
      (index) => Block(
        type: BlockType.paragraph,
        runs: [TextRun(blockText)],
        startChar: index * blockText.length,
        length: blockText.length,
      ),
    ),
    toc: const [],
    totalChars: 12 * blockText.length,
  );

  setUp(() async {
    supportDirectory = await Directory.systemTemp.createTemp(
      'ender-book-files-',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          expect(call.method, 'getApplicationSupportDirectory');
          return supportDirectory.path;
        });
    response = http.Response('', 500);
    requestCount = 0;
    client = MockClient((_) async {
      requestCount++;
      return response;
    });
    files = BookFileService(client: client);
  });

  tearDown(() async {
    client.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await supportDirectory.delete(recursive: true);
  });

  test('keeps parsed-book caches in memory without using storage', () async {
    await files.saveParsedBook(book, parsed, parserVersion: 1);

    expect(await files.loadParsedBook(book, parserVersion: 1), same(parsed));
    expect(await files.loadParsedBook(book, parserVersion: 2), isNull);
    expect(await files.getStorageUsage(), 0);
  });

  test(
    'clears the in-memory parsed-book cache when downloads are removed',
    () async {
      await files.saveParsedBook(book, parsed, parserVersion: 1);

      await files.removeDownloads();

      expect(await files.loadParsedBook(book, parserVersion: 1), isNull);
    },
  );

  test('loads an undownloaded book without persisting its file', () async {
    response = http.Response('book contents', 200);

    expect(await files.load(book), utf8.encode('book contents'));

    expect(await files.isDownloaded(book), isFalse);
    expect(await files.getStorageUsage(), 0);
    expect(requestCount, 1);
  });

  test('persists a book only when explicitly downloaded', () async {
    response = http.Response('book contents', 200);

    await files.download(book);

    expect(await files.isDownloaded(book), isTrue);
    expect(await files.load(book), utf8.encode('book contents'));
    expect(requestCount, 1);
  });
}
